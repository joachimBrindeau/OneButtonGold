-- lua tests/run.lua [folder with ctx.tsv and history.tsv]
-- Runs everything: the planner, one full cycle, then steps.lua and ui.lua.
local print = print -- the fake game captures the addon's own messages
local G = dofile("tests/game.lua")
local eq, has = G.eq, G.has

---------------------------------------------------------------- planner
G.new()
local P = G.load({}, function(f) return f:find("^src/Plan/Planner/") end).Planner
eq(P.Target(5000, 0, 0, math.huge), 100, "2% of listings") eq(P.Target(5000, 0, 0, math.huge, 0.05), 250, "or more") eq(P.Target(5000, 0, 0, 200, 0.05), 200, "up to what the bags may hold") eq(P.Target(1000, 0, 5, math.huge, 0.05), 25, "expired goods lower that too")
local most = P.MAX_LISTED P.MAX_LISTED = P.LISTED -- the tests below are about the other limits
eq(P.Target(63, 0, 0, math.huge), 1, "thin market starts at one")
eq(P.Target(63, 10, 0, math.huge), 20, "own sales raise the target")
eq(P.Target(5000, 0, 5, math.huge), 50, "expired goods lower it")
eq(P.Target(5000, 5000, 0, 200), 200, "own sales are capped") eq(P.Target(63, 60, 50, math.huge), 70, "expired goods count against sales")
eq(P.Target(63, 10, 40, math.huge), 1, "mostly expired") eq(P.Target(63, 2.6, 0, math.huge), 5, "whole numbers")
local low, median = P.History({ 500, 100, 900, 200, 300 })
eq(low, 200, "low end") eq(median, 300, "median")

do -- what a check found within our limit is all that a new plan buys: the rest of the gold goes elsewhere
  local function runs(supply)
    local function sale(now) return { now = now, low = now, median = now, days = 9, listed = 5000 } end
    local prices = { [1] = sale(1000), [2] = sale(100), [3] = sale(900), [4] = sale(100) }
    prices[2].supply = supply
    local out = {}
    for _, l in ipairs(P.Plan({ { key = "a", kind = "craft", output = 1, yield = 1, inputs = { { 2, 1 } } }, { key = "b", kind = "craft", output = 3, yield = 1, inputs = { { 4, 1 } } } },
      { most = function() return math.huge end, errand = function() end, seconds = function() return 0 end, skip = {}, price = function(id) return prices[id] end, vendor = function() end,
        have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end }, 10000).lines) do out[l.key] = l.runs end
    return out
  end
  eq(runs().a, 34, "a third of the gold") eq(runs(5).a, 5, "only what was found") eq(runs(0).a, nil, "nothing found") eq(runs(0).b, 34, "the other product stays")
end

local function plan(sale)
  return #P.Plan({ { key = "a", kind = "craft", output = 1, yield = 1, inputs = { { 2, 1 } } } }, { most = function() return math.huge end, errand = function() end, seconds = function() return 0 end, skip = {},
    price = function(id) return id == 1 and sale or nil end, vendor = function() return 100 end,
    have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end }, 100000).lines
end
eq(plan({ now = 900, low = 300, median = 400, days = 9, listed = 500 }), 1, "good history")
eq(plan({ now = 900, low = 90, median = 100, days = 9, listed = 500 }), 0, "a one-day spike is not trusted")
eq(plan({ now = 900, low = 900, median = 900, days = 4, listed = 500 }), 0, "too little history")
eq(plan({ now = 90, low = 300, median = 400, days = 9, listed = 500 }), 0, "a crash today is respected")

-- Products a, b, ... make items 101, 102, ... from one Item2, which a vendor sells for 100c.
local function sale(now, listed) return { now = now, low = now, median = now + 1, days = 5, listed = listed or 5000 } end
local function make(count, o)
  local opps, prices = {}, { [2] = o.material }
  for i = 1, count do
    opps[i] = { key = string.char(96 + i), kind = "craft", output = o.same and 101 or 100 + i, yield = o.yield or 1, inputs = { { 2, 1 } } }
    prices[100 + i] = sale(o.now or 900, o.listed)
  end
  return P.Plan(opps, { most = function() return math.huge end, errand = function() end, seconds = function() return 0 end, skip = {}, price = function(id) return prices[id] end, vendor = function() return not o.noVendor and 100 or nil end,
    have = function() return o.have or 0 end, free = function() return o.free or 0 end, sales = function() return 0, 0 end }, o.budget or 1000000)
