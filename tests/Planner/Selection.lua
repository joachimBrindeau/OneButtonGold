-- Exercises the planner’s price, volume, budget limits.
local G, P, F = ...
local eq, recipe = G.eq, F.recipe

local function target(listed, sold, expired, share, demand) return P.Target(listed, sold, expired, share or P.BASE.listed, demand) end
eq(target(5000, 0, 0), 100, "2% of listings") eq(target(5000, 0, 0, 0.05), 250, "or more") eq(target(1000, 0, 5, 0.05), 25, "expired goods lower that too")
local most = P.BASE.maxListed
P.BASE.maxListed = P.BASE.listed -- the tests below are about the other limits
eq(target(63, 0, 0), 1, "thin market starts at one")
eq(target(63, 10, 0), 20, "own sales raise the target")
eq(target(400, 300, 0, 0.05, 200), 200, "not above what sells") eq(target(400, 300, 0, 0.05, 0), 20, "which never lowers the first batch")
eq(target(5000, 0, 5), 50, "expired goods lower it")
eq(target(63, 60, 50), 70, "expired goods count against sales")
eq(target(63, 10, 40), 1, "mostly expired") eq(target(63, 2.6, 0), 5, "whole numbers")
local low, median = P.History({ 500, 100, 900, 200, 300 })
local low4, median4 = P.History({ 400, 100, 300, 200 }) eq(low4, 100, "the low end of four days") eq(median4, 200, "the lower one in the middle")
eq(low, 200, "low end") eq(median, 300, "median")

do -- what a check found within our limit is all that a new plan buys: the rest of the gold goes elsewhere
  local function runs(supply, product)
    local prices = { [1] = F.sale(1000, 5000), [2] = F.sale(100, 5000), [3] = F.sale(900, 5000), [4] = F.sale(100, 5000) }
    prices[2].supply = supply
    local l = F.find(F.plan({ recipes = { recipe(1, { 2, 1 }), recipe(3, { 4, 1 }) }, prices = prices, budget = 10000 }), product)
    return l and l.runs
  end
  eq(runs(nil, 1), 34, "a third of the gold") eq(runs(5, 1), 5, "only what was found") eq(runs(0, 1), nil, "nothing found") eq(runs(0, 3), 34, "the other product stays")
end

