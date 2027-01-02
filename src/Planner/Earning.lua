-- The gold and time it takes to earn a balance.
local _, ns = ...
local P = ns.Planner

-- Reads each key once, for one value. Apart from cached() in Plan/Core.lua, which keeps several: with that one P.Earn took 3% more work.
local function memo(read)
  local cache = {}
  return function(key)
    local value = cache[key]
    if value == nil then value = read(key) or false cache[key] = value end
    return value
  end
end

-- The same state, to change without the other. What is in its tables is replaced, never changed.
local function fork(s)
  local to = {}
  for k, v in pairs(s) do to[k] = type(v) == "table" and k ~= "last" and CopyTable(v, true) or v end
  return to
end

local function amounts(list, label, name)
  local out = {}
  for _, a in ipairs(list) do
    if not a.qty then return nil, "Unknown " .. label .. " amount for " .. name(a.key) end
    out[a.key] = (out[a.key] or 0) + a.qty
  end
  return out
end

local function cheaper(a, b)
  if a.rate ~= b.rate then return a.rate < b.rate end
  if a.time ~= b.time then return a.time < b.time end
  return a.id < b.id
end

-- The units of a craft as a chain keeps them: a part by the ID of its recipe.
local function flat(offer)
  local units = {}
  for i, u in ipairs(offer.units) do
    units[i] = { id = u.id, qty = u.qty, unit = u.unit, source = u.source, recipe = u.recipe and u.recipe.recipe }
  end
  return units
end

