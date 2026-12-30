-- Exercises the planner’s price, volume, budget limits.
local G, P = ...
local eq = G.eq

eq(P.Target(5000, 0, 0), 100, "2% of listings") eq(P.Target(5000, 0, 0, 0.05), 250, "or more") eq(P.Target(1000, 0, 5, 0.05), 25, "expired goods lower that too")
local most = P.BASE.maxListed
P.BASE.maxListed = P.BASE.listed -- the tests below are about the other limits
eq(P.Target(63, 0, 0), 1, "thin market starts at one")
eq(P.Target(63, 10, 0), 20, "own sales raise the target")
eq(P.Target(400, 300, 0, 0.05, 200), 200, "not above what sells") eq(P.Target(400, 300, 0, 0.05, 0), 20, "which never lowers the first batch")
eq(P.Target(5000, 0, 5), 50, "expired goods lower it")
eq(P.Target(63, 60, 50), 70, "expired goods count against sales")
eq(P.Target(63, 10, 40), 1, "mostly expired") eq(P.Target(63, 2.6, 0), 5, "whole numbers")
local low, median = P.History({ 500, 100, 900, 200, 300 })
local low4, median4 = P.History({ 400, 100, 300, 200 }) eq(low4, 100, "the low end of four days") eq(median4, 200, "the lower one in the middle")
eq(low, 200, "low end") eq(median, 300, "median")

do -- what a check found within our limit is all that a new plan buys: the rest of the gold goes elsewhere
  local function runs(supply)
    local function sale(now) return { now = now, low = now, median = now, days = 9, listed = 5000 } end
    local prices = { [1] = sale(1000), [2] = sale(100), [3] = sale(900), [4] = sale(100) }
    prices[2].supply = supply
    local out = {}
    for _, l in ipairs(P.Plan({ { key = "a", recipe = 1, takes = { { { key = "i" .. 2, qty = 1 } } }, gives = { { key = "i" .. 1, qty = 1 } } }, { key = "b", recipe = 1, takes = { { { key = "i" .. 4, qty = 1 } } }, gives = { { key = "i" .. 3, qty = 1 } } } },
      G.env({ prices = prices }), 10000).lines) do out[l.key] = l.runs end
    return out
  end
  eq(runs().a, 34, "a third of the gold") eq(runs(5).a, 5, "only what was found") eq(runs(0).a, nil, "nothing found") eq(runs(0).b, 34, "the other product stays")
end

local function plan(sale)
  return #P.Plan({ { key = "a", recipe = 1, takes = { { { key = "i" .. 2, qty = 1 } } }, gives = { { key = "i" .. 1, qty = 1 } } } },
    G.env({ prices = { sale }, vendor = function() return 100 end }), 100000).lines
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
    opps[i] = { key = string.char(96 + i), recipe = 1, takes = { { { key = "i" .. 2, qty = 1 } } }, gives = { { key = "i" .. (o.same and 101 or 100 + i), qty = o.yield or 1 } } }
    prices[100 + i] = sale(o.now or 900, o.listed)
  end
  return P.Plan(opps, G.env({ prices = prices, vendor = function() return not o.noVendor and 100 or nil end,
    have = function() return o.have or 0 end, free = function() return o.free or 0 end }), o.budget or 1000000)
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
  local opps, prices, costs = {}, {}, {}
  for i = 1, 7 do
    local cost, gain = i == 1 and 3400 or 1650, i == 1 and 1000 or 900
    opps[i] = { key = "p" .. i, recipe = i, takes = { { { key = "i" .. i, qty = 1 } } }, gives = { { key = "i" .. 100 + i, qty = 1 } } }
    costs[i], prices[100 + i] = cost, sale(math.ceil((cost + gain) / 0.95), 20)
  end
  local pauses = 0
  local function plan(budget)
    return P.Plan(opps, G.env({ prices = prices, vendor = function(id) return costs[id] end, pause = function() pauses = pauses + 1 end }), budget)
  end
  local p = plan(10000)
  eq(#p.lines, 6, "six small ones instead of the large one and four") eq(p.spend, 9900, "for the same gold")
  for _, l in ipairs(p.lines) do eq(l.key ~= "p1", true, "without the one that gains the most alone") end
  eq(p.listed, nil, "nothing of the search is saved")
  eq(#plan(100000).lines, 7, "all of them when there is gold for all")
  -- Batches that cost more than the gold are not tried one by one.
  opps, pauses, prices[101] = { opps[1] }, 0, sale(5000, 5000000)
  eq(plan(34000).lines[1].runs, 3, "as many as the gold allows") eq(pauses < 100, true, "found without counting down from 100000")
end
