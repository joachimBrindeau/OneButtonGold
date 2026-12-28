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
  for i, l in ipairs(P.Learn({}, lessons, select(2, P.Plan({}, env, 1000000)), 1000000)) do order[i] = l.recipe end
  eq(table.concat(order, " "), "4 3 5", "best first")
  lessons[2].learn.cost, order = 5000, {} -- Item3 and Item5 gain the same
  for i, l in ipairs(P.Learn({}, lessons, select(2, P.Plan({}, env, 1000000)), 1000000)) do order[i] = l.recipe end
  eq(table.concat(order, " "), "4 5 3", "at the same gain, the cheaper one first") lessons[2].learn.cost = 100
  env.seconds = function(id) return id == 3 and 500 or 1 end
  local known = { recipe(4, { 1, 1 }) }
  local learn = P.Learn(known, { lessons[1], lessons[2] }, select(2, P.Plan(known, env, 1000000)), 1000000)
  eq(#learn, 1, "not one that earns less for its time than the plan") eq(learn[1].recipe, 5, "but the quick one")
  local gain = learn[1].gain
  for times, n in pairs({ [9] = 1, [11] = 0 }) do
    lessons[1].learn.cost = gain * times
    eq(#P.Learn(known, { lessons[1] }, select(2, P.Plan(known, env, 1000000)), 1000000), n, "repaid after " .. times .. " plans")
  end
  -- The trip to learn it takes time that the plan would earn with.
  local _, terms = P.Plan(known, env, 1000000)
  local function far(seconds) lessons[1].learn.cost, lessons[1].learn.seconds = 100, seconds return P.Learn(known, { lessons[1] }, terms, 1000000)[1] end
  local near = far(0).worth
  eq(math.abs(near - far(10).worth - 10 * terms.wage) < 0.01, true, "the trip costs time") eq(far(near / terms.wage + 1), nil, "too far to be worth it")
end

-- The same rule for every profile: a recipe counts for what the profile counts, its skill points too.
do
  local prices = { [1] = sale(500), [3] = sale(600), [4] = sale(2000) }
  local env = { recipes = {}, skip = {}, price = function(id) return prices[id] end, vendor = function() end, most = function() return 10 end, errand = function() end, seconds = function() return 10 end,
    have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end }
  local room, known = 1000, { recipe(4, { 1, 1 }) }
  local lesson = recipe(3, { 1, 1 }) lesson.learn = { recipe = 3 }
  local function learn(profile, cost, loss)
    env.profile = setmetatable(profile, { __index = P.BASE }) lesson.learn.cost = cost
    env.skill = { loss = loss or 0, points = function(r) return r.output == 3 and 1 or 0, "X", r.output == 3 and room or 0 end }
    local _, terms = P.Plan(known, env, 1000000)
    return P.Learn(known, { lesson }, terms, 1000000)[1]
  end
  local function level() return { point = 60, skillTime = 0 } end
  eq(learn({}, 1), nil, "earns less for its time than the plan") local l = learn(level(), 1) eq(l ~= nil, true, "but worth it for its skill")
  eq(l.points, 10, "one for each craft") eq(l.worth > l.gain * P.BASE.payback, true, "its points count, apart from its gold")
  -- Points end where the recipe turns grey: ten plans do not each give them again.
  local most = l.worth room = 10 l = learn(level(), 1) eq(l.points, 10, "all of them in one plan") eq(l.worth < most / 2, true, "counted once")
  local once = l.worth + 1 eq(learn(level(), once * 1.01), nil, "never for more than that is worth") eq(learn(level(), once * 0.99) ~= nil, true, "for less it is")
  room = 0 eq(learn(level(), 1), nil, "no points left to gain") room = 1000
  -- The accepted loss counts here as in a plan.
  prices[3] = sale(400) eq(learn(level(), 1), nil, "only at a loss") l = learn(level(), 1, 300) eq(l ~= nil, true, "within what the player accepts") eq(l.gain < 0, true, "the loss is told")
end