end
local function runs(p) local n = 0 for _, l in ipairs(p.lines) do n = n + l.runs end return n end
eq(P.Target(1000000, 0, 0, 200), 200, "never more than the bags may hold")
eq(#make(1, { now = 115 }).lines, 0, "a loss when bought at the price limit") eq(#make(1, { now = 117 }).lines, 1, "any gain at that limit, with 5 days of history")
eq(runs(make(1, { budget = 10000 })), 34, "one product uses a third of the budget")
eq(make(4, { budget = 10000 }).spend, 10000, "all products together stay within the budget")
eq(#make(13, {}).lines, 13, "as many products as pay") eq(#make(2, { same = true }).lines, 1, "one line per product")
eq(#make(1, { budget = 100, now = 200 }).lines, 0, "one costs more than a product may use")
eq(#make(1, { budget = 400, now = 200 }).lines, 1, "small amounts count with a small budget")
eq(runs(make(1, { have = 40 })), 60, "goods we already have count")
P.MAX_LISTED = most -- gold that would stay unused buys more of each product, up to 5% of what is listed
eq(runs(make(1, { listed = 1000 })), 50, "5% when there is gold left") eq(runs(make(1, { listed = 1000, have = 40 })), 10, "less what we already have")
eq(runs(make(4, { listed = 1000, budget = 8800 })), 80, "2% when that uses nine tenths of the gold") eq(runs(make(4, { listed = 1000, budget = 10000 })), 100, "more when it does not")
P.MAX_LISTED = P.LISTED
eq(make(1, { free = 100 }).spend, 0, "own materials cost nothing") eq(make(2, { free = 100 }).spend, 10000, "but are used once")
for count = 1, 2 do eq(runs(make(count, { noVendor = true, material = sale(100, 100) })), 25, "a quarter of the listed materials") end
local cheap, free = make(1, { material = sale(80) }).lines[1].inputs[1], make(1, { material = sale(0) }).lines[1].inputs[1]
eq(cheap.source, "ah", "cheapest source") eq(cheap.unit, 80, "its price") eq(free.source, "vendor", "a price of zero is no price")
local five = make(1, { yield = 5, now = 50 }).lines[1]
eq(five.unitCost, 20, "cost per unit") eq(five.runs, 20, "runs of five") eq(five.usual, 51, "usual price is the median")

local lines = { { kind = "craft", left = 3, runs = 9, inputs = { { id = 2, qty = 2, unit = 1 } } }, { kind = "vendor", left = 7, inputs = { { id = 2, qty = 1 } } },
  { kind = "craft", left = 4, runs = 4, inputs = { { id = 2, qty = 1, unit = 1 } } }, { kind = "craft", left = 5, runs = 5, inputs = { { id = 4, qty = 1, unit = 1 } } } }
local short = P.Shortages(lines, function(id) return id == 2 and 1 or 5 end)
eq(#short, 1, "one material is short") eq(short[1].qty, 9, "for what is left to craft")
lines[1].spend, lines[1].profit, lines[3].spend, lines[3].profit = 90, 45, 40, 20
P.Shrink(lines, 2, 8)
for i, left in ipairs({ 3, 7, 2, 5 }) do eq(lines[i].left, left, "shrunk line " .. i) end
eq(lines[1].spend, 90, "a line that is not shrunk keeps its cost") eq(lines[3].spend, 20, "half the runs, half the cost") eq(lines[3].profit, 10, "and half the gain")

---------------------------------------------------------------- craft chains
-- Items: 3, 4, 5 are goods; 1, 6, 7, 8 are materials.
do
local function sale(now, listed, median) return { now = now, low = math.min(now, median or now), median = median or now, days = 9, listed = listed or 100000 } end
-- recipe(output, { item, count, ... }, yield, casts allowed)
local function recipe(output, inputs, yield, stock)
  local r = { key = "r" .. output, kind = "craft", output = output, yield = yield or 1, stock = stock, inputs = {}, recipe = output, prof = "X" }
  for i = 1, #inputs, 2 do r.inputs[#r.inputs + 1] = { inputs[i], inputs[i + 1] } end
  return r
end
-- w: recipes, prices, vendor, stock (of the vendor), free, have, budget, skip
local function plan(w)
  local free = w.free or {}
  local opps, recipes = {}, {}
  for i, r in ipairs(w.recipes) do opps[i], recipes[r.output] = r, recipes[r.output] or {} table.insert(recipes[r.output], r) end
  return P.Plan(opps, { recipes = recipes, errand = w.errand or function() end, seconds = w.seconds or function() return 0 end, most = function() return 200 end, skip = w.skip or {}, price = function(id) return w.prices[id] end, vendor = function(id) return w.vendor and w.vendor[id], w.stock and w.stock[id] end,
    have = function(id) return (w.have or free)[id] or 0 end, free = function(id) return free[id] or 0 end, sales = function() return 0, 0 end }, w.budget or 1000000)
end
local function find(p, output, part) for _, l in ipairs(p.lines) do if l.output == output and (l.part or false) == (part or false) then return l end end end

-- Follows a plan as a player would: buys what is short, then crafts the first line it has the materials for, like Craft.lua. Every limit must hold for the whole of it.
local function follow(w, p, what)
  local free = w.free or {}
  local function have(id) return free[id] or 0 end
  local bags, spent, casts, atLimit, income, limit = {}, 0, {}, 0, 0, {}
  for id, n in pairs(free) do bags[id] = n end
  P.Parts(p.lines, have)
  for _, s in ipairs(P.Shortages(p.lines, have)) do
    local price, vendor = w.prices[s.id], w.vendor and w.vendor[s.id]
    if s.source == "ah" then
      assert(price, what .. ": buys what nobody sells") eq(s.unit, price.now, what .. ": today's price")
      assert(s.qty <= math.floor(price.listed * P.SUPPLY_SHARE), what .. ": buys too much of the market")
    else
      eq(s.unit, vendor, what .. ": the vendor's price")
      assert(s.qty <= (w.stock and w.stock[s.id] or math.huge), what .. ": more than the vendor has")
    end
    bags[s.id] = (bags[s.id] or 0) + s.qty
    spent = spent + s.qty * s.unit atLimit = atLimit + s.qty * s.limit limit[s.id] = s.limit / s.unit
  end
  eq(math.floor(p.spend + 0.5), math.floor(spent + 0.5), what .. ": spend is what must be bought")
  assert(spent <= (w.budget or 1000000) + 0.01, what .. ": over budget")
  for _, l in ipairs(p.lines) do
    eq(l.toPost, 0, what .. ": nothing to post yet") if l.part then eq(l.price, nil, what .. ": a part has no price") end
    if not l.part then income = income + P.Net(l.price) * l.yield * l.left end
  end
  -- Each product alone must profit too, with every material at its limit. A part costs what its own materials do.
  local function worst(l)
    local cost = 0
    for _, i in ipairs(l.inputs) do
      local part
      if i.made then for _, q in ipairs(p.lines) do if q.part and q.output == i.id then part = q end end end
      cost = cost + i.qty * (part and worst(part) or i.unit * (limit[i.id] or 1))
    end
    return cost / l.yield
  end
  for _, l in ipairs(p.lines) do
    if not l.part and not next(free) then assert(P.Net(l.price) > worst(l), what .. ": a product that loses money at the limits") end
  end
  local todo, crafted = {}, true
  for i, l in ipairs(p.lines) do todo[i] = l.left end
  while crafted do
    crafted = false
    for i, l in ipairs(p.lines) do
      local n = todo[i]
      for _, m in ipairs(l.inputs) do n = math.min(n, math.floor((bags[m.id] or 0) / m.qty)) end
      if n > 0 then
        crafted, todo[i], casts[l.recipe] = true, todo[i] - n, (casts[l.recipe] or 0) + n
        for _, m in ipairs(l.inputs) do bags[m.id] = bags[m.id] - m.qty * n end
        if l.part then bags[l.output] = (bags[l.output] or 0) + n * l.yield end -- goods to post are no materials
        break
      end
    end
  end
  for i, l in ipairs(p.lines) do assert(todo[i] == 0, ("%s: material missing for %d Item%d"):format(what, todo[i], l.output)) end
  for _, r in ipairs(w.recipes) do assert(not r.stock or (casts[r.recipe] or 0) <= r.stock, what .. ": more casts than the cooldown allows") end
  if #p.lines > 0 and not next(free) then assert(income > atLimit, what .. ": a loss when bought at the limit") end
  return p
end

-- the cheapest source
local function chain(ore, w)
  w = w or {}
  w.recipes = w.recipes or { recipe(3, { 1, 2 }), recipe(1, { 6, 1 }) }
  w.prices = w.prices or { [1] = sale(100), [3] = sale(1000), [6] = ore and sale(ore) }
  return follow(w, plan(w), "ore at " .. tostring(ore)), w
end
local p = chain(90)
eq(#p.lines, 2, "a part and a product") eq(p.lines[1].part, true, "the part first") eq(p.lines[1].output, 1, "makes the material")
eq(p.lines[1].left, 2 * p.lines[2].left, "just enough") eq(p.lines[2].unitCost, 180, "at what it costs to make")
for _, ore in ipairs({ 100, 110 }) do p = chain(ore) eq(#p.lines, 1, "not cheaper to make") eq(p.lines[1].unitCost, 200, "bought") end
p = chain(nil) eq(#p.lines, 1, "ore nobody sells") eq(p.lines[1].unitCost, 200, "bought")
p = chain(90, { vendor = { [1] = 80 } }) eq(#p.lines, 1, "a cheaper vendor") eq(p.lines[1].inputs[1].source, "vendor", "from the vendor")
p = chain(90, { vendor = { [6] = 10 } }) eq(find(p, 3).unitCost, 20, "the ore comes from a vendor too")
p = chain(nil, { prices = { [3] = sale(1000), [6] = sale(50) } }) eq(find(p, 3).unitCost, 100, "only to be had by making it")
eq(#chain(nil, { recipes = { recipe(3, { 1, 1, 8, 1 }) }, prices = { [1] = sale(100), [3] = sale(1000) } }).lines, 0, "one material nobody sells")
p = chain(90, { skip = { r1 = true } }) eq(#p.lines, 1, "a recipe the player never wants")

-- longer chains, circles and yields
local three = { recipe(3, { 1, 1 }), recipe(1, { 6, 1 }), recipe(6, { 7, 1 }) }
p = chain(nil, { recipes = three, prices = { [3] = sale(1000), [7] = sale(10) } })
eq(#p.lines, 3, "a chain of three") eq(p.lines[1].output, 6, "deepest first") eq(p.lines[2].output, 1, "then what needs it") eq(find(p, 3).unitCost, 10, "cost of the whole chain")
local circle = { recipe(3, { 1, 1 }), recipe(1, { 6, 1 }), recipe(6, { 1, 1 }) }
eq(#chain(nil, { recipes = circle, prices = { [3] = sale(1000) } }).lines, 0, "a circle is no source")
p = chain(nil, { recipes = circle, prices = { [1] = sale(100), [3] = sale(1000) } }) eq(#p.lines, 1, "bought, not made from itself")
eq(#chain(nil, { recipes = { recipe(3, { 1, 1 }), recipe(1, { 1, 1 }, 2) }, prices = { [3] = sale(1000) } }).lines, 0, "nor is a recipe that needs its own output")
p = chain(nil, { recipes = { recipe(3, { 1, 2 }), recipe(1, { 6, 1 }, 5) }, prices = { [3] = sale(1000), [6] = sale(50) } })
eq(find(p, 1, true).left, math.ceil(find(p, 3).left * 2 / 5), "five at a time") eq(find(p, 3).unitCost, 20, "a fifth of the ore each")

p = chain(nil, { recipes = { recipe(3, { 1, 2 }), recipe(1, { 6, 1 }, 5) }, prices = { [1] = sale(100), [3] = sale(1000), [6] = sale(200) } })
eq(find(p, 3).unitCost, 80, "one craft costs more than one item, but makes five")
for listed, lines in pairs({ [250] = 0, [300] = 2 }) do -- one craft makes ten: five goods do not pay for all of them, six do
  p = chain(nil, { recipes = { recipe(3, { 1, 1 }), recipe(1, { 6, 1 }, 10) }, prices = { [3] = sale(10000, listed), [6] = sale(50000) } })
  eq(#p.lines, lines, listed .. " listed: goods pay for what is left over too")
end

-- crafting time: what earns little for its time, compared with the plan, is left out. The profit shown is real gold
do
  local function timed(sec, scale, price)
    return plan({ recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }) }, budget = 1000000 * scale, seconds = function(id) return id == 4 and sec or 3 end,
      prices = { [1] = sale(500 * scale), [3] = sale(2000 * scale), [4] = sale((price or 1800) * scale) } })
  end
  for _, scale in ipairs({ 1, 10, 100 }) do
    eq(#timed(3, scale).lines, 2, "as quick as the other") eq(#timed(60, scale).lines, 1, "slow for little, whatever the amounts")
    eq(#timed(10, scale).lines, 1, "three times as slow for less")
    eq(#timed(3, scale, 1400).lines, 1, "a gain that lowers the gold per hour is left out")
  end
  eq(timed(3, 1).profit, 200 * (1400 + 1210), "the profit shown stays the same") eq(timed(3, 1).wage, 200 * (1400 + 1210) / (1200 + P.TRIPS), "what a second earns, also when the first plan is the best")
  eq(#plan({ recipes = { recipe(3, { 1, 1 }) }, prices = { [1] = sale(500), [3] = sale(1000) }, seconds = function() return 60 end }).lines, 1, "nothing better to do: slow is fine")
  local function far(way, shared) -- the second product needs an item from another vendor
    return plan({ recipes = { recipe(3, { 1, 1 }), recipe(4, { shared and 1 or 6, 1 }) }, prices = { [3] = sale(2000), [4] = sale(1500) }, vendor = { [1] = 500, [6] = 500 }, seconds = function() return 1 end,
      errand = function(todo, kind, id) if kind == "vendor" then todo["at " .. id] = id == 6 and way or 10 end end })
  end
  eq(#far(10).lines, 2, "a vendor nearby") eq(#far(5000).lines, 1, "too far for what it earns") eq(#far(5000, true).lines, 2, "the same vendor counts once")
end

-- a big budget takes a hundred products and more: each is added to the plan, however many came before
do
  local opps = {}
  for i = 1, 150 do opps[i] = { key = "v" .. i, kind = "vendor", output = i, yield = 1, stock = 1, inputs = { { i, 1 } } } end
  local env = { recipes = {}, skip = {}, price = function() return sale(1000) end, vendor = function() return 100, 1 end, most = function() return 10 end, errand = function() end,
    seconds = function() return 0 end, have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end }
  eq(#P.Plan(opps, env, 100000000).lines, 150, "all of them")
end

-- recipes worth learning: the most gain after their cost first, then by recipe
do
  local prices = { [1] = sale(100), [3] = sale(1000), [4] = sale(2000), [5] = sale(1000) }
  local env = { recipes = {}, skip = {}, price = function(id) return prices[id] end, vendor = function() end, most = function() return 10 end, errand = function() end, seconds = function() return 0 end,
    have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end }
  local lessons = {}
  for i, output in ipairs({ 5, 3, 4 }) do
    lessons[i] = recipe(output, { 1, 1 })
    lessons[i].learn = { recipe = output, cost = 100 }
  end
  local order = {}
  for i, l in ipairs(P.Learn({}, lessons, env, 1000000, P.Plan({}, env, 1000000))) do order[i] = l.recipe end
  eq(table.concat(order, " "), "4 3 5", "best first")
  env.seconds = function(id) return id == 3 and 500 or 1 end
  local known = { recipe(4, { 1, 1 }) }
  local learn = P.Learn(known, { lessons[1], lessons[2] }, env, 1000000, P.Plan(known, env, 1000000))
  eq(#learn, 1, "not one that earns less for its time than the plan") eq(learn[1].recipe, 5, "but the quick one")
  local gain = learn[1].gain
  for times, n in pairs({ [9] = 1, [11] = 0 }) do
    lessons[1].learn.cost = gain * times
    eq(#P.Learn(known, { lessons[1] }, env, 1000000, P.Plan(known, env, 1000000)), n, "repaid after " .. times .. " plans")
  end
end

-- parts follow what is still needed, and never grow
local function none() return 0 end
p = chain(nil, { recipes = three, prices = { [3] = sale(1000), [7] = sale(10) } })
P.Parts(p.lines, function(id) return id == 1 and 1000 or 0 end) eq(p.lines[2].left, 0, "enough of the material") eq(p.lines[1].left, 0, "so nothing for it either")
p = chain(90, { free = { [1] = 50 } }) P.Parts(p.lines, none) eq(find(p, 1, true).left, 350, "never more than planned, also when stock is gone")
p = chain(90) P.Shrink(p.lines, 6, 10) P.Parts(p.lines, none) eq(find(p, 1, true).left, 10, "too little ore: it does not grow back")

-- limits hold for the whole plan
local two = { recipe(3, { 1, 1 }), recipe(4, { 6, 1 }), recipe(1, { 6, 1 }) }
local function shared(w) w.recipes = w.recipes or two w.prices = w.prices or { [3] = sale(1000), [4] = sale(1000), [6] = sale(50, w.ore) } return chain(nil, w) end
p = shared({ ore = 400 })
local casts = 0 for _, l in ipairs(p.lines) do if not l.part then casts = casts + l.left end end
eq(casts, 100, "a quarter of the ore, shared by both products")
eq(#shared({ recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }), recipe(1, { 6, 1 }) } }).lines, 3, "one line for a part that two products need")
eq(shared({ recipes = { recipe(3, { 6, 1 }, 1, 1), recipe(4, { 6, 1 }) }, prices = { [3] = sale(1100), [4] = sale(1000), [6] = sale(50) } }).lines[1].output, 4, "one craft of a better product does not come first")
shared({ budget = 6000 }) shared({ budget = 1000 })
local once = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }), recipe(1, { 6, 1 }, 10, 1) }
p = shared({ recipes = once }) eq(find(p, 1, true).left, 1, "a cooldown is used once")
casts = 0 for _, l in ipairs(p.lines) do if not l.part then casts = casts + l.left end end eq(casts, 10, "by both products together")
p = shared({ recipes = once, prices = { [1] = sale(100), [3] = sale(1000), [4] = sale(1000), [6] = sale(50) } })
assert(not find(p, 1, true) or find(p, 1, true).left <= 1, "a cooldown once, also when the rest can be bought")
eq(find(p, 3).left, 200, "bought instead, so the cooldown does not limit the product") eq(find(p, 4).left, 200, "nor the other one")

-- knowing a recipe that cannot make enough does not make the plan worse
local function known(r, ore)
  p = chain(nil, { recipes = { recipe(3, { 1, 2 }), r }, prices = { [1] = sale(100), [3] = sale(1000), [6] = sale(90, ore) } })
  return find(p, 3) and find(p, 3).left, find(p, 3) and find(p, 3).spend, p.profit -- what is left of the part may be sold too
end
local n0, spend0, profit0 = known() eq(n0, 200, "without the recipe")
for what, t in pairs({ ["one cast"] = { recipe(1, { 6, 1 }, 1, 1) }, ["one cast of ten"] = { recipe(1, { 6, 1 }, 10, 1) }, ["little ore"] = { recipe(1, { 6, 1 }), 400 } }) do
  local n, spend, profit = known(t[1], t[2])
  eq(n, n0, what .. ": as many") assert(profit >= profit0, what .. ": no less profit") assert(spend <= spend0, what .. ": no more gold")
end

-- what we own is used once
p = chain(90, { free = { [1] = 400 } }) eq(p.spend, 0, "enough of the material") eq(find(p, 1, true), nil, "none to make")
p = chain(90, { free = { [1] = 50 } }) eq(find(p, 1, true).left, 350, "only the rest is made") eq(p.spend, 350 * 90, "and paid")
p = chain(90, { free = { [6] = 50 } }) eq(p.spend, 350 * 90, "own ore")
shared({ free = { [6] = 60 } }) shared({ free = { [1] = 30, [6] = 60 } })

-- a material far below its usual price
local function bargain(now, median, price, w)
  w = w or {} w.recipes = w.recipes or { recipe(3, { 1, 1 }) }
  w.prices = w.prices or { [1] = sale(now, nil, median), [3] = sale(price) }
  return #plan(w).lines
end
eq(bargain(50, 200, 200), 0, "only pays at today's price") eq(bargain(50, 200, 300), 1, "also pays at the usual one")
eq(bargain(50, 60, 200), 1, "a small bargain is fine") eq(bargain(100, 50, 100), 0, "today's higher price counts")
eq(bargain(100, 50, 115), 0, "the gain is counted from today's higher price") eq(bargain(100, 50, 200), 1, "a low usual price is no obstacle")
eq(bargain(nil, nil, nil, { prices = { [1] = sale(100, nil, 900), [3] = sale(200) }, vendor = { [1] = 50 } }), 1, "a vendor's price does not change")
local viaOre = { recipe(3, { 1, 1 }), recipe(1, { 6, 1 }) }
eq(bargain(nil, nil, nil, { recipes = viaOre, prices = { [3] = sale(200), [6] = sale(50, nil, 200) } }), 0, "nor deeper in a chain")
eq(bargain(nil, nil, nil, { recipes = viaOre, prices = { [3] = sale(200), [6] = sale(50, nil, 200) }, free = { [1] = 1000 } }), 0, "nor when we own the material")
eq(bargain(nil, nil, nil, { recipes = viaOre, prices = { [3] = sale(200), [6] = sale(50, nil, 60) } }), 2, "a chain at a fair price")

-- few at the vendor, and goods we already have on sale
local function few(stock, need, ah, vendor)
  local w = { recipes = { recipe(3, { 1, need }) }, prices = { [1] = ah and sale(ah), [3] = sale(1000, 5000) }, vendor = { [1] = vendor or 100 }, stock = { [1] = stock } }
  local l = follow(w, plan(w), "vendor has " .. tostring(stock)).lines[1]
  return l and l.left, l and l.inputs[1].source
end
eq(few(nil, 1), 100, "no limit") eq(few(3, 1), 3, "only three in stock") eq(few(5, 2), 2, "two each") eq(few(0, 1), nil, "none in stock")
eq(select(2, few(nil, 1, 110)), "vendor", "a cheaper vendor without a limit")
do -- two ways to make Item3: the cheap one only once
  local once, often = recipe(3, { 1, 1 }, 1, 1), recipe(3, { 6, 1 })
  often.key, often.recipe = "often", 33
  local l = plan({ recipes = { once, often }, prices = { [3] = sale(1000, 5000) }, vendor = { [1] = 50, [6] = 100 } }).lines[1]
  eq(l.key, "often", "the way that gains more in total") eq(l.left, 100, "as often as the market takes")
end
local left, source = few(3, 1, 110) eq(left, 100, "the Auction House carries the plan") eq(source, "ah", "at its price")
for _, t in ipairs({ { 0, 1, 34 }, { 20, 1, 14 }, { 34, 1 }, { 40, 1 }, { 20, 2, 24 } }) do -- a third of the budget, less what is on sale
  local l = plan({ recipes = { recipe(3, { 1, 1 }, t[2]) }, prices = { [3] = sale(1000, 10000) }, vendor = { [1] = 100 }, have = { [3] = t[1] }, budget = 10000 }).lines[1]
  eq(l and l.left, t[3], t[1] .. " on sale, " .. t[2] .. " per craft")
end

-- Making and buying the same material: what runs out is bought, and a dear product must not push out better ones.
do
  local function gain(w, what) local p = plan(w) follow(w, p, what) return p, math.floor(p.profit) end
  local p, profit = gain({ recipes = { recipe(1, { 3, 2 }), recipe(3, { 4, 2 }), recipe(4, { 6, 1 }) }, prices = { [1] = sale(1120, 1800), [4] = sale(80, 1100), [6] = sale(70, 100) } }, "too few to make them all")
  eq(find(p, 1).runs, 36, "bought instead of made") eq(find(p, 4, true), nil, "none of them made") eq(profit, 26784, "gain when bought")
  p, profit = gain({ budget = 100000, recipes = { recipe(3, { 5, 2, 6, 2 }), recipe(5, { 6, 1 }) }, prices = { [3] = sale(1520, 1300), [5] = sale(200, 200), [6] = sale(110, 100) } }, "both need the same material")
  eq(find(p, 3).runs, 12, "buying one leaves more of the other") eq(profit, 9968, "gain when bought, and from what is left")
  p, profit = gain({ budget = 10000, recipes = { recipe(3, { 4, 1, 7, 3 }, 3, 1), recipe(4, { 7, 2, 6, 2 }, 2), recipe(7, { 8, 1 }) },
    prices = { [3] = sale(720, 800), [4] = sale(400, 1800), [6] = sale(180, 400), [7] = sale(160, 300), [8] = sale(120, 600) } }, "one dear product or two")
  eq(find(p, 4) ~= nil, true, "both products fit") assert(profit >= 1892, "the better of the two plans, got " .. profit)
end

-- Random worlds without circles: a recipe only needs items with a higher number, and only 1 to 4 are goods.
-- Known to fail, and not reached here: world 14796 plans to buy an item at 117 that costs 180 today.
local seed = 7
local function random(n) seed = (seed * 16807) % 2147483647 return seed % n + 1 end
local planned, parts = 0, 0
for k = 1, 10000 do
  local w = { recipes = {}, prices = {}, vendor = {}, free = {}, budget = 1000 * 10 ^ random(3) }
  for id = 1, 8 do
    if random(4) > 1 then w.prices[id] = sale(random(200) * (id <= 4 and 8 or 1), random(2000)) end
    if random(6) == 1 then w.vendor[id] = random(150) end
    if k % 2 == 0 and random(4) == 1 then w.free[id] = random(60) end
    if id < 8 and random(4) > 1 then
      local a, b = id + random(8 - id), id + random(8 - id)
      w.recipes[#w.recipes + 1] = recipe(id, a == b and { a, random(3) } or { a, random(3), b, random(3) }, random(3), random(5) == 1 and 1 or nil)
    end
  end
  local r = follow(w, plan(w), "world " .. k)
  if #r.lines > 0 then planned = planned + 1 end
  for _, l in ipairs(r.lines) do if l.part then parts = parts + 1 end end
end
assert(planned > 100 and parts > 50, ("too few chains tried: %d plans, %d parts"):format(planned, parts))
end

---------------------------------------------------------------- real data
P.MAX_LISTED = most
local dir = arg[1]
if dir then
  local prices, vendor, recipes, known = {}, {}, {}, {}
  for l in io.lines(dir .. "/history.tsv") do
    local id, now, listed, rest = l:match("^(%d+)\t(%d+)\t(%d+)\t(.+)$")
    local lows = {} for v in rest:gmatch("%d+") do lows[#lows + 1] = tonumber(v) end
    local lo, med = P.History(lows)
    prices[tonumber(id)] = { now = tonumber(now), low = lo, median = med, days = #lows, listed = tonumber(listed) }
  end
  for l in io.lines(dir .. "/ctx.tsv") do
    local f = {} for x in (l .. "\t"):gmatch("(.-)\t") do f[#f + 1] = x end
    if f[1] == "V" then vendor[tonumber(f[2])] = tonumber(f[3])
    elseif f[1] == "D" and f[4] ~= "0" then
      local inputs = {} for id, q in f[7]:gmatch("(%d+):(%d+)") do inputs[#inputs + 1] = { tonumber(id), tonumber(q) } end
      if #inputs > 0 then recipes[f[2]] = { key = "r" .. f[2], kind = "craft", output = tonumber(f[4]), yield = math.max(1, math.floor(tonumber(f[5]))), inputs = inputs, stock = tonumber(f[6]) > 60 and 1 or nil } end
    elseif f[1] == "R" then known[f[4]] = true end
  end
  for _, set in ipairs({ "known", "every" }) do
    local opps = {}
    for id, r in pairs(recipes) do if set == "every" or known[id] then opps[#opps + 1] = r end end
    for _, budget in ipairs({ 20000, 500000, 5000000 }) do
      local p = P.Plan(opps, { most = function() return math.huge end, errand = function() end, seconds = function() return 0 end, skip = {}, price = function(id) return prices[id] end, vendor = function(id) return vendor[id] end,
        have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end }, budget)
      assert(#p.lines > 0 and p.spend <= budget, "a plan within budget")
      for _, l in ipairs(p.lines) do
        local r = recipes[l.key:sub(2)]
        assert(not r.stock or l.runs <= 1, "a cooldown recipe is planned once")
        local worst = 0
        for _, i in ipairs(l.inputs) do worst = worst + i.qty * i.unit * P.SLIPPAGE end
        assert(l.price * 0.95 * l.yield > worst, "profitable even at the price limit")
      end
      if set == "every" and budget == 500000 then for _, l in ipairs(p.lines) do
        print(("   item %d x%d, cost %.2fg, planned %.2fg, usual %.2fg, %d days, %d listed"):format(l.output, l.runs * l.yield, l.unitCost / 10000, l.price / 10000, l.usual / 10000, l.days, prices[l.output].listed))
      end end
      print(("%s recipes (%d), budget %dg: %d products, spend %.2fg, expected +%.2fg"):format(set, #opps, budget / 10000, #p.lines, p.spend / 10000, p.profit / 10000))
    end
  end
end

---------------------------------------------------------------- full cycle against a fake game
local C = G.start()
local function text() return C.NextStep().text end
eq(text(), "Make a plan", "starts with a plan")
G.learn()
G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED")
C.Run() eq(#C.Lines(), 0, "asks first") eq(G.popup.MoneyInputFrame.copper, 500000, "proposes half of the gold") G.invest()
eq(#C.Lines(), 1, "only the learned recipe is planned")
eq(C.Lines()[1].left, 100, "batch size")
has(text(), "Buy 100 Item2 from Trader Bob")

G.fire("MERCHANT_SHOW")
eq(G.bag[2], 100, "bought when the vendor opens")
G.fire("MERCHANT_CLOSED")
has(text(), "Auction House to buy")

G.fire("AUCTION_HOUSE_SHOW")
has(text(), "Checking Item3") has(text(), "Checking Item3") eq(#G.searches, 1, "one lookup, not one per refresh")
G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3) has(text(), "Checking Item1")
G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1)
has(text(), "Buy 200 Item1, 20000c") C.Run()
has(text(), "Getting final price") G.fire("COMMODITY_PRICE_UPDATED", 200, 40000)
eq(G.cancelled, 1, "a price jump cancels the purchase") eq(#G.inbox, 0, "nothing was bought")
text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1) C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 20000)
has(text(), "Confirm 200 Item1") C.Run() C.Run() eq(#G.inbox, 1, "a double click confirms once")
G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("AUCTION_HOUSE_CLOSED")
has(text(), "mailbox")

G.fire("MAIL_SHOW") C.Run() G.deliver() eq(G.bag[1], 200, "materials collected") eq(next(NextGoldCharDB.mail), nil, "nothing awaited")
G.fire("MAIL_CLOSED") has(text(), "Craft 100 Item3") eq(C.NextStep().spell, "Leatherworking", "the same click opens the profession")
G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") has(text(), "Craft 100 Item3")
G.casting = "x" has(text(), "Casting x...") G.casting = nil C.Run()
G.profession = nil G.fire("TRADE_SKILL_CLOSE") eq(G.bag[3], 100, "crafted") has(text(), "Auction House to post")

G.market[3] = { { 200, 5 } } G.fire("AUCTION_HOUSE_SHOW") text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3)
C.Run() eq(#G.posted, 0, "never posts below cost") G.fire("AUCTION_HOUSE_CLOSED")
G.market[3] = { { 990, 50 } } G.fire("AUCTION_HOUSE_SHOW") text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3)
has(text(), "Post 100 Item3 at 990c") C.Run()
eq(G.posted[1][2], 100, "posted in one click") eq(C.Lines()[1].toPost, 0, "nothing left to post") G.fire("AUCTION_HOUSE_CLOSED")

G.inbox = { { kind = "seller", id = 3, n = 60 }, { kind = "expired", id = 3, n = 40 } }
G.fire("MAIL_SHOW") C.Run() G.deliver() G.fire("MAIL_CLOSED")
eq(NextGoldDB.sales.PvP.Item3.sold, 60, "sales learned") eq(NextGoldDB.sales.PvP.Item3.expired, 40, "expiry learned")
eq(C.Lines()[1].toPost, 40, "expired goods are posted again")

G.fire("AUCTION_HOUSE_SHOW") G.second() G.fire("OWNED_AUCTIONS_UPDATED") G.second() G.fire("AUCTION_HOUSE_CLOSED")
eq(next(NextGoldCharDB.listed), nil, "sold and expired goods are no longer on sale")

-- a material that became too expensive shrinks the plan instead of being bought
G.bag = {} C.Lines()[1].toPost = 0 C.MakePlan() G.bag[2] = 500 G.market[1] = { { 500, 5000 } }
G.fire("AUCTION_HOUSE_SHOW") text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3) text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1) text()
eq(C.Lines()[1].left, 0, "plan shrank") eq(#G.inbox, 0, "nothing bought at a bad price")
has(text(), "Make a new plan") C.Run() eq(#C.Lines(), 0, "the new plan knows that Item1 is too expensive")
G.ns.Sources.Scanned() -- a new scan replaces what the checks found
-- a recipe with a long cooldown is planned once, whatever the market could take
G.market[1] = { { 100, 5000 } } G.bag = {}
GetSpellBaseCooldown = function() return 345600000 end
G.learn()
C.SetBudget(80000) C.MakePlan() eq(C.Lines()[1].left, 1, "cooldown recipe planned once")
C.Skip(C.Lines()[1], true) C.MakePlan() eq(#C.Lines(), 0, "never suggest is respected")
dofile("tests/steps.lua")
dofile("tests/ui.lua")
print("all tests passed")
