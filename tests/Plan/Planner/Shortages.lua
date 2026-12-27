-- Exercises shrinking plan lines when materials are short.
local G, P = ...
local eq = G.eq

local lines = { { kind = "craft", left = 3, runs = 9, inputs = { { id = 2, qty = 2, unit = 1 } } }, { kind = "vendor", left = 7, inputs = { { id = 2, qty = 1 } } },
  { kind = "craft", left = 4, runs = 4, inputs = { { id = 2, qty = 1, unit = 1 } } }, { kind = "craft", left = 5, runs = 5, inputs = { { id = 4, qty = 1, unit = 1 } } } }
local short = P.Shortages(lines, function(id) return id == 2 and 1 or 5 end)
eq(#short, 1, "one material is short") eq(short[1].qty, 9, "for what is left to craft")
lines[1].spend, lines[1].profit, lines[3].spend, lines[3].profit = 90, 45, 40, 20
P.Shrink(lines, 2, 8)
for i, left in ipairs({ 3, 7, 2, 5 }) do eq(lines[i].left, left, "shrunk line " .. i) end
eq(lines[1].spend, 90, "a line that is not shrunk keeps its cost") eq(lines[3].spend, 20, "half the runs, half the cost") eq(lines[3].profit, 10, "and half the gain")
