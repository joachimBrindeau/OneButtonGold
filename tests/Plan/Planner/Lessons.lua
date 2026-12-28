-- Exercises the value of learning recipes.
local G, P, F = ...
local eq = G.eq
local sale, recipe = F.sale, F.recipe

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
  lessons[2].learn.cost, order = 5000, {} -- Item3 and Item5 gain the same
  for i, l in ipairs(P.Learn({}, lessons, env, 1000000, P.Plan({}, env, 1000000))) do order[i] = l.recipe end
  eq(table.concat(order, " "), "4 5 3", "at the same gain, the cheaper one first") lessons[2].learn.cost = 100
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
