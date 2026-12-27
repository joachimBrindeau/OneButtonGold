-- Pure planning logic: no WoW API here, so it can be tested outside the game.
local _, ns = ...
local P = {}
ns.Planner = P

local AH_CUT = 0.05
P.SLIPPAGE = 1.10 -- what we may always pay for a material, relative to the planned price
P.MAX_SLIPPAGE = 2 -- and the most, when the products that need it earn enough
P.MIN_RETURN = 0.20 -- must stay above SLIPPAGE - 1, so a plan bought at the limit still profits
P.MAX_SHARE = 0.34 -- most of the budget, and of the bags, one product may use
P.MAX_LINES = 12
P.MIN_GAIN = 0.005 -- least a product must earn, relative to the budget
P.MIN_OF_BEST = 0.05 -- but never more than this part of the best one, or a big budget would empty the plan
P.MIN_DAYS = 5 -- days of price history needed before we trust a product
P.LISTED, P.MAX_LISTED = 0.02, 0.05 -- how much of what is listed we add of a product: at first, and at most, to use the gold
P.DAYS = 5 -- where the daily sales are known, those of this many days count instead of what is listed
P.FILLED = 0.9 -- the part of the budget that is enough to spend
P.PACE = 0.75 -- what a second costs, relative to what the plan that ignores time earns with it
P.SUPPLY_SHARE = 0.25 -- most of a material's listings we plan to buy

P.PROVEN = 10 -- own sales with a known price needed before their price replaces the estimate, and what a region's sale rate weighs
P.MAX_DEPTH = 3 -- most crafts in a row to make one material

local floor, ceil, max, min, huge = math.floor, math.ceil, math.max, math.min, math.huge

-- What we get for a sale after the auction cut, and the lowest price that still pays what the goods cost.
function P.Net(price) return price * (1 - AH_CUT) end
function P.Floor(line) return ceil(line.unitCost / (1 - AH_CUT)) end

