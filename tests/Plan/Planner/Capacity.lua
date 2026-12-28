-- Exercises plans with many products.
local G, P, F = ...
local eq, sale = G.eq, F.sale

-- a big budget takes a hundred products and more: each is added to the plan, however many came before
do
  local opps = {}
  for i = 1, 150 do opps[i] = { key = "v" .. i, kind = "vendor", output = i, yield = 1, stock = 1, inputs = { { i, 1 } } } end
  local env = { recipes = {}, skip = {}, price = function() return sale(1000) end, vendor = function() return 100, 1 end, errand = function() end,
    seconds = function() return 0 end, have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end }
  eq(#P.Plan(opps, env, 100000000).lines, 150, "all of them")
end

-- Bags: the first load is part of every plan, more of them cost trips. So goods that earn little for their room stay out.
do
  local function world(stacks, slots, more)
    return { recipes = { F.recipe(3, { 1, 1 }), F.recipe(4, { 6, 1 }) }, prices = { [1] = sale(100), [6] = sale(100), [3] = sale(1000), [4] = sale(200) }, slots = more,
      fills = function(id, n, extra) return math.ceil(n / (stacks[id] or 200)) / (slots + (extra or 0)) end }
  end
  local p = F.plan(world({}, 10)) eq(#p.lines, 2, "room for all") eq(p.loads, 1, "one load") eq(p.seconds, 0, "which costs nothing more")
  p = F.plan(world({ [4] = 1 }, 10)) eq(F.find(p, 3).runs, 200, "what fits stays") eq(F.find(p, 4).runs <= 10, true, "bulky goods for little: no more than fit")
  p = F.plan(world({ [3] = 1 }, 10)) eq(F.find(p, 3).runs < 10, true, "bulky goods leave room for others") eq(F.find(p, 4).runs, 200, "that need little") eq(p.loads, 1, "in one load")
  -- A long way to the vendor pays for more loads. More slots mean fewer of them.
  local function far(more)
    local w = world({ [3] = 1 }, 10, more) w.recipes[2] = nil
    w.errand = function(todo) todo.far = 600 end
    return F.plan(w)
  end
  p = far() eq(F.find(p, 3).runs, 200, "all of them") eq(p.loads, 20, "ten in each") eq(math.floor(p.seconds + 0.5), 600 + 19 * P.TRIPS, "each load after the first is a trip")
  eq(far(10).loads, 10, "twice the slots, half the loads")
end