-- The chain that led to a state: its steps in order, what it takes, and the most gold that is spent at one time (peak).
local function chainOf(state)
  local steps, spent = {}, 0
  for _, b in pairs(state.buys) do spent = spent + b.qty * b.unit end
  local peak = spent
  -- The inputs are bought first. Each run pays before its own reward comes back.
  local function follow(entry)
    if entry.before then follow(entry.before) end
    local net = entry.payment - entry.rebate
    peak = math.max(peak, spent + entry.payment + math.max(0, net * (entry.step.runs - 1)))
    spent = spent + net * entry.step.runs
    steps[#steps + 1] = entry.step
  end
  if state.last then follow(state.last) end
  return { gold = state.gold, peak = peak, seconds = state.seconds, steps = steps, buys = state.buys, makes = state.makes,
    claimed = state.claimed }
end

-- The room a reward takes. total: the cap counts all that was ever earned, so what the run pays frees nothing.
function P.RoomUsed(total, reward, payment)
  return reward - (total and 0 or payment)
end

-- Cheapest first, not the cheapest mix.
-- Taking fewer runs of one source could make a cheaper mix. A later source may
-- need an input an earlier source already used, so this order can miss a plan.
-- Copper taken is gold spent. Copper given is a rebate. Gates use starting balances.
function P.Earn(wants, env)
  local have, price, giving = memo(env.have), memo(env.price), memo(env.giving)
  local room = memo(function(k)
    local space, why, total = env.room(k)
    return { space = space, why = why, total = total }
  end)
  local vendor = memo(function(id)
    local unit, stock = env.vendor(id)
    if unit then return { unit, stock } end
  end)
  -- A delivery needs few and can buy what is sold one by one. So all of those count, and at least one of other goods.
  local listing = memo(function(id)
    local s = price(id)
    if not s then return end
    local supply = s.supply or s.single and s.listed or math.max(1, math.floor((s.listed or 0) * P.SUPPLY_SHARE))
    return setmetatable({ single = false, supply = supply }, { __index = s })
  end)
  local materialEnv = setmetatable({ price = listing, deliveryCraftsOnly = true, vendor = function(id)
    local v = vendor(id)
    if v then return v[1], v[2] end
  end }, { __index = env })
  local recipe = memo(function(id) return P.MakeQuote(id, materialEnv) end)
  local castTime = memo(env.seconds)
  local buyQuote = memo(function(id) return P.BuyQuote(id, materialEnv) end)
  local name = env.name or function(k) return k end
  local function unknown(k) return "Unknown balance for " .. name(k) end
  local function value(s) return s.gold + env.wage * s.seconds end
  local function held(s, k) return (s.held[k] or 0) + have(k) end
  local function free(s, k) return held(s, k) - (s.reserved[k] or 0) end
  local function change(s, k, n) s.held[k] = (s.held[k] or 0) + n end
  -- A later reward does not return what this chain needed from starting stock. Gold has its own budget.
  local function take(s, k, n)
    change(s, k, -n)
    if k ~= "g" and -s.held[k] > (s.claimed[k] or 0) then s.claimed[k] = -s.held[k] end
  end
  local function fit(s, k)
    local cap = room(k)
    local used = cap.total and s.earned or s.held
    return cap.space - (used[k] or 0)
  end
  local pending = {}
  local retries
  local exchangeTerms = memo(function(r)
    env.pause()
    local open, why = env.open(r)
    if not open then return { why = why or "Exchange closed" } end
    local left = env.left(r)
    if left < 1 then return { why = "Exchange run limit reached" } end
    if not r.takes then return { why = "Unknown exchange inputs" } end
    local gives, missing = amounts(r.gives, "reward", name)
    if not gives then return { why = missing } end
    local time = env.exchangeTime(r)
    if not time then return { why = "Unknown exchange time" } end
    return { gives = gives, time = time, left = left }
  end)

  local function buy(s, k, qty, id, offer)
    if not offer then return nil, "No known price or exchange for " .. name(k) end
    if qty > fit(s, k) then return nil, "Not enough room for " .. name(k) end
    local prior = s.buys[id]
    if prior and (prior.source ~= offer.source or prior.unit ~= offer.unit) then return end
    local total = (prior and prior.qty or 0) + qty
    if offer.supply and total > offer.supply then return end
    s.buys[id] = { qty = total, unit = offer.unit, source = offer.source }
    s.gold = s.gold + qty * offer.unit
    change(s, k, qty)
    return s
  end

  -- The quote supplies the price tree, including prices of held reagents. Only missing goods need cash.
  local function make(s, k, qty, id, offer)
    local r, prior = offer.recipe, s.makes[id]
    local runs = math.ceil(qty / P.Yield(r))
    local total, seconds = (prior and prior.qty or 0) + runs * P.Yield(r), castTime(r.recipe)
    if not seconds or prior and prior.recipe ~= r.recipe or runs * P.Yield(r) > fit(s, k) then return end
    local cost = 0
    for _, u in ipairs(offer.units) do
      local input, need = P.ItemKey(u.id), runs * u.qty
      if not have(input) then return end
      local missing = math.max(0, need - free(s, input))
      cost = cost + (need - missing) * u.unit
      if missing > 0 then
        local supply = u.recipe and make or buy
        local supplied, subtotal = supply(s, input, missing, u.id, u)
        if not supplied then return end
        cost = cost + (subtotal or missing * u.unit)
      end
      take(s, input, need)
    end
    s.makes[id] = { qty = total, recipe = r.recipe, units = prior and prior.units or flat(offer), unit = offer.unit }
    s.seconds = s.seconds + P.CraftSeconds(runs * seconds, env)
    change(s, k, runs * P.Yield(r))
    return s, cost
  end

  local function supplied(s, k, qty, id)
    local offerToBuy = buyQuote(id)
    local bought, why = buy(fork(s), k, qty, id, offerToBuy)
    local offer = recipe(id)
    if offer then
      local made, cost = make(fork(s), k, qty, id, offer)
      if made and (not bought or cost + env.wage * (made.seconds - s.seconds) < bought.gold - s.gold) then return made end
    end
    return bought, why, offer or offerToBuy and offerToBuy.supply > 0 and offerToBuy
  end

  local earn
  local function quoteRuns(s, k, depth, r, alt, runs, terms, takes, standing, ceiling, rise)
    env.pause()
    local next = fork(s)
    next.used[r.id] = (next.used[r.id] or 0) + runs
    -- Reserved inputs still occupy room while earlier steps earn the rest.
    pending[r.id] = true
    for _, cost in ipairs(r.takes[alt]) do
      local input, need = cost.key, cost.qty * runs
      local missing = need - free(next, input)
      if missing > 0 then
        local why, smaller
        next, why, smaller = earn(next, input, missing, depth - 1, true)
        if not next then
          pending[r.id] = nil
          return nil, why, smaller or free(s, input) > 0
        end
      end
      next.reserved[input] = (next.reserved[input] or 0) + need
    end
    pending[r.id] = nil
    if standing and (held(next, standing) >= ceiling or held(next, standing) + rise * runs > ceiling) then
      return nil, "Standing ceiling reached for " .. name(standing), true
    end
    for input, n in pairs(takes) do
      local used = n * runs
      take(next, input, used)
      next.reserved[input] = next.reserved[input] - used
    end
    for output, n in pairs(terms.gives) do
      local reward = n * runs
      change(next, output, reward)
      if room(output).total then next.earned[output] = (next.earned[output] or 0) + reward end
      if fit(next, output) < 0 then return nil, "Not enough room for " .. name(output), true end
    end
    next.gold = next.gold + ((takes.g or 0) - (terms.gives.g or 0)) * runs
    next.seconds = next.seconds + terms.time * runs
    next.last = { step = { id = r.id, alt = alt, runs = runs }, before = next.last,
      payment = takes.g or 0, rebate = terms.gives.g or 0 }
    local earned = (next.held[k] or 0) - (s.held[k] or 0)
    if earned <= 0 then return nil, "No additional " .. name(k) end
    return { state = next, rate = (value(next) - value(s)) / earned, time = (next.seconds - s.seconds) / earned,
      id = r.id, record = r }
  end

  local function quote(s, k, qty, depth, r, alt)
    local f = exchangeTerms(r)
    local costs = r.takes[alt]
    local takes, why = amounts(costs, "input", name)
    if not takes then return nil, why end
    local gain = (f.gives[k] or 0) - (takes[k] or 0)
    if gain <= 0 then return nil, "No additional " .. name(k) end
    local left = math.floor(f.left - (s.used[r.id] or 0))
    if left < 1 then return nil, "Exchange run limit reached for " .. name(k) end
    local runs = math.min(left, math.ceil(qty / gain))
    local cap = r.limits and r.limits.max
    local standing = cap and P.StandingKey(cap[1])
    local ceiling = cap and cap[2]
    if standing and not ceiling then return nil, "Unknown standing ceiling for " .. name(standing) end
    local rise = standing and (f.gives[standing] or 0) - (takes[standing] or 0)
    if standing then
      if not have(standing) then return nil, unknown(standing) end
      local space = ceiling - held(s, standing)
      if space <= 0 then return nil, "Standing ceiling reached for " .. name(standing) end
      if rise > 0 then runs = math.min(runs, math.floor(space / rise)) end
    end
    for output, n in pairs(f.gives) do
      if not have(output) then return nil, unknown(output) end
      local limit = room(output)
      if limit.why then return nil, limit.why end
      local increase = P.RoomUsed(limit.total, n, takes[output] or 0)
      if increase > 0 then runs = math.min(runs, math.floor(fit(s, output) / increase)) end
    end
    if runs < 1 then return nil, "Not enough room for exchange rewards" end
    for input in pairs(takes) do if not have(input) then return nil, unknown(input) end end
    -- Check smaller whole batches in order. All nested searches share the retry limit.
    local smaller
    for count = runs, 1, -1 do
      if count < runs then
        if retries == 0 then return nil, "Exchange batch search limit reached for " .. name(k) end
        retries = retries - 1
      end
      local option
      option, why, smaller = quoteRuns(s, k, depth, r, alt, count, f, takes, standing, ceiling, rise)
      if option then return option end
      if not smaller then break end
    end
    return nil, why, smaller
  end

  local function bestQuote(s, k, qty, depth, r)
    local best, why, smaller
    for alt in ipairs(r.takes) do
      local q, missing, retry = quote(s, k, qty, depth, r, alt)
      smaller = smaller or retry
      if q and (not best or cheaper(q, best)) then best = q end
      if missing then why = missing end
    end
    return best, why, smaller
  end

  earn = function(s, k, qty, depth, input)
    env.pause()
    local id = input and P.ItemOf(k)
    local bought, why, smaller, offer
    if id then bought, why, offer = supplied(s, k, qty, id) end
    local records = giving(k)
    if not records[1] then return bought, why or ("No known exchange for " .. name(k)), offer end
    if depth <= 0 then return bought, "Exchange depth reached for " .. name(k), offer end

    local ranked, seen = {}, {}
    for _, r in ipairs(records) do
      env.pause()
      if not seen[r.id] and not pending[r.id] then
        seen[r.id] = true
        local f = exchangeTerms(r)
        if f.why then why = f.why
        else
          local best, missing, retry = bestQuote(s, k, qty, depth, r)
          smaller = smaller or retry
          if missing then why = missing end
          if best then ranked[#ranked + 1] = best end
        end
      end
    end
    table.sort(ranked, cheaper)
    local target, next = free(s, k) + qty, s
    for _, q in ipairs(ranked) do
      env.pause()
      local option, missing, retry = q
      if next ~= s then option, missing, retry = bestQuote(next, k, target - free(next, k), depth, q.record) end
      smaller = smaller or retry
      if option then next = option.state elseif missing then why = missing end
      if free(next, k) >= target then
        if bought and value(bought) <= value(next) then return bought end
        return next
      end
    end
    if next ~= s and id and offer then
      local rest = supplied(next, k, target - free(next, k), id)
      if rest and (not bought or value(rest) < value(bought)) then return rest end
    end
    return bought, why or ("Not enough known rewards for " .. name(k)), smaller or next ~= s or offer
  end

  local state = { held = {}, reserved = {}, used = {}, buys = {}, makes = {}, claimed = {}, earned = {}, gold = 0, seconds = 0 }
  for _, want in ipairs(wants) do
    if not have(want.key) then return nil, unknown(want.key) end
    state.reserved[want.key] = want.held or 0
  end
  for _, want in ipairs(wants) do
    local key, wanted = want.key, want.qty - (state.held[want.key] or 0)
    if wanted > 0 then
      local why
      retries = math.ceil(wanted) * env.depth
      state, why = earn(state, key, wanted, env.depth, want.buy) -- buy: an item that may be bought, not only earned
      if not state then return nil, why end
    end
    state.reserved[key] = state.reserved[key] + want.qty
  end
  return chainOf(state)
end
