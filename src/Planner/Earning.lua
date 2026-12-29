-- The gold and time it takes to earn a balance.
local _, ns = ...
local P = ns.Planner

local function memo(read)
  local cache = {}
  return function(key)
    local value = cache[key]
    if value == nil then value = read(key) or false cache[key] = value end
    return value
  end
end

local function copy(from)
  local to = {}
  for k, v in pairs(from) do to[k] = v end
  return to
end

local function fork(s)
  return { held = copy(s.held), reserved = copy(s.reserved), used = copy(s.used), buys = copy(s.buys),
    gold = s.gold, seconds = s.seconds, last = s.last }
end

local function amounts(list, label)
  local out = {}
  for _, a in ipairs(list) do
    if not a.qty then return nil, "Unknown " .. label .. " amount for " .. a.key end
    out[a.key] = (out[a.key] or 0) + a.qty
  end
  return out
end

local function cheaper(a, b)
  if a.rate ~= b.rate then return a.rate < b.rate end
  if a.time ~= b.time then return a.time < b.time end
  return a.id < b.id
end

-- Cheapest first, not the cheapest mix.
-- Taking fewer runs of one source could make a cheaper mix. A later source may
-- need an input an earlier source already used, so this order can miss a plan.
-- Copper taken is gold spent. Copper given is a rebate. Gates use starting balances.
function P.Earn(wants, env)
  local have, price, room, giving = memo(env.have), memo(env.price), memo(env.room), memo(env.giving)
  local function unknown(k) return "Unknown balance for " .. k end
  local function value(s) return s.gold + env.wage * s.seconds end
  local function held(s, k) return (s.held[k] or 0) + have(k) end
  local function free(s, k) return held(s, k) - (s.reserved[k] or 0) end
  local function change(s, k, n) s.held[k] = (s.held[k] or 0) + n end
  local function fit(s, k) return room(k) - (s.held[k] or 0) end
  local pending = {}
  local exchangeTerms = memo(function(r)
    env.pause()
    local open, why = env.open(r)
    if not open then return { why = why or ("Exchange closed: " .. r.id) } end
    local left = env.left(r)
    if left < 1 then return { why = "Exchange run limit reached for " .. r.id } end
    if not r.takes then return { why = "Unknown inputs for " .. r.id } end
    local gives, missing = amounts(r.gives, "reward")
    if not gives then return { why = missing .. " from " .. r.id } end
    local time = env.seconds(r)
    if not time then return { why = "Unknown time for " .. r.id } end
    return { gives = gives, time = time, left = left }
  end)

  local function buy(s, k, qty, id, unit)
    if not unit then return nil, "No known price or exchange for " .. k end
    if qty > fit(s, k) then return nil, "Not enough room for " .. k end
    local next = fork(s)
    local prior = next.buys[id]
    next.buys[id] = { qty = (prior and prior.qty or 0) + qty, unit = unit }
    next.gold = next.gold + qty * unit
    change(next, k, qty)
    return next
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
        local why
        next, why = earn(next, input, missing, depth - 1, true)
        if not next then pending[r.id] = nil return nil, why end
      end
      next.reserved[input] = (next.reserved[input] or 0) + need
    end
    pending[r.id] = nil
    if standing and (held(next, standing) >= ceiling or held(next, standing) + rise * runs > ceiling) then
      return nil, "Standing ceiling reached for " .. r.id
    end
    for input, n in pairs(takes) do
      local used = n * runs
      change(next, input, -used)
      next.reserved[input] = next.reserved[input] - used
    end
    for output, n in pairs(terms.gives) do
      change(next, output, n * runs)
      if fit(next, output) < 0 then return nil, "Not enough room for " .. output .. " from " .. r.id end
    end
    next.gold = next.gold + ((takes.g or 0) - (terms.gives.g or 0)) * runs
    next.seconds = next.seconds + terms.time * runs
    next.last = { step = { id = r.id, alt = alt, runs = runs }, before = next.last }
    local earned = (next.held[k] or 0) - (s.held[k] or 0)
    if earned <= 0 then return nil, "No additional " .. k .. " from " .. r.id end
    return { state = next, rate = (value(next) - value(s)) / earned, time = (next.seconds - s.seconds) / earned,
      id = r.id, record = r }
  end

  local function quote(s, k, qty, depth, r, alt)
    local f = exchangeTerms(r)
    local costs = r.takes[alt]
    local takes, why = amounts(costs, "input")
    if not takes then return nil, why .. " for " .. r.id end
    local gain = (f.gives[k] or 0) - (takes[k] or 0)
    if gain <= 0 then return nil, "No additional " .. k .. " from " .. r.id end
    local left = math.floor(f.left - (s.used[r.id] or 0))
    if left < 1 then return nil, "Exchange run limit reached for " .. r.id end
    local runs = math.min(left, math.ceil(qty / gain))
    local cap = r.limits and r.limits.max
    local standing = cap and "f" .. cap[1]
    local ceiling = cap and cap[2]
    if standing and not ceiling then return nil, "Unknown standing ceiling for " .. r.id end
    local rise = standing and (f.gives[standing] or 0) - (takes[standing] or 0)
    if standing then
      if not have(standing) then return nil, unknown(standing) end
      local space = ceiling - held(s, standing)
      if space <= 0 then return nil, "Standing ceiling reached for " .. r.id end
      if rise > 0 then runs = math.min(runs, math.floor(space / rise)) end
    end
    for output, n in pairs(f.gives) do
      if not have(output) then return nil, unknown(output) end
      local increase = n - (takes[output] or 0)
      if increase > 0 then runs = math.min(runs, math.floor(fit(s, output) / increase)) end
    end
    if runs < 1 then return nil, "Not enough room for rewards from " .. r.id end
    for input in pairs(takes) do if not have(input) then return nil, unknown(input) end end
    -- Whole rewards can make an intermediate batch fail even when a larger one fits.
    for count = runs, 1, -1 do
      local option
      option, why = quoteRuns(s, k, depth, r, alt, count, f, takes, standing, ceiling, rise)
      if option then return option end
    end
    return nil, why
  end

  local function bestQuote(s, k, qty, depth, r)
    local best, why
    for alt in ipairs(r.takes) do
      local q, missing = quote(s, k, qty, depth, r, alt)
      if q and (not best or cheaper(q, best)) then best = q end
      if missing then why = missing end
    end
    return best, why
  end

  earn = function(s, k, qty, depth, input)
    env.pause()
    local id = input and tonumber(k:match("^i(%d+)$"))
    local unit = id and price(id)
    local bought, why
    if id then bought, why = buy(s, k, qty, id, unit) end
    local records = giving(k)
    if not records[1] then return bought, why or ("No known exchange for " .. k) end
    if depth <= 0 then return bought, "Exchange depth reached for " .. k end

    local ranked, seen = {}, {}
    for _, r in ipairs(records) do
      env.pause()
      if not seen[r.id] and not pending[r.id] then
        seen[r.id] = true
        local f = exchangeTerms(r)
        if f.why then why = f.why
        else
          local best, missing = bestQuote(s, k, qty, depth, r)
          if missing then why = missing end
          if best then ranked[#ranked + 1] = best end
        end
      end
    end
    table.sort(ranked, cheaper)
    local target, next = free(s, k) + qty, s
    for _, q in ipairs(ranked) do
      env.pause()
      local option, missing = q
      if next ~= s then option, missing = bestQuote(next, k, target - free(next, k), depth, q.record) end
      if option then next = option.state elseif missing then why = missing end
      if free(next, k) >= target then
        if bought and value(bought) <= value(next) then return bought end
        return next
      end
    end
    if next ~= s and id and unit then
      local rest = buy(next, k, target - free(next, k), id, unit)
      if rest and (not bought or value(rest) < value(bought)) then return rest end
    end
    return bought, why or ("Not enough known rewards for " .. k)
  end

  local state = { held = {}, reserved = {}, used = {}, buys = {}, gold = 0, seconds = 0 }
  for _, want in ipairs(wants) do
    if not have(want.key) then return nil, unknown(want.key) end
    state.reserved[want.key] = want.held or 0
  end
  for _, want in ipairs(wants) do
    local key, wanted = want.key, want.qty - (state.held[want.key] or 0)
    if wanted > 0 then
      local why
      state, why = earn(state, key, wanted, env.depth)
      if not state then return nil, why end
    end
    state.reserved[key] = state.reserved[key] + want.qty
  end
  local steps = {}
  local last = state.last
  while last do steps[#steps + 1], last = last.step, last.before end
  for i = 1, math.floor(#steps / 2) do steps[i], steps[#steps - i + 1] = steps[#steps - i + 1], steps[i] end
  return { gold = state.gold, seconds = state.seconds, steps = steps, buys = state.buys }
end
