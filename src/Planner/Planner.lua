-- The batches chosen for each plan.
local _, ns = ...
local P = ns.Planner

P.FILLED = 0.9 -- the part of the budget that is enough to spend
-- The least seconds every plan takes, whatever is in it: to the Auction House, the mailbox and back. An estimate, as the route is not
-- known before the plan is. env.trips has the real ways when they take longer. Another value changes which plans win: replay recorded
-- scans first, with real cast times, as without them it changes nothing.
P.TRIPS = 300
P.WAITS = "Waits for a better price" -- why a craft with paid materials is not in the plan
P.MAX_DEPTH = 3 -- most crafts in a row to make one material
P.SUPPLY_SHARE = 0.25 -- most of a material's listings we plan to buy

local costOf
-- What is in own, or else in base: another stock or other terms, without a copy.
local function over(base, own) return setmetatable(own or {}, { __index = base }) end
local function tell(env, ...) if env.tell then env.tell(...) end end
local function profile(env) return env.profile or P.BASE end
-- True when only runs that give skill may be planned. Not for the plan that tells what time is worth: it has no points.
local function skillOnly(env) return env.points and profile(env).plain == 0 end

-- Cheapest way to get a material: vendor, Auction House, or making it. Nil when there is none.
-- safe: its cost at the usual price, when today's is lower. busy: what is being made already, against cycles.
local function cheapest(id, env, busy, depth, makeOnly)
  local vendor, stock
  if not makeOnly then vendor, stock = env.vendor(id) end
  local ah = not makeOnly and env.price(id)
  local best
  -- A vendor with few left cannot carry a plan, except to resell those few. Merchant.lua still buys there when cheaper.
  if ah and not ah.single and ah.now > 0 and (not vendor or ah.supply ~= 0 and (ah.now < vendor or stock and not busy[id])) then
    best = { unit = ah.now, safe = math.max(ah.now, ah.median), source = "ah", supply = ah.supply or math.floor(ah.listed * P.SUPPLY_SHARE) }
  elseif vendor then best = { unit = vendor, safe = vendor, source = "vendor", supply = stock or math.huge } end
  if depth == 0 or busy[id] or not env.recipes then return best end
  busy[id] = true
  for _, r in ipairs(env.recipes[id] or {}) do
    if not env.skip[r.key] and not (env.deliveryCraftsOnly and (r.stock or env.missingTools and #env.missingTools(r.recipe) > 0)) then
      local cost, safe, units = costOf(r, env, busy, depth - 1)
      if cost and cost > 0 and (not best or cost / P.Yield(r) < best.unit) then
        -- Should making it fail, the Auction House may still sell it at this price.
        best = { unit = cost / P.Yield(r), safe = safe / P.Yield(r), source = "ah", recipe = r, units = units }
      end
    end
  end
  busy[id] = nil
  return best
end

-- The gold and time that each run takes besides its inputs: those of the balances it pays with. Less than nothing when earning them brings gold.
-- Then the most gold it needs at one time, and the extra value of balances it already holds.
function P.WayTerms(way)
  if not way then return 0, 0, 0, 0 end
  return way.cost, way.seconds or 0, P.WayGold(way), way.replacement or 0
end

-- The recipe the plan would use to make this good. Compare the whole crafts with buying separately.
function P.MakeQuote(id, env)
  return cheapest(id, env, {}, P.MAX_DEPTH, true)
end

function P.BuyQuote(id, env) return cheapest(id, env, {}, 0) end

-- What one run costs, now and at usual prices, and the source of each input. Nil when an input has no known price.
function costOf(o, env, busy, depth)
  local gold, _, _, replacement = P.WayTerms(o.exchange)
  local cost, units = gold + replacement, {}
  local safe = cost
  for i, input in ipairs(o.takes[1]) do
    local u = cheapest(P.ItemOf(input.key), env, busy, depth)
    if not u then return end
    u.id, u.qty = P.ItemOf(input.key), input.qty
    units[i], cost, safe = u, cost + u.unit * u.qty, safe + u.safe * u.qty
  end
  return cost, safe, units
end

-- What selling one of a material we own would bring, never more than getting it costs. Nothing without a price.
-- Where all we hold is for sale, no less than a vendor pays.
local function resale(u, env)
  local sale = env.price(u.id)
  return math.max(sale and math.min(u.unit, P.Net(P.Ask(sale))) or 0, env.pays and env.pays(u.id) or 0)
end

-- How many runs use something we hold, themselves or through a part. The last one may need more of it bought.
local function heldRuns(units, owned)
  local most = 0
  for _, u in ipairs(units) do
    local held = owned[u.id] + (u.recipe and heldRuns(u.units, owned) * P.Yield(u.recipe) or 0)
    most = math.max(most, math.ceil(held / u.qty))
  end
  return most
end

-- How many runs the materials we own allow. What we could make ourselves is no limit here: try() finds out.
local function ownedRuns(units, env)
  local runs = math.huge
  for _, u in ipairs(units) do
    if not u.recipe then runs = math.min(runs, math.floor(env.free(u.id) / u.qty)) end
  end
  return runs
end

-- The same, remembered in env.costs: prices do not change while we plan. False when env leaves out more than the player does.
local function costFor(o, env)
  local costs = env.costs
  local c = costs and costs[o]
  if not c then
    c = { costOf(o, env, { [P.Product(o) or o.key] = true }, P.MAX_DEPTH) }
    if costs then costs[o] = c end
  end
  return c[1], c[2], c[3]
end

-- What is known of a product: 0 for an enchant, which makes none.
local function about(read, id) return read and id and read(id) or 0 end

-- An enchant brings nothing but its skill, so no more of them than give any. Nil where skill does not count.
local function enchanting(o, env)
  if env.skip[o.key] or not env.points then return end
  local each, _, room = env.points(o)
  local cost, safe, units = costFor(o, env)
  if each <= 0 or room <= 0 or not cost or cost <= 0 then return end
  local runs = math.min(o.stock or math.huge, math.ceil(room / each))
  if each * (env.loss or 0) <= cost * P.SLIPPAGE then runs = math.min(runs, ownedRuns(units, env)) end
  if runs <= 0 then return end
  return { o = o, yield = 1, units = units, cost = cost, safe = (env.loss or 0) > 0 and cost or safe, income = 0,
    part = function() return 1 end, lost = function() return 0 end, price = 0, usual = 0, runs = runs, pays = true }
end

-- The price to plan the sale of this product at.
local function askFor(o, sale, env, unit, priced)
  return P.Ask(sale, unit, priced, env.points and (env.points(o)) > 0 and profile(env) or nil)
end

-- An opportunity worth planning, or nil when it is skipped, unproven or not profitable enough.
local function candidate(o, env)
  local id, yield = P.Product(o), P.Yield(o)
  if not id then return enchanting(o, env) end
  local sale = not env.skip[o.key] and env.price(id)
  if not P.Trusted(sale) then return end
  local cost, safe, units = costFor(o, env)
  if not cost or cost <= 0 and units[1] then return end
  local sold, expired, unit, priced = env.sales(id)
  local price = askFor(o, sale, env, unit, priced)
  local rate = env.rate and env.rate(id)
  local income = P.Net(price) * yield
  local accepted = env.loss and o.recipe and env.points(o) * env.loss or 0 -- for the skill of one run
  if accepted > 0 then safe = cost end -- a loss is what we pay today, and nobody counts on it to pay again
  local pays = income + accepted > safe * P.SLIPPAGE -- not when it only pays because a material is cheap today
  -- How many runs the market can take, on top of what we already have. Where the region's sales are known, they count, not the listings.
  -- They are the same limits for what we sold before and what is new: only without them do our own sales raise it.
  local daily, way = rate and env.daily(id), profile(env)
  local have = env.have(id)
  local cap = P.Target(daily and daily * way.days or sale.listed, daily and 0 or sold, daily and math.max(0, expired - sold) or expired, env.listed or way.listed) - have
  local function part(qty) return P.Share(sold, expired, rate, qty, daily) end
  local function share(n) return P.ShareOfMore(have, n * yield, part) end
  -- Goods that expire cost their deposit.
  local function lost(n) local s = share(n) return s < 1 and P.LostDeposit(s, env.deposit(id)) * yield * n or 0 end
  if cap <= 0 then return end
  local runs = math.min(o.stock or math.huge, math.max(1, math.floor(cap / yield)))
  if not pays then runs = math.min(runs, ownedRuns(units, env)) end -- only paid materials may be used up: try() refuses the rest too, but slower
  if runs <= 0 then return end
  return { o = o, id = id, yield = yield, units = units, cost = cost, safe = safe, income = income,
    daily = daily, part = share, lost = lost, price = price, usual = sale.median, days = sale.days, runs = runs, pays = pays }
end

-- What one run should bring when it costs this much, as the plan counts it. 0 for what the plan would not take.
function P.Worth(o, env, cost)
  local c = candidate(o, env)
  return c and P.Profit(c.income, cost, c.part(1), c.lost(1)) or 0
end

-- False when a recipe on cooldown has fewer casts left than this.
local function reserveCasts(casts, recipe, runs)
  local left = casts[recipe.key] or recipe.stock or math.huge
  if runs > left then return false end
  casts[recipe.key] = left - runs
  return true
end

-- Take the materials of n runs out of stock, making what is cheaper to make. Stock: owned, supply and casts left,
-- and where each material comes from: one source in the whole plan, so that it has one price.
-- Returns the gold to pay now and at usual prices. Notes what is bought, and adds what must be made to parts.
-- When something runs out: nil, and the key of the recipe that needed it, if any.
local function take(units, n, stock, parts)
  local cost, safe = 0, 0
  for _, u in ipairs(units) do
    local need = u.qty * n - stock.owned[u.id]
    if stock.used then stock.used[u] = (stock.used[u] or 0) + math.min(u.qty * n, stock.owned[u.id]) end
    stock.owned[u.id] = math.max(0, -need)
    local r = u.recipe
    local source = r and r.key or "buy"
    if (stock.from[u.id] or source) ~= source then return nil, r and r.key end
    stock.from[u.id] = source
    if need > 0 then
      if r then
        local runs = math.ceil(need / P.Yield(r))
        if not reserveCasts(stock.casts, r, runs) then return nil, r.key end
        local c, s = take(u.units, runs, stock, parts)
        if not c then return nil, s or r.key end
        cost, safe = cost + c, safe + s
        stock.owned[u.id] = stock.owned[u.id] + runs * P.Yield(r) - need
        parts[#parts + 1] = { u = u, runs = runs }
      else
        local key = u.source == "vendor" and -u.id or u.id -- item IDs are positive; vendor stock is separate from AH supply
        local supply = stock.supply[key] or u.supply
        if need > supply then return end
        stock.supply[key] = supply - need
        stock.bought[u.id] = u.source
        stock.carried[u.id] = (stock.carried[u.id] or 0) + need
        cost, safe = cost + need * u.unit, safe + need * u.safe
      end
    end
  end
  return cost, safe
end

-- The time n runs take, and what time costs. Only used to choose: plans show real gold.
function P.CraftSeconds(seconds, env) return seconds * profile(env).craft end
local function crafting(o, n, env) return o.recipe and P.CraftSeconds(env.seconds(o.recipe) * n, env) or 0 end

-- True while one craft of a recipe still gives skill. points: as in env.skill, or those that count, see P.CountedPoints.
function P.GivesSkill(recipe, points)
  local each, _, room = points(recipe)
  return each > 0 and room > 0
end
-- The points that count for a profile. harder: { [profession] = true } where only recipes that give at least way.least
-- count, see P.Plan. Easier ones give none there. Nil for nowhere.
function P.CountedPoints(points, way, harder)
  return function(r)
    local each, prof, room = points(r)
    if each < way.least and harder and harder[prof] then return 0, prof, 0 end
    return each, prof, room
  end
end
-- True when the test is true for a craft, or for one that makes a part of it. makers(craft): a list of those.
function P.InChain(craft, test, makers, seen)
  seen = seen or {}
  if seen[craft] then return false end
  seen[craft] = true
  if test(craft) then return true end
  for _, maker in ipairs(makers(craft)) do if P.InChain(maker, test, makers, seen) then return true end end
  return false
end

-- The skill points n runs should give, and how many runs that takes when no more can be gained. gained: those of the plan so far.
local function skill(o, n, gained, env)
  if not (env.points and o.recipe) then return 0 end
  local each, prof, room = env.points(o)
  local before = gained[prof] or 0
  local got = math.min(each * n, room - before)
  if got <= 0 then return 0 end
  gained[prof] = before + got
  return got, got < each * n and math.ceil(got / each) or nil
end

-- What it costs that goods wait for a buyer: their gold could work elsewhere. The first day is free, as every auction needs it.
-- Only used to choose, like time. Nothing when we do not know how many sell a day.
local function waiting(c, n, worth, env)
  if not c.daily then return 0 end
  local days = (env.have(c.id) + n * c.yield) / math.max(c.daily, 0.001)
  return worth * profile(env).hold * math.max(0, days - 1)
end

local nothing = { __index = function() return 0 end }
local endless = { __index = function() return math.huge end }
-- Owns nothing, can get everything: what goods cost when all of it must be paid.
local function unlimited()
  return { owned = setmetatable({}, nothing), supply = setmetatable({}, endless), casts = setmetatable({}, endless), bought = {}, carried = {},
    from = setmetatable({}, { __newindex = nothing.__index }) }
end

-- The cost that crafting will record for the floor, now and when what we still buy gets dearer.
-- Then the cost that Earned will count, as Craft.lua books it: what we paid, or today's price of what we never paid for.
local function recorded(units, env, made, bought)
  local cost, worst, booked = 0, 0, 0
  for _, u in ipairs(units) do
    local paid = env.paid and env.paid(u.id)
    local part = made[u.id]
    local dearer = bought[u.id] and u.unit * P.SLIPPAGE or u.unit
    cost = cost + u.qty * math.max(P.MaterialCost(u.unit, paid), part and part.cost or 0)
    worst = worst + u.qty * math.max(P.MaterialCost(dearer, paid), part and part.worst or 0)
    local buys = bought[u.id] and P.MaterialCost(u.unit, paid)
    booked = booked + u.qty * (part and math.max(part.booked, paid or 0) or buys or paid or u.unit)
  end
  return cost, worst, booked
end

-- How often the bags are filled: once for all that is bought, or for all that is made, as crafting turns one into the other.
-- The first load is part of every plan.
local function loads(full) return math.max(1, full.carried or 0, full.goods or 0) end
-- The loads that this stock adds to those of the one it lies over.
local function moreLoads(after, stock, env)
  if not env.fills then return 0 end
  for _, what in ipairs({ "carried", "goods" }) do
    local full = stock.full[what] or 0
    for id, n in pairs(after[what]) do full = full + env.fills(id, n, env.slots) - env.fills(id, stock[what][id] or 0, env.slots) end
    after.full[what] = full
  end
  local more = loads(after.full) - loads(stock.full)
  if stock.seen then stock.seen.loads(after.full, more) end
  return more
end

-- What one fit looks at of the plan so far: stock, noting in seen all that it reads. While that is the same, so is the fit.
-- seen: [1], [2], [3], [4] ... = table, key, value of each read. need, lack: what the gold allowed at most, and what it refused at least.
-- carried, goods: the most it adds to what the bags hold, while that is no load more.
local READ = { "supply", "casts", "from", "todo", "made", "gained", "carried", "goods", "owned" }
local HAIR = 0.002 -- sums are rounded
local function watched(stock)
  local seen, view = { need = 0, lack = math.huge, carried = 0, goods = 0 }, { full = stock.full }
  local function note(what, key, value) seen[#seen + 1] = what seen[#seen + 1] = key seen[#seen + 1] = value == nil and seen or value end
  for _, what in ipairs(READ) do
    local from, none = stock[what], {}
    view[what] = setmetatable({}, { __index = function(t, key)
      if none[key] then return end
      local value = from[key]
      note(what, key, value)
      if value == nil then none[key] = true else t[key] = value end
      return value
    end })
  end
  function seen.loads(full, more)
    if more ~= 0 then seen.full = seen.full or { stock.full.carried, stock.full.goods } return end
    seen.carried = math.max(seen.carried, full.carried - (stock.full.carried or 0))
    seen.goods = math.max(seen.goods, full.goods - (stock.full.goods or 0))
  end
  view.seen = seen
  return view
end
-- Whether the gold allows this. left: of the whole plan. share: of the product.
local function allows(stock, left, share, spend)
  local seen = stock.seen
  if spend <= math.max(0, math.min(left, share)) then seen.need = math.max(seen.need, spend) return true end
  if spend <= math.max(0, share) + HAIR then seen.lack = math.min(seen.lack, spend) end
  return false
end
-- Whether a fit that saw this would see the same now: first all that it read, then the gold and the bags.
local function sameReads(seen, stock)
  for i = 1, #seen, 3 do
    local value = stock[seen[i]][seen[i + 1]]
    if value == nil then value = seen end
    if value ~= seen[i + 2] then return false end
  end
  return true
end
local function sameRoom(seen, stock, left)
  left = math.max(0, left)
  if left < seen.need or left >= seen.lack - HAIR then return false end
  local full = stock.full
  if seen.full and (seen.full[1] ~= full.carried or seen.full[2] ~= full.goods) then return false end
  local most = loads(full) - HAIR
  return (seen.carried == 0 or (full.carried or 0) + seen.carried <= most) and (seen.goods == 0 or (full.goods or 0) + seen.goods <= most)
end

-- The seconds of the errands in todo that the plan does not have yet. Stops share one way: a new one costs what it adds to it.
-- todo.stops: those of the plan with the new ones, as one sorted text, so that a fit sees when they change.
local function newTrips(todo, stock, env)
  local trips, new = 0, {}
  for what, s in pairs(todo) do
    if what ~= "stops" and not stock.todo[what] then
      trips = trips + s
      if env.spots and env.spots[what] then new[#new + 1] = what end
    end
  end
  if not new[1] then return trips end
  local before = stock.todo.stops
  if before then tAppendAll(new, { strsplit("\n", before) }) end
  table.sort(new)
  todo.stops = table.concat(new, "\n")
  return math.max(0, trips - env.saved(todo.stops) + (before and env.saved(before) or 0))
end

-- Adds the way to who sells a resale, unless the chain that earns its price goes there already.
function P.AddStop(way, todo, env)
  if way and way.where then env.errand(todo, "stop", way.where, way.chain and way.chain.stops) end
  return todo
end

-- Takes the items that a resale's price was quoted with out of what we own. What the plan already uses must be bought again:
-- returns the gold for that, now and at usual prices, or nil when it cannot be bought.
local function claim(o, stock, env)
  local way, cost, safe = o.exchange, 0, 0
  if not way then return cost, safe end
  for key, qty in pairs(P.Claims(way, function(key) return P.ItemOf(key) and env.free(P.ItemOf(key)) end)) do
    local id = P.ItemOf(key)
    if id and qty > 0 then
      local short = qty - stock.owned[id]
      stock.owned[id] = math.max(0, -short)
      if short > 0 then
        local u = P.BuyQuote(id, env)
        if not u then return end
        u.id, u.qty = id, short
        local c, s = take({ u }, 1, stock, {})
        if not c then return end
        cost, safe = cost + c, safe + s
      end
    end
  end
  return cost, safe
end

-- What is left of this stock after the materials of n runs, the parts to make, and the gold for it, now and at usual prices.
-- Nil when something runs out, with the key of the recipe that needed it. Then more runs never fit either.
local function supplied(c, n, stock)
  local casts = over(stock.casts)
  if not reserveCasts(casts, c.o, n) then return end
  if c.o.exchange and not reserveCasts(casts, { key = "exchange", stock = 1 }, n) then return end -- one in each plan
  local after, parts = { owned = over(stock.owned), supply = over(stock.supply), casts = casts, from = over(stock.from),
    carried = over(stock.carried), bought = {}, used = {} }, {}
  local resold = P.FromVendor(c.o) and c.id -- always bought: those we own are no materials for it
  if resold then after.owned[resold] = 0 end
  local spend, short = take(c.units, n, after, parts)
  if not spend then return nil, short end
  return after, parts, spend, resold
end

-- What n runs take from this stock, or nil when they do not fit in the gold or do not pay enough.
-- Also nil when something runs out, as above.
local function try(c, n, stock, left, share, env)
  local after, parts, spend, resold = supplied(c, n, stock)
  if not after then return nil, parts end
  local again, againSafe = claim(c.o, after, env)
  if not again then return end
  local gold1, seconds1, most, replacement = P.WayTerms(c.o.exchange)
  local cashCost = spend + again + gold1 * n
  local worth = cashCost + replacement * n
  spend = math.max(0, cashCost)
  if resold then after.owned[resold] = nil end -- crafts may still use them
  local cash = math.max(spend, most + again)
  if not allows(stock, left, share, cash) then return end -- what we own already costs nothing more
  -- The rest only now: most tries end above.
  for _, what in ipairs({ "todo", "made", "gained", "goods", "full" }) do after[what] = over(stock[what]) end
  local income, cost = c.income * n, c.cost * n
  local points, enough = skill(c.o, n, after.gained, env)
  local accepted = points * (env.loss or 0) -- what these runs may lose for their skill
  local brings = income + accepted
  if spend ~= 0 then
    if brings <= (c.safe * n + againSafe) * P.SLIPPAGE then return end
    if #parts > 0 then -- a craft can make more than we need: these goods pay for all of it
      local safe
      cost, safe = take(c.units, n, unlimited(), {})
      if accepted > 0 then safe = cost end
      if brings <= safe * P.SLIPPAGE then return end
    end
  end
  local paid = spend
  for u, qty in pairs(after.used) do
    worth, paid = worth + qty * resale(u, env), paid + qty * (env.paid and env.paid(u.id) or 0)
  end
  local recordedCost, worst, booked = 0, 0, nil
  if c.o.recipe then
    -- take() adds the parts of each part before that part, so their recorded costs are ready here.
    for _, p in ipairs(parts) do
      local costNow, costWorst, costBooked = recorded(p.u.units, env, after.made, after.bought)
      after.made[p.u.id] = { cost = costNow / P.Yield(p.u.recipe), worst = costWorst / P.Yield(p.u.recipe),
        booked = costBooked / P.Yield(p.u.recipe) }
    end
    recordedCost, worst, booked = recorded(c.units, env, after.made, after.bought)
  end
  if spend == 0 and not c.o.exchange then cost = paid end
  -- Those of the product we already have look the same in the bags: none is sold for less than the dearest cost us.
  local dearest = about(env.paid, c.id)
  cost = math.max(cost, paid, recordedCost * n, dearest * c.yield * n)
  -- The live check adds buying headroom to the line's cost. At the minimum buy limit,
  -- the recorded cost may also rise for owned copies of a material we buy more of.
  -- Goods still to post join this line, which then keeps to the stricter limit of both, see P.Inherit.
  local least = about(env.least, c.id)
  local tooLow = brings < worst * n or not P.Covers(brings, cost, spend) or c.id and not P.Covers(income, least * c.yield * n, spend)
  if env.unused and spend == 0 and (tooLow or brings <= worth) then
    for u in pairs(after.used) do
      env.unused[u.id] = brings < paid and P.WAITS or env.unused[u.id] or "Selling it brings more"
    end
  end
  if tooLow then return end
  -- To choose, what we own counts at what selling it would bring. What the plan shows is what Earned will count.
  local gain = P.Profit(income, worth, c.part(n), c.lost(n))
  local profit = P.Profit(income, math.max(booked and booked * n or cost, dearest * c.yield * n), c.part(n), c.lost(n))
  if gain + accepted <= 0 then return end -- skill points only make up for the loss that the player accepts
  local seconds = crafting(c.o, n, env) + seconds1 * n
  local skilled = points > 0 and crafting(c.o, enough or n, env) or 0 -- the part of it in runs that give skill
  local hard = points > 0 and (env.points(c.o)) or 0 -- the most skill one craft in it gives
  local useful = points > 0 and (enough or n) >= n -- all runs of the product, or of one of its parts, give skill
  for _, p in ipairs(parts) do
    local got, runs = skill(p.u.recipe, p.runs, after.gained, env)
    seconds, points = seconds + crafting(p.u.recipe, p.runs, env), points + got
    if got > 0 then
      skilled, hard = skilled + crafting(p.u.recipe, runs or p.runs, env), math.max(hard, (env.points(p.u.recipe)))
    end
    useful = useful or got > 0 and (runs or p.runs) >= p.runs
  end
  if skillOnly(env) and not useful then return end
  for id, source in pairs(after.bought) do env.errand(after.todo, source, id) end
  P.AddStop(c.o.exchange, after.todo, env)
  if c.id then
    env.errand(after.todo, "post", c.id)
    after.goods[c.id] = (after.goods[c.id] or 0) + n * c.yield
  end
  local more = moreLoads(after, stock, env)
  local trips = newTrips(after.todo, stock, env) + more * P.TRIPS
  seconds = seconds + trips
  local counted, waits = seconds, waiting(c, n, worth, env)
  if points > 0 and gain >= 0 then
    local free = 1 - profile(env).skillTime
    counted, waits = seconds - skilled * free, waits * (1 - free * (enough or n) / n)
  end
  local value = gain + points * (env.point or 0) - counted * (env.wage or 0) - waits -- what is left once our time is paid
  if value <= 0 then return end
  return { c = c, n = n, spend = spend, cash = cash, cost = cost, parts = parts, stock = after, profit = profit, gain = gain, value = value, seconds = seconds,
    share = c.part(n), enough = enough,
    oneLoad = more > 0 and math.floor(n * (1 - more / (loads(after.full) - math.max(stock.full.carried or 0, stock.full.goods or 0)))) or nil,
    loss = accepted, hard = skillOnly(env) and hard or 0, rank = skillOnly(env) and value / points or value }
end

-- The most runs to try: a profile that cleans buys nothing for more than what we hold can go into.
local function mostRuns(c, stock, env)
  if profile(env).clean == 0 then return c.runs end
  return c.o.recipe and math.min(c.runs, heldRuns(c.units, stock.owned)) or 0
end

-- What try() surely refuses, without the work of trying it. Returns the most runs that gold and supply allow, up to mostRuns(), or one
-- more where a part is made, as try() tells which recipe runs out. Then a function that tells of a number of runs whether it at best
-- does not pay for its time, trips and the loads of its goods, then whether no smaller one does either. Without that function when we
-- cannot tell: a part can be made for several runs at once, and what we own may need a reason why it stays unused, which try() gives.
local function refused(c, stock, left, share, env)
  local most, resold, todo, gain, buys = mostRuns(c, stock, env), P.FromVendor(c.o) and c.id, {}, c.income, false
  local function affordable(n)
    local after, _, spend = supplied(c, n, stock)
    return after and (c.pays or spend == 0) and allows(stock, left, share, spend)
  end
  for _, u in ipairs(c.units) do
    if u.recipe then return math.min(most, 1 + P.Most(most, affordable)) end
    if u.id == resold or stock.owned[u.id] <= 0 then
      gain, buys = gain - u.qty * u.unit, true
      env.errand(todo, u.source, u.id)
    else gain = gain - u.qty * resale(u, env) end
  end
  local skilled = skill(c.o, 1, over(stock.gained), env) > 0
  if skillOnly(env) and not skilled then return 0 end
  if not buys then return most end
  most = P.Most(most, affordable)
  if not c.id or profile(env).skillTime < 1 and skilled then return most end -- its time may count for nothing
  env.errand(todo, "post", c.id)
  local wage, trips, each, work = env.wage or 0, newTrips(todo, stock, env), gain, 0
  if env.points and c.o.recipe then work = env.points(c.o) * env.point end
  work = work - crafting(c.o, 1, env) * (env.wage or 0)
  gain = gain * c.part(1) + work -- no batch sells a larger part than one
  local id, had = c.id, stock.goods[c.id] or 0
  local before = wage > 0 and env.fills and loads(stock.full) - (stock.full.goods or 0) + env.fills(id, had, env.slots)
  if before then stock.seen.loads(stock.full, true) end
  return most, function(n)
    local more = before and math.max(0, env.fills(id, had + n * c.yield, env.slots) - before) or 0
    local away = (trips + more * P.TRIPS) * wage
    if gain * n - away < -0.001 then return true, more == 0 and gain >= 0 or gain < -0.001 end
    return P.Profit(each * n, 0, c.part(n), c.lost(n)) + work * n - waiting(c, n, (c.income - each) * n, env) - away < -0.001
  end
end

-- The most profitable way to fit this product in. A recipe that runs out is left out, so its material is bought,
-- and buying everything is tried too: knowing a recipe must not make the plan worse.
-- Also returns true when leaving a recipe out made the difference.
local function fitBest(o, env, stock, left, share, swap)
  local known = over(env, { skip = over(env.skip) })
  local best, changed, swapped
  while true do
    if env.pause then env.pause() end
    local c = candidate(o, known)
    -- What is left of the product's budget share after the goods we still have to sell, at today's cost.
    local own, short = c and share - about(env.have, c.id) * c.cost / c.yield, nil
    local most, no = 0, nil
    if c then most, no = refused(c, stock, left, own, env) end
    for n = most, 1, -1 do
      if env.pause then env.pause() end
      local fit, by, skip, rest
      if no then skip, rest = no(n) end
      if rest then short = nil break end
      if not skip then fit, by = try(c, n, stock, left, own, env) end
      if fit then
        -- Runs that give no more points, or need another load, may not pay for their time: also try without them.
        for _, fewer in pairs({ fit.enough or 0, fit.oneLoad or 0 }) do
          local less = fewer > 0 and try(c, fewer, stock, left, own, env)
          if less and less.value > fit.value then fit = less end
        end
        if not best or fit.value > best.value then best, swapped = fit, changed end
        break
      end
      short = by -- even when a smaller batch fits, a larger one may fit without this recipe
    end
    local makes = not c -- without a part to make, planning without recipes gives the same
    for _, u in ipairs(c and c.units or {}) do makes = makes or u.recipe end
    if not swap or known.recipes == false or not makes then return best, swapped
    elseif short then known.skip[short] = true
    else known.recipes = false end
    changed, known.costs = true, false
  end
end

-- The same, remembered in env.fits for as long as all that it saw is the same: the runs of improve() and P.Learn repeat most of it.
-- had: how many of the product we have, with those in the plan. noted: whether it told env.unused why. Returns { fit, swapped, seen }.
local function fitFor(o, env, stock, left, share, swap)
  local all, had = env.fits[swap or false], about(env.have, P.Product(o))
  local fits = all[o]
  if not fits then fits = {} all[o] = fits end
  for i = #fits, 1, -1 do
    local f = fits[i]
    if f.had == had and f.listed == env.listed and f.share == share and (f.noted or not env.unused)
      and sameRoom(f.seen, stock, left) and sameReads(f.seen, stock) then return f end
  end
  local view = watched(stock)
  local f = { had = had, listed = env.listed, share = share, seen = view.seen, noted = env.unused and true, touched = 0 }
  f.fit, f.swapped = fitBest(o, env, view, left, share, swap)
  -- Keep only what it changes: the rest would fill the memory.
  view.seen.loads = nil
  for _, own in pairs(f.fit and f.fit.stock or {}) do setmetatable(own, nil) end
  fits[#fits + 1] = f
  local readers = env.fits.readers
  for i = 1, #f.seen, 3 do
    local of = readers[f.seen[i]]
    local list = of[f.seen[i + 1]]
    if list then list[#list + 1] = f else of[f.seen[i + 1]] = { f } end
  end
  return f
end
-- readers: the fits that read each part of a plan, so that a new batch only makes us look again at those.
local function noFits()
  local readers = {}
  for _, what in ipairs(READ) do readers[what] = {} end
  return { [true] = {}, [false] = {}, readers = readers, step = 0 }
end
-- Puts what a batch left of the stock in the stock of the plan.
local function settle(stock, after, fits)
  fits.step = fits.step + 1
  for what, own in pairs(stock) do
    local readers = fits.readers[what]
    for id, n in pairs(after[what]) do
      if own[id] ~= n then
        own[id] = n
        for _, f in ipairs(readers and readers[id] or {}) do f.touched = fits.step end
      end
    end
  end
end

-- Whether a fit comes before another: where only skill counts, the harder recipe, whose crafts give a point more often.
-- Then what gains more: for each point there, as recipes share the points that are left, and a dear one would take them from a cheap one.
local function better(a, b)
  if a.hard ~= b.hard then return a.hard > b.hard end
  if a.rank ~= b.rank then return a.rank > b.rank end
  return a.c.o.key < b.c.o.key
end

-- The line with this key in known, new at the end of the plan when there is none yet.
local function lineOf(plan, known, key, ...)
  if not known[key] then
    known[key] = P.NewLine(...)
    table.insert(plan.lines, known[key])
  end
  return known[key]
end

-- Puts each part before all that needs it, and keeps the order otherwise. A part can join later than its users:
-- what we own of it may last for the first products only.
function P.PartsFirst(lines)
  local out, parts, placed = {}, {}, {}
  for _, l in ipairs(lines) do if l.part then parts[l.output] = l end end
  local function place(l)
    if not l or placed[l] then return end
    placed[l] = true
    for _, i in ipairs(l.inputs) do place(parts[i.id]) end
    out[#out + 1] = l
  end
  for _, l in ipairs(lines) do place(l) end
  return out
end

-- What a plan earns for each second it takes, trips included.
local function wageOf(plan, env) return plan.gain / (plan.seconds + math.max(P.TRIPS, env.trips or 0)) end

-- opps: { key, takes, gives, stock }, takes and gives as in Data/Exchanges/Store.lua, with recipe for a craft and exchange for what balances pay
-- env:  price(id) -> { now, low, median, days, listed, single, supply (nil: a share of listed) } | nil, vendor(id) -> copper, stock (nil: no limit) | nil,
--       recipes: { [item] = { recipe, ... } }, every known way to make a material,
--       have(id) -> count, free(id) -> count crafting may use, sales(id) -> sold, expired, average price | nil, sales with a price,
--       seconds(recipe) -> time of one craft, errand(todo, kind, id): adds to todo what it takes to get or post an item,
--       as { [what] = seconds }, kind = "ah"|"vendor"|"post", or "stop" for only the way to a place, less those already paid for,
--       trips: the seconds to the Auction House, the mailbox and back. Counted when more than P.TRIPS. Optional
--       spots: { [what] = true } for errands that are stops on one way, saved(stops) -> the seconds that going to all of these at once
--       saves, asked with their names on a line each. Optional, together
--       fills(id, n, slots) -> the part of the free bags that n of an item fill, with so many slots more. Optional
--       deposit(id) -> copper for one or nil, asked only when some may expire, skip = { [key] = true },
--       paid(id) -> the most we paid for one we own | nil. Optional
--       least(id) -> what one of the goods we still have to post must bring | nil. Optional
--       pays(id) -> what a vendor pays for one we own, for a profile that cleans. Optional
--       unused: gets { [material] = why a craft we have all materials for was left out }. Optional
--       rate(id) -> the part of what is listed that sells in the region, from 0 to 1 | nil. Optional
--       daily(id) -> how many sell a day, asked only when there is a rate
--       profile: one of P.PROFILES, P.BASE without. Optional
--       skill: { points, loss }, for a profile where a skill point is worth something. See skilled(). Optional
--       tell(stage, ...) -> what is looked at now. Optional: "compare" and how many products, "without" and the line left out, which
--         one and of how many, "best" and what the best plan so far earns a second, "skill" when points decide the rest
--       pause() -> called often, as a plan can take longer than a frame. Optional
--       round(wage, gold) -> the quests that bring the most at this wage for this gold: { gain, cost, seconds } | nil. Optional
-- The round for this gold, remembered in env.rounds: with less gold it is the same while it can be paid.
-- None before time has a price, as it is asked again then.
local function roundFor(env, left)
  local wage = env.pace or env.wage
  if not (env.round and wage) then return end
  local known = env.rounds[wage] or {}
  env.rounds[wage] = known
  for _, k in ipairs(known) do if left <= k.gold and left >= (k.round and k.round.cost or 0) then return k.round end end
  local round = env.round(wage, left)
  known[#known + 1] = { gold = left, round = round }
  return round
end

-- One round of quests is a batch like the others: plan.round.
-- Adds the batch that gains the most, time paid, until nothing pays. So gold, time, materials and casts go where they earn most.
-- Few of each product first. More of them only while much of the gold would stay unused.
-- Also returns true when leaving a recipe out changed a fit: without that, the plan is the same with and without swap.
local function fill(opps, env, budget, swap)
  local swapped, peak = false, 0 -- peak: the most it earned for each second on the way
  local plan, lines, parts, left = { lines = {}, seconds = 0, gain = 0, value = 0 }, {}, {}, budget -- lines by product, parts by recipe
  local stock = { supply = {}, casts = {}, from = {}, todo = {}, made = {}, gained = {}, carried = {}, goods = {}, full = {},
    owned = setmetatable({}, { __index = function(_, id) return env.free(id) end }) }
  local now = over(env, { have = function(id) return env.have(id) + (stock.goods[id] or 0) end })
  local way = profile(env)
  for percent = way.listed * 100, (env.mostListed or way.maxListed) * 100 do
    if budget > 0 and budget - left >= budget * P.FILLED then break end
    now.listed = percent / 100
    local open, best, still = opps
    local held, at, runs = {}, {}, {} -- the fit of each product, when it was sure, and for how many runs in the plan
    repeat
      if env.pause then env.pause() end -- fits that are remembered do not
      best, still = nil, {}
      for _, o in ipairs(open) do
        local line = lines[P.Product(o) or o.key]
        local spent = line and not line.output and line.spend or 0 -- an enchant has no goods that count against its share
        local fit, other
        if not line or line.key == o.key then
          local f, had = held[o], line and line.runs or 0
          if not f or f.touched > at[o] or runs[o] ~= had or not sameRoom(f.seen, stock, left) then
            f = fitFor(o, now, stock, left, budget * way.share - spent, swap)
            held[o], runs[o], at[o] = f, had, env.fits.step
          end
          fit, other = f.fit, f.swapped
        end
        if fit then
          swapped = swapped or other
          still[#still + 1] = o -- what does not fit now will not fit later
          if not best or better(fit, best) then best = fit end
        end
      end
      open = still
      local round = not plan.round and roundFor(env, left)
      local value = round and round.gain - round.seconds * (env.pace or env.wage) or 0
      if value > (best and best.rank or 0) then
        plan.round, left = round, left - round.cost
        plan.seconds, plan.value, plan.gain = plan.seconds + round.seconds, plan.value + value, plan.gain + round.gain
        peak = math.max(peak, wageOf(plan, env))
        best = best or round -- look again at what is left
      elseif best then
        for _, p in ipairs(best.parts) do
          local r = p.u.recipe
          P.Grow(lineOf(plan, parts, r.key, r, p.u.units, p.u.unit), p.runs)
        end
        local c = best.c
        P.Grow(lineOf(plan, lines, c.id or c.o.key, c.o, c.units, 0, c), best.n, best)
        left = left - best.cash -- its stock lies over ours: put it in, as Lua gives up on a hundred layers
        moreLoads(best.stock, stock, env) -- the bags may hold more than when it was first tried
        settle(stock, best.stock, env.fits)
        plan.seconds, plan.value = plan.seconds + best.seconds, plan.value + best.value
        plan.gain = plan.gain + best.gain
        peak = math.max(peak, wageOf(plan, env))
      end
    until not best
  end
  plan.lines = P.PartsFirst(plan.lines)
  P.Total(plan)
  plan.points, plan.loads = next(stock.gained) and stock.gained or nil, loads(stock.full)
  plan.listed = now.listed
  return plan, swapped, peak
end

-- Buying what a recipe cannot make lets more products in, and an expensive one can push out several better ones.
-- So plan with and without that, and keep the plan that gains more.
local function bestPlan(opps, env, budget)
  local plan, swapped, peak = fill(opps, env, budget, true)
  if not swapped then return plan, peak end
  local plain, _, other = fill(opps, env, budget)
  if plain.value > plan.value then return plain, other end
  return plan, peak
end

-- The terms where a second costs this much. Fits at the same wage are shared, as improve() asks for the same one many times.
local function paced(env, wage)
  env.paces[wage] = env.paces[wage] or noFits()
  return over(env, { wage = wage, fits = env.paces[wage] })
end

-- The plan that earns the most gold per hour, however long it takes: a second costs what the best plan so far earns with it,
-- until that no longer rises.
-- best: only a plan that earns more per hour than this one is of use, else it comes back.
-- wage: what a second costs at first, when not what that one earns.
local MORE = 1 + 1e-9 -- sums are rounded
local function earn(opps, env, budget, best, wage)
  local plan, peak = bestPlan(opps, best and paced(env, wage or best.wage) or env, budget)
  plan.wage = wageOf(plan, env)
  if best and plan.wage <= best.wage * MORE then return best end
  if profile(env).point <= 0 then tell(env, "best", plan.wage) end -- else skill decides, not this plan
  -- The first plan fills up with slow goods. What it earned at its best, before those, skips plans of a hundred products.
  local top = not best and earn(opps, env, budget, plan, peak) or plan
  return top ~= plan and top or earn(opps, env, budget, plan)
end

-- The batch that gains the most can take the gold of several that gain more together. So where gold is short, plan again without
-- each product, and leave out the one whose absence earns the most, until none does. Never by listing a larger part of the
-- market than the first plan did: that only looks better.
local function improve(opps, env, budget, best)
  if best.spend + (best.round and best.round.cost or 0) < budget * P.FILLED then return best end
  local terms = over(env, { unused = false, mostListed = env.mostListed or best.listed }) -- what is left out here needs no reason
  local top, fewer, at, all = best, nil, 0, 0
  for _, l in ipairs(best.lines) do if not l.part then all = all + 1 end end
  for _, l in ipairs(best.lines) do
    if not l.part then
      at = at + 1
      tell(env, "without", l, at, all)
      local rest = {}
      for _, o in ipairs(opps) do if o.key ~= l.key then rest[#rest + 1] = o end end
      local plan = earn(rest, terms, budget, best)
      if plan.wage > top.wage then top, fewer = plan, rest end
    end
  end
  if not fewer then return best end
  return improve(fewer, terms, budget, top)
end

-- Those that could be in a plan at all, with the largest part of the market it may list.
-- Also with all materials bought, as fitBest() tries: making one can be cheap only today.
local function plannable(opps, env)
  local most = over(env, { listed = profile(env).maxListed })
  local out, bought = {}, over(most, { recipes = false, costs = false })
  for _, o in ipairs(opps) do
    if env.pause then env.pause() end
    if candidate(o, most) or candidate(o, bought) then out[#out + 1] = o end
  end
  return out
end

-- The professions with a recipe that is hard enough for the profile and could be made now, were its loss accepted:
-- { [profession] = the least loss for a point that allows one }, zero or less when it pays by itself.
local function lossNeeded(opps, env, budget)
  local out, any = {}, over(env, { points = env.skill.points, loss = math.huge })
  for _, o in ipairs(profile(env).least > 0 and opps or {}) do
    local each, prof, room = 0, nil, 0
    if o.recipe then each, prof, room = env.skill.points(o) end
    local c = each >= profile(env).least and room > 0 and candidate(o, any)
    -- Within what its goods still to sell leave of its share, as fitBest() asks: else it hides easier crafts and is never made.
    if c and c.cost <= budget * profile(env).share - about(env.have, c.id) * c.cost / c.yield then
      out[prof] = math.min(out[prof] or math.huge, (c.cost * P.SLIPPAGE - c.income) / each)
    end
  end
  return out
end

local function wholeSilver(copper) return math.ceil(copper / 100) * 100 end

-- The terms for a player who wants skill: a point is worth some seconds of what the best plan earns.
-- points(recipe) -> how many one craft should give, the profession, and how many this recipe can still give there.
-- loss: the most gold to lose for a point of the product itself, at the highest price we pay for materials. Not for those of its parts.
local function skilled(env, wage, needs)
  local loss, harder = env.skill.loss, {}
  for prof in pairs(needs) do harder[prof] = true end
  local counted = P.CountedPoints(env.skill.points, profile(env), harder)
  return over(env, { wage = 0, pace = wage, points = counted, harder = harder, point = wage * profile(env).point + loss, loss = loss, fits = noFits() })
end

-- The search can settle on a plan that only the plans close to it do not beat. So it looks again at all products, with time at these
-- parts of what the best plan earns, until none of them earns more a second.
local STARTS = { 0.5, 0.75, 1.2, 1.5, 2 }
local function climb(opps, env, budget, best)
  local top = best
  for _, part in ipairs(STARTS) do
    local other = earn(opps, env, budget, top, top.wage * part)
    if other ~= top then top = improve(opps, env, budget, other) end
  end
  return top == best and best or climb(opps, env, budget, top)
end

-- True when a plan levels better than another: more points in all, or as many and more gold.
local function levelsMore(plan, other)
  local more = Accumulate(plan.points or {}) - Accumulate(other.points or {})
  return more > 1e-6 or more > -1e-6 and plan.profit > other.profit -- sums are rounded
end

-- The best plan for the profile, and the terms it was chosen by: env with what time and skill are worth. The one way in.
-- plan.points: { [profession] = points }, nil when it gives none. Then it is the plan that earns the most, or an empty one
-- for a profile that only wants skill.
-- plan.needs: { [profession] = the loss for a point to accept before it gives any }, nil when there is none.
function P.Plan(opps, env, budget)
  env = over(env, { costs = {}, fits = noFits(), paces = {}, rounds = {} }) -- in the terms too, so P.Learn shares them
  local products, n = {}, 0 -- there can be several ways to make one
  for _, o in ipairs(opps) do
    local key = P.Product(o) or o.key
    if not products[key] then products[key], n = true, n + 1 end
  end
  tell(env, "compare", n)
  local able = plannable(opps, env)
  local alone = over(env, { round = false })
  local best = climb(able, alone, budget, improve(able, alone, budget, earn(able, alone, budget)))
  if env.round then best = climb(able, env, budget, best) end -- from the best plan without one, so a round can only add to that
  best.listed = nil -- only for the search, and plans are saved
  if not env.skill or profile(env).point <= 0 then return best, over(paced(env, best.wage), { pace = best.wage }) end
  tell(env, "skill")
  local needs = lossNeeded(opps, env, budget)
  local terms = skilled(env, best.wage, needs)
  local plan = bestPlan(opps, terms, budget)
  -- Where no harder recipe fits the gold and the accepted loss, easy ones count after all: they raise skill, and bring gold for the others.
  local harder, stuck = {}, {}
  for prof, loss in pairs(needs) do (plan.points and plan.points[prof] and harder or stuck)[prof] = loss end
  if next(stuck) then
    terms = skilled(env, best.wage, harder)
    plan = bestPlan(opps, terms, budget)
  end
  -- Easy ones also count beside harder ones when that levels more: what they earn pays for more of the others later.
  if next(harder) then
    local all = skilled(env, best.wage, {})
    local other = bestPlan(opps, all, budget)
    if levelsMore(other, plan) then plan, terms = other, all end
  end
  plan.listed = nil
  for prof, loss in pairs(stuck) do
    if loss > terms.loss then P.NoteLoss(plan, prof, wholeSilver(loss)) end
  end
  if not plan.points and not skillOnly(terms) then return best, terms end
  plan.wage = math.max(0, wageOf(plan, env)) -- time never costs less than nothing
  return plan, terms
end

-- What a recipe brings within the plans it has to repay its cost, then what it adds to each: gold, time paid, and skill points.
-- Its points end where it gives no more. After that it only counts for its gold, if it earns any.
local function worthOf(o, with, without, terms)
  local payback, gain = profile(terms).payback, with.value - without.value
  if not (terms.points and o.recipe) then return gain * payback, gain end
  local _, prof, room = terms.points(o)
  local points = math.max(0, (with.points and with.points[prof] or 0) - (without.points and without.points[prof] or 0))
  if points == 0 then return gain * payback, gain end
  local gold, plans = gain - points * terms.point, math.min(payback, math.max(1, room / points))
  if skillOnly(terms) then return gain * plans, gold, points end -- not made any more after its points
  return gain * plans + math.max(0, gold) * (payback - plans), gold, points
end

-- What a lesson is worth, whatever it gives: what the plan gains with it, less the plan without it, its cost and its trip.
-- l: gets worth, gain and points. True when it repays.
local function weigh(l, o, with, without, terms, cost)
  local worth, gain, points = worthOf(o, with, without, terms)
  l.worth, l.gain, l.points = worth - cost, gain, points
  return l.worth > 0
end

-- The recipes and the bag that repay their cost within some plans, best first. Of several ways to learn one, the first that does.
-- Ways come in this order: what we have the skill for, then what we can pay now, then a known price, then what costs the least with its trip.
-- Those the player has to farm (learn.farm) come after all others.
-- learn.slots: a bag, worth what the same plan earns with so many slots more. Only the best one, as often as one more repays.
-- The same for every profile: terms, from P.Plan, tell what counts.
-- learn.seconds: the trip to learn it, paid once at what a second of the plan earns. Only a hunt costs that for a leveler too.
-- learn.worth: what is left of that after its cost and trip. learn.gain, learn.points: what it adds to each plan.
-- Also returns { [profession] = the loss for a point to accept before its next rank is worth it }.
function P.Learn(opps, lessons, terms, budget)
  if not terms.fits then terms.fits, terms.costs = noFits(), {} end -- those of a saved plan
  -- Lessons are priced more than once, which changes no plan: only what a recipe takes and the skill it waits for do.
  local plans = terms.fits.plans
  if not plans or plans.opps ~= opps or plans.budget ~= budget then
    plans = { opps = opps, budget = budget, alone = {}, with = {} }
    terms.fits.plans = plans
  end
  local function planned(kind, o, list)
    local known, from = plans[kind][o.takes] or {}, o.learn.skill or 0
    plans[kind][o.takes] = known
    if not known[from] then
      local plan = bestPlan(list, terms, budget)
      known[from] = { value = plan.value, points = plan.points } -- the rest would fill the memory
    end
    return known[from]
  end
  local out, all, found, none, bag, poor, needs = {}, CopyTable(opps, true), {}, { value = 0 }, nil, {}, {}
  plans.before = plans.before or bestPlan(opps, terms, budget)
  local before = plans.before
  -- A trip costs the time it takes. So does a hunt, also where time costs nothing: its kills have no end.
  local function score(l) return l.cost + (l.seconds or 0) * (l.from == "drop" and terms.pace or terms.wage or 0) end
  local ordered, ranks = {}, {}
  for i, o in ipairs(lessons) do
    local l = o.learn
    local payable = not l.farm and (P.WayGold(l) <= budget or l.from == "bags" or l.from == "craft")
    ordered[i], ranks[o] = o, { l.farm and 1 or 0, l.skill or 0, payable and 0 or 1, l.ask and 1 or 0, score(l), l.recipe or l.item or 0 }
  end
  table.sort(ordered, function(a, b) return P.Before(ranks[a], ranks[b]) end)
  -- The plan with this many more slots. They only save trips, so for a bag alone time counts, at what the plan earns with it.
  local roomy = {}
  local function withSlots(n)
    roomy[n] = roomy[n] or bestPlan(opps, over(terms, { slots = n, wage = terms.pace, fits = noFits() }), budget)
    return roomy[n]
  end
  -- What a rank opens: the best recipe from its cap on, known or still to learn, less what learning that one takes.
  -- When none is worth it and the plan gives no points there, needs tells the loss that would allow one.
  local function opened(rank, cost)
    local prof, best, able = rank.learn.prof, 0, {}
    local after = over(terms, { points = rank.after, skill = { points = rank.after }, fits = noFits() })
    for _, list in ipairs({ opps, lessons }) do
      for _, o in ipairs(list) do
        local l = o.learn
        if o.recipe and o.prof == prof and not (l and l.farm) and select(3, rank.after(o)) > 0 then
          able[#able + 1] = o
          best = math.max(best, worthOf(o, bestPlan({ o }, after, budget), none, after) - (l and score(l) or 0))
        end
      end
    end
    local loss = best <= cost and not (before.points and before.points[prof]) and lossNeeded(able, after, budget)[prof]
    if loss and loss > terms.loss then needs[prof] = wholeSilver(loss) end
    return best
  end
  for _, o in ipairs(ordered) do
    local l = o.learn
    local cost = score(l)
    if l.slots then
      weigh(l, o, withSlots(l.slots), withSlots(0), terms, cost)
      if l.worth > (bag and bag.learn.worth or 0) then bag = o end
    elseif l.room then -- a rank: worth the skill points it makes possible, nothing where those do not count
      l.worth, l.gain, l.points = (terms.points and opened(o, cost) or 0) - cost, 0, l.room
      if l.worth > 0 and not found[l.recipe] then out[#out + 1], found[l.recipe] = l, true end
    -- Alone first: a full plan for each recipe would be slow.
    -- Nor for a way that takes more than one that did not repay, at the same skill.
    elseif not found[l.recipe] and cost < (poor[l.recipe .. ":" .. (l.skill or 0)] or math.huge) then
      local repays = false -- never what an earlier look left in l.worth
      if worthOf(o, planned("alone", o, { o }), none, terms) > cost then
        all[#opps + 1] = o
        repays, l.output = weigh(l, o, planned("with", o, all), before, terms, cost), P.Product(o)
      end
      if repays then out[#out + 1], found[l.recipe] = l, true else poor[l.recipe .. ":" .. (l.skill or 0)] = cost end
    end
  end
  local first = bag and bag.learn
  out[#out + 1] = first
  table.sort(out, function(a, b)
    if a.worth ~= b.worth then return a.worth > b.worth end
    return (a.recipe or 0) < (b.recipe or 0)
  end)
  -- Each next one takes the place of the next smallest.
  local had, worn, spent = first and first.slots or 0, bag and bag.worn or {}, bag and not bag.copies and first.cost or 0
  for n = 2, #worn do
    local from = n > (bag.copies or math.huge) and bag.another or n <= (bag.copies or math.huge) and first
    if not from then break end
    local l = CopyTable(from, true)
    l.slots, l.total = worn[1] + first.slots - worn[n], first.total + had
    if l.from ~= "bags" and l.from ~= "craft" then spent = spent + l.cost end
    if l.slots <= 0 or spent > budget then break end
    if not weigh(l, bag, withSlots(had + l.slots), withSlots(had), terms, l.cost) then break end -- the first paid the trip
    out[#out + 1], had = l, had + l.slots
  end
  return out, needs
end