for _, t in ipairs({ -- today's price, the low end, the median and the days of history, then the lines of the plan
  { 900, 300, 400, 9, 1, "good history" },
  { 900, 90, 100, 9, 0, "a one-day spike is not trusted" },
  { 900, 900, 900, 4, 0, "too little history" },
  { 90, 300, 400, 9, 0, "a crash today is respected" },
}) do
  local sale = { now = t[1], low = t[2], median = t[3], days = t[4], listed = 500 }
  eq(#F.plan({ recipes = { recipe(1, { 2, 1 }) }, prices = { sale }, vendor = { [2] = 100 }, budget = 100000 }).lines, t[5], t[6])
end

-- Products a, b, ... make items 101, 102, ... from one Item2, which a vendor sells for 100c.
local function sale(now, listed) return { now = now, low = now, median = now + 1, days = 5, listed = listed or 5000 } end
local function make(count, o)
  local recipes, prices, have = {}, { [2] = o.material }, {}
  for i = 1, count do
    local id = 100 + i
    recipes[i] = recipe(o.same and 101 or id, { 2, 1 }, o.yield)
    recipes[i].key = string.char(96 + i) -- two ways to one product are two recipes
    prices[id], have[id] = sale(o.now or 900, o.listed), o.have
  end
  return F.plan({ recipes = recipes, prices = prices, vendor = { [2] = not o.noVendor and 100 or nil }, have = have, free = { [2] = o.free }, budget = o.budget })
end
local function runs(p) local n = 0 for _, l in ipairs(p.lines) do n = n + l.runs end return n end
eq(#make(1, { now = 115 }).lines, 0, "a loss when bought at the price limit") eq(#make(1, { now = 117 }).lines, 1, "any gain at that limit, with 5 days of history")
eq(runs(make(1, { budget = 10000 })), 34, "one product uses a third of the budget")
eq(make(4, { budget = 10000 }).spend, 10000, "all products together stay within the budget")
eq(#make(13, {}).lines, 13, "as many products as pay") eq(#make(2, { same = true }).lines, 1, "one line per product")
eq(#make(1, { budget = 100, now = 200 }).lines, 0, "one costs more than a product may use")
eq(#make(1, { budget = 400, now = 200 }).lines, 1, "small amounts count with a small budget")
eq(runs(make(1, { have = 40 })), 60, "goods we already have count")
P.BASE.maxListed = most -- gold that would stay unused buys more of each product, up to 5% of what is listed
eq(runs(make(1, { listed = 1000 })), 50, "5% when there is gold left") eq(runs(make(1, { listed = 1000, have = 40 })), 10, "less what we already have")
eq(runs(make(4, { listed = 1000, budget = 8800 })), 80, "2% when that uses nine tenths of the gold") eq(runs(make(4, { listed = 1000, budget = 10000 })), 100, "more when it does not")
P.BASE.maxListed = P.BASE.listed
eq(make(1, { free = 100 }).spend, 0, "own materials cost nothing") eq(make(2, { free = 100 }).spend, 10000, "but are used once")
for count = 1, 2 do eq(runs(make(count, { noVendor = true, material = sale(100, 100) })), 25, "a quarter of the listed materials") end
local cheap, free = make(1, { material = sale(80) }).lines[1].inputs[1], make(1, { material = sale(0) }).lines[1].inputs[1]
eq(cheap.source, "ah", "cheapest source") eq(cheap.unit, 80, "its price") eq(free.source, "vendor", "a price of zero is no price")
local five = make(1, { yield = 5, now = 50 }).lines[1]
eq(five.unitCost, 20, "cost per unit") eq(five.runs, 20, "runs of five") eq(five.usual, 51, "usual price is the median")

-- One product gains the most, but takes the gold of two that gain more together.
do
  local recipes, prices, costs = {}, {}, {}
  for i = 1, 7 do
    local cost, gain = i == 1 and 3400 or 1650, i == 1 and 1000 or 900
    recipes[i] = recipe(100 + i, { i, 1 })
    costs[i], prices[100 + i] = cost, sale(math.ceil((cost + gain) / 0.95), 20)
  end
  local pauses, tried = 0, 0
  local function plan(budget, tell)
    return F.plan({ recipes = recipes, prices = prices, vendor = costs, pause = function() pauses = pauses + 1 end, budget = budget, tell = tell,
      seconds = function() tried = tried + 1 return 0 end })
  end
  local p = plan(10000)
  eq(#p.lines, 6, "six small ones instead of the large one and four") eq(p.spend, 9900, "for the same gold")
  for _, l in ipairs(p.lines) do eq(l.output ~= 101, true, "without the one that gains the most alone") end
  eq(p.listed, nil, "nothing of the search is saved")
  assert(tried < 150, "what stays the same is not worked out again, tried " .. tried)
  do -- It tells what it looks at, and that changes nothing.
    local seen, rates = {}, {}
    local told = plan(10000, function(stage, what, at, all)
      if stage == "best" then rates[#rates + 1] = what end
      seen[#seen + 1] = stage == "without" and ("without %d of %d"):format(at, all) or stage
    end)
    eq(seen[1], "compare", "first how many there are") G.has(table.concat(seen, ","), "without 1 of 5,") G.has(table.concat(seen, ","), "without 5 of 5")
    eq(math.max(unpack(rates)), told.wage, "the best it told is the plan we get") eq(rates[1] < told.wage, true, "better than the first")
    eq(told.profit, p.profit, "the same plan") eq(#told.lines, #p.lines, "with the same products")
  end
  eq(#plan(100000).lines, 7, "all of them when there is gold for all")
  -- Batches that cost more than the gold are not tried one by one.
  recipes, pauses, prices[101] = { recipes[1] }, 0, sale(5000, 5000000)
  eq(plan(34000).lines[1].runs, 3, "as many as the gold allows") eq(pauses < 100, true, "found without counting down from 100000")
end

do -- three vendors on the way: the first search settles on a plan that only another price of time gets away from
  local opps, prices, goods = {}, {}, { { 500, 2369, 25, 300 }, { 300, 2348, 9, 350 }, { 800, 2716, 36, 400 } } -- cost, price, seconds, listed
  for i, g in ipairs(goods) do
    prices[100 + i] = { now = g[2], low = g[2], median = g[2], days = 9, listed = g[4] }
    opps[i] = { key = "r" .. i, recipe = i, takes = { { { key = "i" .. i, qty = 1 } } }, gives = { { key = "i" .. (100 + i), qty = 1 } } }
  end
  local env = G.env({ prices = prices, vendor = function(id) return goods[id] and goods[id][1] end, seconds = function(r) return goods[r][3] end })
  env.errand = function(todo, kind, id) todo[kind .. id] = 10 if kind == "vendor" then todo["at" .. id % 3] = 60 + 120 * (id % 3) end end
  local wage = G.planner().Plan(opps, env, 12000).wage
  assert(wage > 34, "the better plan, not the first one at 30.8: " .. wage)
end
