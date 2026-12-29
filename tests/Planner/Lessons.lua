-- Exercises the value of learning recipes.
local G, P, F = ...
local eq = G.eq
local recipe = F.recipe
local function sale(now) return F.sale(now, 500) end -- ten sell

-- recipes worth learning: the most gain after their cost first, then by recipe
do
  local prices = { [1] = sale(100), [3] = sale(1000), [4] = sale(2000), [5] = sale(1000) }
  local env = G.env({ prices = prices })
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
  -- Several ways to one recipe: the one that takes the least, gold and time together, whatever their order.
  local function way(cost, seconds, more)
    local o = setmetatable({ learn = { recipe = 5, cost = cost, seconds = seconds } }, { __index = lessons[1] })
    for k, v in pairs(more or {}) do o.learn[k] = v end
    return o
  end
  local function chosen(...) local found = P.Learn(known, { ... }, terms, 1000000) eq(#found <= 1, true, "one way for a recipe") return found[1] end
  local slow = 200 / terms.wage -- seconds worth 200c
  eq(chosen(way(100, slow), way(150, 0)).cost, 150, "dearer, but quicker by more than that") eq(chosen(way(150, 0), way(100, slow)).cost, 150, "in any order")
  eq(chosen(way(100, 0), way(150, 0)).cost, 100, "the cheaper of two that take as long")
  eq(chosen(way(1, 0, { skill = 999 }), way(150, 0)).cost, 150, "what we have the skill for comes first")
  eq(chosen(way(0, 0, { ask = true }), way(150, 0)).cost, 150, "then a price we know")
  eq(chosen(way(1e9, 0), way(2e9, 0)), nil, "none when the least costly does not repay")
  local vendor = way(1500, 0, { from = "vendor" })
  local drop = way(0, 1600 / terms.wage, { from = "drop" })
  local function affordable(budget) return P.Learn(known, { vendor, drop }, terms, budget)[1] end
  eq(affordable(2000).from, "vendor", "keep a worthwhile vendor trip when the price can be paid")
  eq(affordable(1000).from, "drop", "use the affordable worthwhile route instead of hiding it behind a vendor we cannot pay")
  eq((P.Learn(known, { vendor }, terms, 1000)[1] or {}).from, "vendor", "without another way it stays on the list, to save up for")
  local chain = way(100, 0, { from = "vendor", chain = { peak = 1500 } })
  eq((P.Learn(known, { chain, drop }, terms, 1000)[1] or {}).from, "drop", "an affordable route beats a chain needing more cash")
  eq((P.Learn(known, { chain }, terms, 1000)[1] or {}).from, "vendor", "a worthwhile chain stays listed to save up for")
end

-- The same rule for every profile: a recipe counts for what the profile counts, its skill points too.
do
  local prices = { [1] = sale(500), [3] = sale(600), [4] = sale(2000) }
  local env = G.env({ prices = prices, seconds = function() return 10 end })
  local room, known = 1000, { recipe(4, { 1, 1 }) }
  local lesson = recipe(3, { 1, 1 }) lesson.learn = { recipe = 3 }
  local function learn(profile, cost, loss)
    env.profile = setmetatable(profile, { __index = P.BASE }) lesson.learn.cost = cost
    env.skill = { loss = loss or 0, points = function(r) return P.Product(r) == 3 and 1 or 0, "X", P.Product(r) == 3 and room or 0 end }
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

-- A rank is worth the best recipe that gives points above its cap, less what learning that one costs.
do
  local prices = { [1] = sale(500), [3] = sale(400) }
  local env = { recipes = {}, skip = {}, price = function(id) return prices[id] end, vendor = function() end, errand = function() end, seconds = function() return 10 end,
    have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end,
    profile = setmetatable({ point = 60, skillTime = 0, plain = 0, least = 0.5 }, { __index = P.BASE }) }
  local rank = { learn = { recipe = 99, prof = "X", cap = 75, room = 75, cost = 100 }, after = function() return 1, "X", 75 end }
  local made = recipe(3, { 1, 1 }) made.prof = "X"
  local function ranks(opps, loss, ...)
    env.skill = { loss = loss, points = function() return 0, "X", 0 end } -- at the cap
    local learn, needs = P.Learn(opps, { rank, ... }, select(2, P.Plan(opps, env, 1000000)), 1000000)
    for _, l in ipairs(learn) do if l == rank.learn then return l, needs.X end end
    return nil, needs.X
  end
  local l, need = ranks({ made }, 0) eq(l, nil, "nothing it opens is worth its loss") eq(need, 200, "tells the loss it needs")
  l, need = ranks({ made }, 200) eq(l ~= nil, true, "which is enough") eq(need, nil, "nothing more to accept")
  l, need = ranks({}, 200) eq(l, nil, "opens nothing") eq(need, nil, "no loss would help")
  local lesson = recipe(3, { 1, 1 }) lesson.prof, lesson.learn = "X", { recipe = 3, cost = 100, seconds = 5 }
  eq(ranks({}, 200, lesson) ~= nil, true, "a recipe still to learn counts") lesson.learn.cost = 1e9
  eq(ranks({}, 200, lesson), nil, "not at any price") lesson.learn.cost, lesson.learn.farm = 0, true
  eq(ranks({}, 200, lesson), nil, "nor one to farm, as nobody knows what that takes")
end

-- A bag is worth what the same plan earns with more slots. It competes with recipes, and only the best one counts.
do
  local w = { sale = sale(1000), cost = sale(100) }
  local env = G.env({ price = function(id) return id == 3 and w.sale or w.cost end, errand = function(todo) todo.far = 600 end,
    fills = function(_, n, more) return n / (w.free + (more or 0)) end })
  local opps = { recipe(3, { 1, 1 }) }
  local function bag(slots, cost) return { learn = { slots = slots, item = slots, cost = cost } } end
  local function best(free, ...)
    w.free = free
    local _, terms = P.Plan(opps, env, 1000000)
    return P.Learn(opps, { ... }, terms, 1000000)
  end
  local l = best(2, bag(4, 100)) eq(#l, 1, "fewer trips") eq(l[1].gain > 0, true, "add to each plan") eq(math.abs(l[1].worth - l[1].gain * P.BASE.payback + 100) < 0.01, true, "less its cost")
  eq(#best(2, bag(4, l[1].worth + 101)), 0, "not for more than it brings") eq(#best(100, bag(4, 1)), 0, "nor when all fits already")
  l = best(2, bag(4, 100), bag(8, 100), bag(6, 100)) eq(#l, 1, "one at a time") eq(l[1].slots, 8, "the best")
  eq(best(2, bag(4, 100), bag(8, 1e6))[1].slots, 4, "for its price")
  local function several(free, copies, cost, ask) return best(free, { learn = { slots = 6, item = 9, cost = cost or 100, total = 20 }, worn = { 4, 6, 10 }, copies = copies, ask = copies and ask }) end
  l = several(2) eq(#l, 2, "one more for each bag that is smaller, while it repays")
  eq(l[1].slots, 6, "in place of the smallest") eq(l[1].total, 20, "worn first") eq(l[2].slots, 4, "then of the next") eq(l[2].total, 26, "after the first")
  eq(l[2].gain < l[1].gain, true, "each adds less than the one before")
  eq(#several(2, 1), 1, "no more than we have")
  l = several(2, 1, 100, 150) eq(#l, 2, "or buy the next one") eq(l[2].from .. l[2].cost, "ah150", "at its price")
  l = several(2) eq(#several(2, nil, l[2].worth + 101), 1, "not for more than it brings") eq(#several(100), 0, "none when all fits")
  l = best(7, { learn = { slots = 2, item = 9, cost = 100, total = 32, seconds = 880, from = "vendor" }, worn = { 8, 8, 8, 8 } })
  eq(l[1].total, 32, "skipping the trip must skip all bags that depend on it")
  eq(l[2].total, 34, "the second counts on the first") eq(l[2].worth > l[1].worth, true, "the second no longer pays for the trip")
end
