-- Exercises recounting the remaining crafts of plan parts.
local G, P, F = ...
local eq = G.eq
local sale, recipe, find, chain = F.sale, F.recipe, F.find, F.chain

local three = { recipe(3, { 1, 1 }), recipe(1, { 6, 1 }), recipe(6, { 7, 1 }) }
-- parts follow what is still needed, and never grow
local function none() return 0 end
local p = chain(nil, { recipes = three, prices = { [3] = sale(1000), [7] = sale(10) } })
P.Parts(p.lines, function(id) return id == 1 and 1000 or 0 end) eq(p.lines[2].left, 0, "enough of the material") eq(p.lines[1].left, 0, "so nothing for it either")
p = chain(90, { free = { [1] = 50 } }) P.Parts(p.lines, none) eq(find(p, 1, true).left, 350, "never more than planned, also when stock is gone")
p = chain(90) P.Shrink(p.lines, 6, 10) P.Parts(p.lines, none) eq(find(p, 1, true).left, 10, "too little ore: it does not grow back")
-- Counted again only while something changes, or a long plan would slow down every refresh.
local looks, parts = 0, 0
for _, l in ipairs(p.lines) do if l.part then parts = parts + 1 end end
P.Parts(p.lines, function() looks = looks + 1 return 0 end) eq(looks, parts, "nothing changed: one pass")
