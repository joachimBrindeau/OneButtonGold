-- Exercises shrinking plan lines when materials are short.
local G, P = ...
local eq = G.eq

local lines = { { kind = "craft", left = 3, runs = 9, inputs = { { id = 2, qty = 2, unit = 1 } } }, { kind = "vendor", left = 7, inputs = { { id = 2, qty = 1 } } },
  { kind = "craft", left = 4, runs = 4, inputs = { { id = 2, qty = 1, unit = 1 } } }, { kind = "craft", left = 5, runs = 5, inputs = { { id = 4, qty = 1, unit = 1 } } } }
local short = P.Shortages(lines, function(id) return id == 2 and 1 or 5 end)
eq(#short, 1, "one material is short") eq(short[1].qty, 9, "for what is left to craft")
lines[1].spend, lines[1].profit, lines[3].spend, lines[3].profit = 90, 45, 40, 20
P.Shrink(lines, 2, 8, function() return 0 end)
for i, left in ipairs({ 3, 7, 2, 5 }) do eq(lines[i].left, left, "shrunk line " .. i) end
eq(lines[1].spend, 90, "a line that is not shrunk keeps its cost") eq(lines[3].spend, 20, "half the runs, half the cost") eq(lines[3].profit, 10, "and half the gain")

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
