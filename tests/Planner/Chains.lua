-- Exercises which materials are made or bought.
local G, P, F = ...
local eq = G.eq
local sale, recipe, find, chain = F.sale, F.recipe, F.find, F.chain

local p = chain(90)
eq(#p.lines, 2, "a part and a product") eq(p.lines[1].part, true, "the part first") eq(p.lines[1].output, 1, "makes the material")
eq(p.lines[1].left, 2 * p.lines[2].left, "just enough") eq(p.lines[2].unitCost, 180, "at what it costs to make")
for _, ore in ipairs({ 100, 110 }) do p = chain(ore) eq(#p.lines, 1, "not cheaper to make") eq(p.lines[1].unitCost, 200, "bought") end
p = chain(nil) eq(#p.lines, 1, "ore nobody sells") eq(p.lines[1].unitCost, 200, "bought")
p = chain(90, { vendor = { [1] = 80 } }) eq(#p.lines, 1, "a cheaper vendor") eq(p.lines[1].inputs[1].source, "vendor", "from the vendor")
p = chain(90, { vendor = { [6] = 10 } }) eq(find(p, 3).unitCost, 20, "the ore comes from a vendor too")
p = chain(nil, { prices = { [3] = sale(1000), [6] = sale(50) } }) eq(find(p, 3).unitCost, 100, "only to be had by making it")
eq(#chain(nil, { recipes = { recipe(3, { 1, 1, 8, 1 }) }, prices = { [1] = sale(100), [3] = sale(1000) } }).lines, 0, "one material nobody sells")
p = chain(90, { recipes = { recipe(3, { 1, 1, 8, 1 }), recipe(1, { 6, 1 }) }, prices = { [1] = sale(100), [3] = sale(200), [6] = sale(90, nil, 500), [8] = sale(10) } })
eq(#p.lines, 1, "cheap to make only today") eq(p.lines[1].inputs[1].made, nil, "so bought")
p = chain(90, { skip = { r1 = true } }) eq(#p.lines, 1, "a recipe the player never wants")

-- longer chains, circles and yields
local three = { recipe(3, { 1, 1 }), recipe(1, { 6, 1 }), recipe(6, { 7, 1 }) }
p = chain(nil, { recipes = three, prices = { [3] = sale(1000), [7] = sale(10) } })
eq(#p.lines, 3, "a chain of three") eq(p.lines[1].output, 6, "deepest first") eq(p.lines[2].output, 1, "then what needs it") eq(find(p, 3).unitCost, 10, "cost of the whole chain")
do -- at most so many crafts in a row to make one material
  local function deep(parts) -- Item3 needs Item11, which needs Item12, and so on: only the last one is for sale
    local recipes = { recipe(3, { 11, 1 }) }
    for i = 1, parts do recipes[i + 1] = recipe(10 + i, { 11 + i, 1 }) end
    return #chain(nil, { recipes = recipes, prices = { [3] = sale(1000), [11 + parts] = sale(10) } }).lines
  end
  eq(deep(P.MAX_DEPTH), P.MAX_DEPTH + 1, "as deep as allowed") eq(deep(P.MAX_DEPTH + 1), 0, "no deeper")
end
local circle = { recipe(3, { 1, 1 }), recipe(1, { 6, 1 }), recipe(6, { 1, 1 }) }
eq(#chain(nil, { recipes = circle, prices = { [3] = sale(1000) } }).lines, 0, "a circle is no source")
p = chain(nil, { recipes = circle, prices = { [1] = sale(100), [3] = sale(1000) } }) eq(#p.lines, 1, "bought, not made from itself")
eq(#chain(nil, { recipes = { recipe(3, { 1, 1 }), recipe(1, { 1, 1 }, 2) }, prices = { [3] = sale(1000) } }).lines, 0, "nor is a recipe that needs its own output")
p = chain(nil, { recipes = { recipe(3, { 1, 2 }), recipe(1, { 6, 1 }, 5) }, prices = { [3] = sale(1000), [6] = sale(50) } })
eq(find(p, 1, true).left, math.ceil(find(p, 3).left * 2 / 5), "five at a time") eq(find(p, 3).unitCost, 20, "a fifth of the ore each")

-- What we own of a part lasts for the first product, so the part joins the plan after it. It still comes first, or what is
-- bought for it would get the lowest limit instead of what its products can pay.
p = chain(nil, { recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }), recipe(1, { 6, 1 }) }, free = { [1] = 2 },
  prices = { [3] = sale(1000, 100), [4] = sale(900, 100), [6] = sale(50) } })
eq(p.lines[1].part, true, "a part that joins later comes first too")
local bought = P.Shortages(p.lines, function(id) return id == 1 and 2 or 0 end)[1]
eq(bought.id, 6, "its ore is bought") eq(bought.limit, 50 * P.MAX_SLIPPAGE, "for as much as its products can pay")

p = chain(nil, { recipes = { recipe(3, { 1, 2 }), recipe(1, { 6, 1 }, 5) }, prices = { [1] = sale(100), [3] = sale(1000), [6] = sale(200) } })
eq(find(p, 3).unitCost, 80, "one craft costs more than one item, but makes five")
for listed, lines in pairs({ [250] = 0, [300] = 2 }) do -- one craft makes ten: five goods do not pay for all of them, six do
  p = chain(nil, { recipes = { recipe(3, { 1, 1 }), recipe(1, { 6, 1 }, 10) }, prices = { [3] = sale(10000, listed), [6] = sale(50000) } })
  eq(#p.lines, lines, listed .. " listed: goods pay for what is left over too")
end