-- lows: the lowest price of each scanned day. Returns the low-end (25th percentile) and the median.
-- Replaying real scans, planning on the low end lost money far less often than on today's price.
function P.History(lows)
  table.sort(lows)
  return lows[floor(0.25 * (#lows - 1)) + 1], lows[floor(0.5 * (#lows - 1)) + 1]
end

-- How many of a product to have on sale: small until our own sales prove demand.
-- most: what the bags may hold of it. share: of what is listed, when not the least.
function P.Target(listed, sold, expired, most, share)
  local target = max(1, min(most, floor(listed * (share or P.LISTED))))
  if expired > sold then target = max(1, floor(target / 2)) end
  return max(target, min(most, floor(sold * 2 - expired)))
end

-- The price to plan a sale at. unit: what our own sales brought, trusted once there are enough of them.
function P.Ask(sale, unit, priced) return min(sale.now, unit and priced >= P.PROVEN and unit or sale.low) end

-- The part of our goods that should sell. It starts at the region's sale rate, and every sale or expiry of our own moves it.
-- rate: nil when unknown. Then all of them, until some expire.
function P.Share(sold, expired, rate)
  local weight = rate and P.PROVEN or 1
  return (sold + (rate or 1) * weight) / (sold + expired + weight)
end

-- What a plan costs and gains: the sum of its lines.
function P.Total(plan)
  plan.spend, plan.profit = 0, 0
  for _, l in ipairs(plan.lines) do plan.spend, plan.profit = plan.spend + l.spend, plan.profit + l.profit end
end

-- Leaves this many runs of a line to do, with its part of the cost and the gain. Runs already done still count.
function P.Cut(l, left)
  local runs = l.part and left or l.runs - l.left + left
  local part = l.runs > 0 and runs / l.runs or 0
  l.left, l.runs, l.spend, l.profit = left, runs, l.spend * part, l.profit * part
end

-- A product now sells for another price.
function P.Reprice(l, price)
  l.profit = l.profit + P.Net(price - l.price) * l.yield * l.runs * l.share
  l.price = price
end

local costOf

-- Cheapest way to get a material: vendor, Auction House, or making it. Nil when there is none.
-- safe: its cost at the usual price, when today's is lower. busy: what is being made already, against cycles.
local function cheapest(id, env, busy, depth)
  local vendor, stock = env.vendor(id)
  local ah = env.price(id)
  local best
  -- A vendor with few left cannot carry a plan, except to resell those few. Merchant.lua still buys there when cheaper.
  if ah and not ah.single and ah.now > 0 and (not vendor or ah.supply ~= 0 and (ah.now < vendor or stock and not busy[id])) then
    best = { unit = ah.now, safe = max(ah.now, ah.median), source = "ah", supply = ah.supply or floor(ah.listed * P.SUPPLY_SHARE) }
  elseif vendor then best = { unit = vendor, safe = vendor, source = "vendor", supply = stock or huge } end
  if depth == 0 or busy[id] or not env.recipes then return best end
  busy[id] = true
  for _, r in pairs(env.recipes) do
    if r.output == id and not env.skip[r.key] then
      local cost, safe, units = costOf(r, env, busy, depth - 1)
      if cost and cost > 0 and (not best or cost / r.yield < best.unit) then
        -- Should making it fail, the Auction House may still sell it at this price.
        best = { unit = cost / r.yield, safe = safe / r.yield, source = "ah", recipe = r, units = units }
      end
    end
  end
  busy[id] = nil
  return best
end

-- What one run costs, now and at usual prices, and the source of each input. Nil when an input has no known price.
function costOf(o, env, busy, depth)
  local cost, safe, units = 0, 0, {}
  for i, input in ipairs(o.inputs) do
    local u = cheapest(input[1], env, busy, depth)
    if not u then return end
    u.id, u.qty = input[1], input[2]
    units[i], cost, safe = u, cost + u.unit * u.qty, safe + u.safe * u.qty
  end
  return cost, safe, units
end

local function expectedProfit(income, cost, share, lost)
  return (income - cost) * share - lost
end

-- An opportunity worth planning, or nil when it is skipped, unproven or not profitable enough.
local function candidate(o, env)
  local sale = not env.skip[o.key] and env.price(o.output)
  if not sale or sale.now <= 0 or sale.days < P.MIN_DAYS then return end
  local cost, safe, units = costOf(o, env, { [o.output] = true }, P.MAX_DEPTH)
  if not cost or cost <= 0 then return end
  local sold, expired, unit, priced = env.sales(o.output)
  local price = P.Ask(sale, unit, priced)
  local rate = env.rate and env.rate(o.output)
  local share = P.Share(sold, expired, rate)
  local lost = share < 1 and (1 - share) * env.deposit(o.output) * o.yield or 0 -- goods that expire cost their deposit
  local income = P.Net(price) * o.yield
  if income < safe * (1 + P.MIN_RETURN) then return end -- not when it only pays because a material is cheap today
  -- How many runs the market can take, on top of what we already have. Where the region's sales are known, they count, not the listings.
  local cap = P.Target(rate and env.daily(o.output) * P.DAYS or sale.listed, sold, expired, env.most(o.output), env.listed) - env.have(o.output)
  if cap <= 0 then return end
  local runs = min(o.stock or huge, max(1, floor(cap / o.yield)))
  if runs <= 0 then return end
  return { o = o, units = units, cost = cost, income = income, profit = expectedProfit(income, cost, share, lost),
    share = share, lost = lost, price = price, usual = sale.median, days = sale.days, runs = runs }
end

-- What is left of one product's budget share after the goods we still have to sell, at today's cost.
local function room(c, share, env) return share - env.have(c.o.output) * c.cost / c.o.yield end

-- False when a recipe on cooldown has fewer casts left than this.
local function reserveCasts(casts, recipe, runs)
  local left = casts[recipe.key] or recipe.stock or huge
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
    stock.owned[u.id] = max(0, -need)
    local r = u.recipe
    local source = r and r.key or "buy"
    if (stock.from[u.id] or source) ~= source then return nil, r and r.key end
    stock.from[u.id] = source
    if need > 0 then
      if r then
        local runs = ceil(need / r.yield)
        if not reserveCasts(stock.casts, r, runs) then return nil, r.key end
        local c, s = take(u.units, runs, stock, parts)
        if not c then return nil, s or r.key end
        cost, safe = cost + c, safe + s
        stock.owned[u.id] = stock.owned[u.id] + runs * r.yield - need
        parts[#parts + 1] = { u = u, runs = runs }
      else
        local supply = stock.supply[u.id] or u.supply
        if need > supply then return end
        stock.supply[u.id] = supply - need
        stock.bought[u.id] = u.source
        cost, safe = cost + need * u.unit, safe + need * u.safe
      end
    end
  end
  return cost, safe
end

-- The time n runs take, and what time costs. Only used to choose: plans show real gold.
local function crafting(o, n, env) return o.recipe and env.seconds(o.recipe) * n or 0 end
local function effort(seconds, env) return seconds * (env.wage or 0) end

local function over(t) return setmetatable({}, { __index = t }) end
local nothing = { __index = function() return 0 end }
local endless = { __index = function() return huge end }
-- Owns nothing, can get everything: what goods cost when all of it must be paid.
local function unlimited()
  return { owned = setmetatable({}, nothing), supply = setmetatable({}, endless), casts = setmetatable({}, endless), bought = {},
    from = setmetatable({}, { __newindex = nothing.__index }) }
end

-- What n runs take from this stock, or nil when they do not fit in the gold or do not pay enough.
-- Also nil when something runs out, with the key of the recipe that needed it.
local function try(c, n, stock, gold, env)
  local casts = over(stock.casts)
  if not reserveCasts(casts, c.o, n) then return end
  local after, parts = { owned = over(stock.owned), supply = over(stock.supply), casts = casts, from = over(stock.from),
    todo = over(stock.todo), bought = {} }, {}
  local spend, short = take(c.units, n, after, parts)
  if not spend then return nil, short end
  if spend > gold then return end
  local cost, profit = c.cost * n, c.profit * n
  if #parts > 0 then -- a craft can make more than we need: these goods pay for all of it
    local safe
    cost, safe = take(c.units, n, unlimited(), {})
    if c.income * n < safe * (1 + P.MIN_RETURN) then return end
    profit = expectedProfit(c.income * n, cost, c.share, c.lost * n)
  end
  local seconds = crafting(c.o, n, env)
  for _, p in ipairs(parts) do seconds = seconds + crafting(p.u.recipe, p.runs, env) end
  for id, source in pairs(after.bought) do env.errand(after.todo, source, id) end
  env.errand(after.todo, "post", c.o.output)
  for what, s in pairs(after.todo) do if not stock.todo[what] then seconds = seconds + s end end -- only what this product adds
  local value = profit - effort(seconds, env) -- what is left once our time is paid
  if value <= 0 then return end
  return { c = c, n = n, spend = spend, cost = cost, parts = parts, stock = after, profit = profit, value = value, seconds = seconds }
end

-- The most profitable way to fit this product in. A recipe that runs out is left out, so its material is bought,
-- and buying everything is tried too: knowing a recipe must not make the plan worse.
local function fitBest(o, env, stock, left, share, swap)
  local known = setmetatable({ skip = over(env.skip) }, { __index = env })
  local best
  while true do
    local c = candidate(o, known)
    local gold, short = c and min(left, room(c, share, env)), nil
    for n = c and c.runs or 0, 1, -1 do
      local fit, by = try(c, n, stock, gold, env)
      if fit then
        if not best or fit.value > best.value then best = fit end
        break
      end
      short = by -- even when a smaller batch fits, a larger one may fit without this recipe
    end
    if not swap or known.recipes == false then return best
    elseif short then known.skip[short] = true
    else known.recipes = false end
  end
end

local function newLine(o, n, units, unitCost)
  local inputs = {}
  for i, u in ipairs(units) do inputs[i] = { id = u.id, qty = u.qty, unit = u.unit, source = u.source, made = u.recipe and true } end
  return { key = o.key, kind = o.kind, output = o.output, yield = o.yield, inputs = inputs, recipe = o.recipe, prof = o.prof,
    left = n, runs = n, toPost = 0, unitCost = unitCost, spend = 0, profit = 0, share = 0 }
end

-- Lines of materials we make ourselves: part = true, never posted. One line per recipe.
local function addParts(lines, parts)
  for _, p in ipairs(parts) do
    local line
    for _, l in ipairs(lines) do if l.part and l.key == p.u.recipe.key then line = l end end
    if line then line.left, line.runs = line.left + p.runs, line.runs + p.runs
    else
      line = newLine(p.u.recipe, p.runs, p.u.units, p.u.unit)
      line.part = true
      lines[#lines + 1] = line
    end
  end
end

-- opps: { key, kind = "craft"|"vendor", output, yield, inputs = { { id, qty } }, stock }
-- env:  price(id) -> { now, low, median, days, listed, single, supply (nil: a share of listed) } | nil, vendor(id) -> copper, stock (nil: no limit) | nil,
--       recipes: every known recipe, to make materials with,
--       have(id) -> count, free(id) -> count crafting may use, sales(id) -> sold, expired, average price | nil, sales with a price,
--       seconds(recipe) -> time of one craft, errand(todo, kind, id): adds to todo what it takes to get or post an item,
--       as { [what] = seconds }, kind = "ah"|"vendor"|"post", most(id) -> count the bags may hold of a product,
--       deposit(id) -> copper for one, asked only when some may expire, skip = { [key] = true },
--       rate(id) -> the part of what is listed that sells in the region, from 0 to 1 | nil. Optional
--       daily(id) -> how many sell a day, asked only when there is a rate
-- Adds the batch that gains the most, time paid, until nothing pays. So gold, time, materials and casts go where they earn most.
-- Few of each product first. More of them only while much of the gold would stay unused.
local function fill(opps, env, budget, swap)
  local plan, lines, products, left, top = { lines = {}, seconds = 0, value = 0, wage = env.wage }, {}, 0, budget, 0 -- top: the best gain so far
  local stock = { supply = {}, casts = {}, from = {}, todo = {}, owned = setmetatable({}, { __index = function(_, id) return env.free(id) end }) }
  local now = setmetatable({ have = function(id) return env.have(id) + (lines[id] and lines[id].runs * lines[id].yield or 0) end }, { __index = env })
  for percent = P.LISTED * 100, P.MAX_LISTED * 100 do
    if budget - left >= budget * P.FILLED then break end
    now.listed = percent / 100
    local open, best, still = opps
    repeat
      best, still = nil, {}
      for _, o in ipairs(open) do
        local line = lines[o.output]
        local fit = (line and line.key == o.key or not line and products < P.MAX_LINES) and fitBest(o, now, stock, left, budget * P.MAX_SHARE, swap)
        if fit then
          still[#still + 1] = o -- what does not fit now will not fit later
          if (line or fit.profit >= min(budget * P.MIN_GAIN, top * P.MIN_OF_BEST))
            and (not best or fit.value > best.value or fit.value == best.value and o.key < best.c.o.key) then best = fit end
        end
      end
      open = still
      if best then
        local c, line = best.c, lines[best.c.o.output]
        addParts(plan.lines, best.parts)
        if not line then
          line = newLine(c.o, 0, c.units, 0)
          line.price, line.usual, line.days, line.share = c.price, c.usual, c.days, c.share
          lines[c.o.output], products, plan.lines[#plan.lines + 1] = line, products + 1, line
        end
        local runs = line.runs + best.n
        line.unitCost = (line.unitCost * line.runs + best.cost / c.o.yield) / runs
        line.left, line.runs, line.spend, line.profit = runs, runs, line.spend + best.spend, line.profit + best.profit
        top, stock, left = max(top, line.profit), best.stock, left - best.spend
        plan.seconds, plan.value = plan.seconds + best.seconds, plan.value + best.value
      end
    until not best
  end
  P.Total(plan)
  return plan
end

-- Buying what a recipe cannot make lets more products in, and an expensive one can push out several better ones.
-- So plan with and without that, and keep the plan that gains more.
local function bestPlan(opps, env, budget)
  local swapped, plain = fill(opps, env, budget, true), fill(opps, env, budget)
  return plain.value > swapped.value and plain or swapped
end

-- A second costs what the plan that ignores time earns with it: so it follows the budget, the recipes and the prices.
-- That plan stays when it is worth more, time paid: products that share a trip can be worth it only together.
function P.Plan(opps, env, budget)
  local free = bestPlan(opps, env, budget)
  free.wage = free.seconds > 0 and P.PACE * free.profit / free.seconds or nil
  local timed = bestPlan(opps, setmetatable({ wage = free.wage }, { __index = env }), budget)
  return timed.value < free.profit - effort(free.seconds, free) and free or timed
end

-- The recipes that repay their cost with the first plan that has them, best first. plan: the one without them.
function P.Learn(opps, lessons, env, budget, plan)
  local out, all = {}, {}
  env = setmetatable({ wage = plan.wage }, { __index = env }) -- time costs the same, so that only the recipe makes a difference
  for i, o in ipairs(opps) do all[i] = o end
  for _, o in ipairs(lessons) do
    local l = o.learn
    -- Alone first: a full plan for each recipe would be slow.
    if l.cost < budget and bestPlan({ o }, env, budget - l.cost).profit > l.cost then
      all[#opps + 1] = o
      l.gain, l.output = bestPlan(all, env, budget - l.cost).profit - plan.profit, o.output
      if l.gain > l.cost then out[#out + 1] = l end
    end
  end
  table.sort(out, function(a, b)
    local x, y = a.gain - a.cost, b.gain - b.cost
    if x ~= y then return x > y end
    return a.recipe < b.recipe
  end)
  return out
end

-- What the lines still need of each material, in the order they need it.
local function needs(lines)
  local need, order = {}, {}
  for _, l in ipairs(lines) do
    if l.kind == "craft" and l.left > 0 then
      for _, i in ipairs(l.inputs) do
        local n = need[i.id]
        if not n then
          n = { id = i.id, qty = 0, unit = i.unit, source = i.source, made = i.made }
          need[i.id], order[#order + 1] = n, n
        end
        n.qty = n.qty + i.qty * l.left
        -- A line that only uses what we own can plan to make it, while another buys: what is short is then bought.
        if n.made and not i.made then n.unit, n.source, n.made = i.unit, i.source, nil end
      end
    end
  end
  return need, order
end

-- How often to make each part follows from what still needs it, so it shrinks with the goods it is for.
function P.Parts(lines, have)
  for _ = 1, #lines do -- a part can need another part, and shared parts can make a chain longer than MAX_DEPTH
    local need = needs(lines)
    for _, l in ipairs(lines) do
      if l.part then
        local n = need[l.output]
        l.left = n and max(0, min(l.runs, ceil((n.qty - have(l.output)) / l.yield))) or 0
      end
    end
  end
end

-- Materials still to get, with the most to pay for one, given what is in the bags, on its way by mail, or still to be made.
function P.Shortages(lines, have)
  local need, order = needs(lines)
  -- When all materials get dearer, every product still earns as much as one with the least return we plan
  -- does at SLIPPAGE. From the end: a part comes before what needs it.
  local out, by = {}, {}
  for index = #lines, 1, -1 do
    local l = lines[index]
    local n = l.part and need[l.output]
    if n then n.qty = n.qty - l.left * l.yield end
    local f = l.part and by[l.output] or l.price and P.Net(l.price) / l.unitCost * P.SLIPPAGE / (1 + P.MIN_RETURN) or 0
    f = max(P.SLIPPAGE, min(P.MAX_SLIPPAGE, f))
    if l.kind == "craft" and l.left > 0 then
      for _, i in ipairs(l.inputs) do by[i.id] = min(by[i.id] or f, f) end
    end
  end
  for _, n in ipairs(order) do
    n.qty, n.limit = n.qty - have(n.id), n.unit * by[n.id]
    if n.qty > 0 then out[#out + 1] = n end
  end
  return out
end

-- A material became too expensive or ran out: shrink the plan to what we can still make.
function P.Shrink(lines, id, available)
  for _, l in ipairs(lines) do
    if l.kind == "craft" then
      for _, i in ipairs(l.inputs) do
        if i.id == id then
          local left = min(l.left, floor(available / i.qty))
          P.Cut(l, left)
          available = available - left * i.qty
        end
      end
    end
  end
end
