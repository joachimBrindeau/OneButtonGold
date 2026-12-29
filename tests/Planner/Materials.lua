-- Exercises material requirements, buying limits, and shrinking lines when materials are short.
local G, P = ...
local eq = G.eq

local lines = { { recipe = 1, left = 3, runs = 9, inputs = { { id = 2, qty = 2, unit = 1 } } }, { left = 7, inputs = { { id = 2, qty = 1 } } },
  { recipe = 1, left = 4, runs = 4, inputs = { { id = 2, qty = 1, unit = 1 } } }, { recipe = 1, left = 5, runs = 5, inputs = { { id = 4, qty = 1, unit = 1 } } } }
local short = P.Shortages(lines, function(id) return id == 2 and 1 or 5 end)
eq(#short, 1, "one material is short") eq(short[1].qty, 9, "for what is left to craft")
lines[1].spend, lines[1].profit, lines[3].spend, lines[3].profit = 90, 45, 40, 20
P.Shrink(lines, 2, 8, function() return 0 end)
for i, left in ipairs({ 3, 7, 2, 5 }) do eq(lines[i].left, left, "shrunk line " .. i) end
eq(lines[1].spend, 90, "a line that is not shrunk keeps its cost") eq(lines[3].spend, 20, "half the runs, half the cost") eq(lines[3].profit, 10, "and half the gain")

do -- what a record holds tells what it is: a recipe makes goods, balances pay for an exchange, and a vendor sells the rest
  local inputs = { { id = 2, qty = 1, unit = 1 } }
  local craft, vendor, paid = { recipe = 1, left = 1, inputs = inputs }, { left = 1, inputs = inputs }, { exchange = {}, left = 1, inputs = {} }
  eq(P.Resells(craft), false, "a craft is not bought") eq(P.Inputs(craft), inputs, "it uses materials")
  eq(P.Resells(vendor), true, "vendor goods are bought") eq(#P.Inputs(vendor), 0, "and use none")
  eq(P.Resells(paid), false, "no gold buys what balances pay for") eq(#P.Inputs(paid), 0, "and it uses no materials")
end

do -- one line makes a material, another buys it: what is short is bought, whichever comes first
  local function line(made) return { recipe = 1, left = 1, inputs = { { id = 6, qty = 2, unit = made and 10 or 30, source = "ah", made = made } } } end
  for _, pair in ipairs({ { line(true), line() }, { line(), line(true) } }) do
    local need = P.Needs(pair)[6] eq(need.qty, 4, "for both") eq(need.made, nil, "bought") eq(need.unit, 30, "at what buying costs")
  end
  eq(P.Needs({ line(true), line(true) })[6].made, true, "made for both: not bought")
end

do -- a finished product says nothing about what its materials may cost for another
  local function product(left, price)
    return { recipe = 1, output = price, left = left, yield = 1, unitCost = 100, price = price, inputs = { { id = 1, qty = 1, unit = 100, source = "ah" } } }
  end
  local shortages = P.Shortages({ product(0, 120), product(1, 1000) }, function() return 0 end)
  eq(shortages[1].limit, 200, "the limit of the one still to make")
end

do -- leftovers made the product cheap so far, but the next run pays for every input: the limit must keep a gain on that
  local craft = { key = "r3", recipe = 1, output = 3, yield = 2 }
  local cheap = P.NewLine(craft, { { id = 1, qty = 2, unit = 100, source = "ah" } }, 0, { price = 200, usual = 200, days = 9, share = 1 })
  P.Grow(cheap, 1, { cost = 100, spend = 100, profit = 90 })
  local limit = P.Shortages({ cheap }, function() return 0 end)[1].limit
  eq(limit > 100 and limit < P.Net(200), true, "below what one sells for")
end

-- A product also made as a part can have a lower average cost when it uses already-made inputs.
local _, _, F = ...
local sale, recipe = F.sale, F.recipe
local world = {
  recipes = { recipe(1, { 6, 1, 3, 3 }), recipe(2, { 8, 2, 6, 1 }, 3), recipe(3, { 5, 1, 6, 3 }, 3),
    recipe(5, { 8, 3, 6, 1 }), recipe(6, { 7, 3 }, 3), recipe(7, { 8, 2 }, 2, 1) },
  prices = { sale(1368, 511), sale(208, 1253), [5] = sale(53, 222), [7] = sale(140, 468), [8] = sale(2, 650) },
  vendor = { [7] = 29 }, budget = 1000000,
}
local plan = F.plan(world)
assert(F.find(plan, 5) and F.find(plan, 5, true), "item 5 is both a product and a part")
F.follow(world, plan, "limits protect a product also made as a part")
