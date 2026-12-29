-- Exercises how skill points affect which products are planned.
local G, P, F = ...
local eq = G.eq
local sale, recipe, plan, find, follow = F.sale, F.recipe, F.plan, F.find, F.follow

-- Item3 is quick and pays well. Item4 is too slow for what it earns.
local function world(points, w)
  w = w or {}
  w.recipes = w.recipes or { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }) }
  w.prices = w.prices or { [1] = sale(500), [3] = sale(2000), [4] = sale(w.price or 1800) }
  w.seconds = w.seconds or function(id) return id == 4 and 60 or 3 end
  w.points = points
  return plan(w)
end
-- each: points of one craft by item. room: what is left to gain, for all. profs: by item.
local function gives(each, room, profs)
  return function(r) return each[P.Product(r)] or 0, profs and profs[P.Product(r)] or "X", room or 1000 end
end

local gold = world()
eq(find(gold, 4), nil, "too slow without points") eq(gold.points, nil, "no points in the other modes")
local p = world(gives({ [4] = 1 }))
eq(find(p, 4) ~= nil, true, "planned for its points") eq(find(p, 3) ~= nil, true, "what pays well stays") eq(p.points.X, find(p, 4).runs, "one for each craft")
eq(p.wage < gold.wage, true, "for less gold per hour") eq(math.abs(p.wage - p.profit / (p.seconds + P.TRIPS)) < 0.001, true, "which is real gold only")
eq(find(world(gives({ [4] = 0.25 })), 4), nil, "a point too rare is not worth the time")

-- where time does not count for skill: never too slow, as long as it loses no gold
local function patient(points, w) w = w or {} w.profile = { point = w.worth or 60, skillTime = 0 } return world(points, w) end
local function ages(id) return id == 4 and 100000 or 3 end
eq(find(world(gives({ [4] = 0.25 }), { seconds = ages }), 4), nil, "too slow") p = patient(gives({ [4] = 0.25 }), { seconds = ages })
eq(find(p, 4) ~= nil, true, "however slow, and however rare the point") eq(p.seconds > 100000, true, "its real time is still told")
eq(find(patient(gives({ [3] = 1 }), { seconds = ages }), 4), nil, "but not without skill")
eq(find(patient(gives({ [4] = 1 }, 10), { seconds = ages }), 4).runs, 10, "nor for more runs than give skill")
eq(find(patient(gives({ [4] = 1 }), { seconds = ages, price = 500, loss = 1000 }), 4), nil, "at a loss, time counts")
local function far(way)
  return { recipes = { recipe(3, { 1, 1 }), recipe(4, { 6, 1 }) }, vendor = { [6] = 500 },
    errand = function(todo, kind, id) if kind == "vendor" and id == 6 then todo.far = way end end }
end
eq(find(world(gives({ [4] = 1 }), far(1e6)), 4), nil, "too far") eq(find(patient(gives({ [4] = 1 }), far(1e6)), 4), nil, "for skill too")
eq(find(patient(gives({ [4] = 1 }), far(40)), 4) ~= nil, true, "a short way is worth its points")
eq(find(patient(gives({ [4] = 1 }, 6), far(1700)), 4), nil, "no long trip for a few points")
local function unsold() return { rate = function() return 1 end, daily = function(id) return id == 4 and 0 or 1000 end } end
eq(find(world(gives({ [4] = 1 }), unsold()), 4), nil, "waits too long for a buyer") eq(find(patient(gives({ [4] = 1 }), unsold()), 4) ~= nil, true, "nor is that wait")

-- never at a loss, whatever a point is worth
eq(find(world(gives({ [4] = 5 }), { price = 500, worth = 1e6 }), 4), nil, "sells for less than it costs")
eq(find(world(gives({ [4] = 5 }), { price = 560, worth = 1e6 }), 4), nil, "nor when it only pays at today's prices")

-- unless the player accepts a loss for each point. It counts at the highest price we pay for materials
local function lossy(loss, each, room, w)
  w = w or {}
  w.recipes, w.prices, w.loss = { recipe(4, { 1, 1 }) }, { [1] = sale(500), [4] = sale(400) }, loss -- brings 380, costs 550 at most
  p = follow(w, world(gives({ [4] = each or 1 }, room), w), "loss of " .. loss) return find(p, 4)
end
eq(lossy(0), nil, "none accepted") eq(lossy(169), nil, "too little") eq(lossy(171) ~= nil, true, "enough, even when nothing else pays")
eq(p.points.X, p.lines[1].runs, "for its points") eq(p.profit < 0, true, "the loss is told") eq(p.wage, 0, "time is not worth less than nothing")
eq(lossy(171).loss, 171, "what one may lose") eq(P.Floor(lossy(171)), math.ceil((500 - 171) / 0.95), "it may be posted for that much less")
eq(lossy(300, 0.5), nil, "half a point, half the loss") eq(lossy(400, 0.5) ~= nil, true, "or twice as much for a point")
local cheap = { recipes = { recipe(4, { 1, 1 }) }, prices = { [1] = sale(500, nil, 900), [4] = sale(400) }, loss = 171 }
eq(find(world(gives({ [4] = 1 }), cheap), 4) ~= nil, true, "a loss is what we pay today, also when that is less than usual")
eq(lossy(1000, 1, 10).runs, 10, "no loss without a point") eq(lossy(1000, 0), nil, "nor for a grey recipe") eq(lossy(1000, 1, 0), nil, "nor at the cap")

-- nothing gives points: the plan of the other modes
for what, points in pairs({ grey = gives({}), ["at the cap"] = gives({ [3] = 1, [4] = 1 }, 0), ["past grey"] = gives({ [3] = 1, [4] = 1 }, -5) }) do
  p = world(points) eq(p.points, nil, what) eq(#p.lines, #gold.lines, what) eq(p.profit, gold.profit, what) eq(p.wage, gold.wage, what)
end

-- no more than can be gained
p = world(gives({ [4] = 1 }, 10)) eq(p.points.X, 10, "up to the cap") eq(find(p, 4).runs, 10, "and no slow craft after it")
p = world(gives({ [4] = 1 }, 10), { worth = 600 }) eq(find(p, 4).runs, 10, "nor when points are worth so much that they would pay for more")
local both = { recipes = { recipe(4, { 1, 1 }), recipe(5, { 1, 1 }), recipe(3, { 1, 1 }) }, prices = { [1] = sale(500), [3] = sale(2000), [4] = sale(1800), [5] = sale(1800) },
  seconds = function(id) return id == 3 and 3 or 60 end }
p = world(gives({ [4] = 1, [5] = 1 }, 10), both) eq(p.points.X, 10, "shared by two products")
p = world(gives({ [4] = 1, [5] = 1 }, 10, { [5] = "Y" }), both) eq(p.points.X, 10, "one profession") eq(p.points.Y, 10, "and the other")

do -- a profile that only wants skill
  local function only(points, w) w = w or {} w.profile = { point = 60, skillTime = 0, plain = 0 } return follow(w, world(points, w), "skill only") end
  p = only(gives({ [4] = 1 })) eq(find(p, 4) ~= nil, true, "what gives skill") eq(find(p, 3), nil, "nothing just for gold")
  for what, points in pairs({ grey = gives({}), ["at the cap"] = gives({ [3] = 1, [4] = 1 }, 0) }) do
    p = only(points) eq(#p.lines, 0, what .. ": no plan for gold instead") eq(p.points, nil, what)
  end
  p = only(gives({ [3] = 1 }, 10)) eq(find(p, 3).runs, 10, "no more than give skill, even when more would pay")
  p = only(gives({ [3] = 0.75 }, 10)) eq(find(p, 3).runs, 14, "the last run may give part of a point")
  p = only(gives({ [3] = 1 }, 10), { free = { [1] = 50 } }) eq(find(p, 3).runs, 10, "nor of materials we own")
  eq(#only(gives({}), { free = { [1] = 50 } }).lines, 0, "which are no reason either")
  local function resell() return { recipes = { { key = "v5", takes = { { { key = "i" .. 5, qty = 1 } } }, gives = { { key = "i" .. 5, qty = 1 } } } }, prices = { [5] = sale(2000) }, vendor = { [5] = 500 } } end
  eq(find(world(gives({}), resell()), 5) ~= nil, true, "resold in the other modes") local w = resell() w.profile = { point = 60, plain = 0 }
  eq(find(world(gives({}), w), 5), nil, "but not here")
  local chain = { recipes = { recipe(3, { 1, 1 }), recipe(1, { 6, 1 }) }, prices = { [1] = sale(500), [3] = sale(2000), [6] = sale(50) } }
  p = only(gives({ [1] = 1 }, 10), chain) eq(find(p, 3).runs, 10, "a product may sell the parts that give skill") eq(find(p, 1, true).runs, 10, "those")
end

do -- the hardest recipe comes first where only skill counts, even when an easier one earns much more
  local function hard(each, room, change)
    local w = { recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }), recipe(5, { 1, 1 }) }, prices = { [1] = sale(500), [3] = sale(9000), [4] = sale(700), [5] = sale(3000) },
      profile = { point = 60, skillTime = 0, plain = 0 } }
    for k, v in pairs(change or {}) do w[k] = v end
    return follow(w, world(gives(each, room), w), "hard first")
  end
  local tiers = { [3] = 0.25, [4] = 1, [5] = 0.75 }
  p = hard(tiers, 10) eq(find(p, 4).runs, 10, "all points from the orange one") eq(#p.lines, 1, "none left for the others")
  p = hard(tiers) eq(p.lines[1].output, 4, "orange") eq(p.lines[2].output, 5, "then yellow") eq(p.lines[3].output, 3, "then green, crafted in that order")
  p = hard(tiers, 10, { profile = { point = 60, skillTime = 0 } }) eq(p.lines[1].output, 3, "where gold counts too, the value decides")
  p = hard({ [3] = 1, [4] = 1 }, 10) eq(p.lines[1].output, 3, "equally hard: the one that brings more")
  p = hard({ [6] = 1, [5] = 0.75 }, 10, { recipes = { recipe(4, { 6, 1 }), recipe(6, { 1, 1 }), recipe(5, { 1, 1 }) }, prices = { [1] = sale(500), [4] = sale(900), [5] = sale(9000) } })
  eq(find(p, 4) ~= nil, true, "a hard part counts as much") eq(find(p, 5), nil, "it leaves no points for the easier one")
  p = hard(tiers, 10, { prices = { [1] = sale(500), [3] = sale(9000), [4] = sale(400), [5] = sale(3000) } }) eq(find(p, 4), nil, "never beyond the loss that is accepted")
end

do -- easy crafts do not count while a harder recipe of the profession can be made, also when that needs a higher loss
  local function level(each, loss, profs, price)
    local w = { recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }) }, prices = { [1] = sale(500), [3] = sale(9000), [4] = price or sale(400) },
      profile = { point = 60, skillTime = 0, plain = 0, least = 0.5 }, loss = loss }
    return follow(w, world(gives(each, 10, profs), w), "easy left out")
  end
  local each = { [3] = 0.25, [4] = 1 }
  p = level(each) eq(#p.lines, 0, "no green craft instead of the orange one") eq(p.needs.X, 200, "tells the loss it needs")
  p = level(each, p.needs.X) eq(find(p, 4).runs, 10, "which is enough") eq(find(p, 3), nil, "still no green one") eq(p.needs, nil, "nothing more to accept")
  p = level({ [3] = 0.25 }) eq(find(p, 3) ~= nil, true, "green when nothing harder is known") eq(p.needs, nil, "no loss would help")
  p = level(each, 0, { [4] = "Y" }) eq(find(p, 3) ~= nil, true, "a harder one of another profession changes nothing") eq(p.needs.Y, 200, "each has its own") eq(p.needs.X, nil, "only that one")
  local young = sale(400) young.days = 1
  p = level(each, 0, nil, young) eq(find(p, 3) ~= nil, true, "nor one that cannot be planned at any loss")
  p = level({ [3] = 0.75, [4] = 1 }) eq(find(p, 3) ~= nil, true, "yellow is hard enough") eq(p.needs, nil, "the profession levels")
end

-- parts give points too
p = F.plan({ recipes = { recipe(3, { 1, 2 }), recipe(1, { 6, 1 }) }, prices = { [1] = sale(100), [3] = sale(1000), [6] = sale(50) }, points = gives({ [1] = 1 }, 25) })
eq(find(p, 1, true) ~= nil, true, "made") eq(p.points.X, 25, "the points of a part")
local function viaPart(each, slow, part) -- Item4 is made from Item1, which we make too
  return find(world(gives(each), { recipes = { recipe(3, { 7, 1 }), recipe(4, { 1, 1 }), recipe(1, { 6, 1 }) },
    prices = { [7] = sale(500), [3] = sale(2000), [4] = sale(1800), [6] = sale(500) }, seconds = function(id) return id == 4 and slow or id == 1 and part or 3 end }), 4)
end
eq(viaPart({ [1] = 1 }, 40, 3) ~= nil, true, "a slow product is worth it for the points of its part") eq(viaPart({}, 40, 3), nil, "not without them")
eq(viaPart({}, 1, 1) ~= nil, true, "a quick product with a quick part") eq(viaPart({}, 1, 5), nil, "the time of a part counts")

-- Random worlds: every plan can be followed within its limits, and each product pays without its points.
local random = G.random(11)
local leveled = 0
for k = 1, 2000 do
  local each, time, room = {}, {}, random(80)
  local w = { recipes = {}, prices = {}, budget = 1000 * 10 ^ random(3), worth = random(600), seconds = function(id) return time[id] end }
  for id = 1, 8 do
    if random(4) > 1 then w.prices[id] = sale(random(200) * (id <= 4 and 8 or 1), random(2000)) end
    each[id], time[id] = ({ 0, 0.25, 0.75, 1 })[random(4)], random(60)
    if id < 8 and random(4) > 1 then w.recipes[#w.recipes + 1] = recipe(id, { id + random(8 - id), random(3) }, random(3)) end
  end
  w.points, w.loss = gives(each, room), k % 2 == 0 and random(200) or 0
  w.profile = { point = w.worth, skillTime = k % 3 == 0 and 0 or 1 }
  p = follow(w, plan(w), "skill world " .. k)
  for _, l in ipairs(p.lines) do assert(l.part or l.profit + (l.loss or 0) * l.runs * l.yield > 0, "a product loses too much in skill world " .. k) end
  local most = 0 for _, l in ipairs(p.lines) do most = most + (l.loss or 0) * l.runs * l.yield end
  assert(most <= (p.points and p.points.X or 0) * w.loss + 0.001, "more accepted than its points allow in skill world " .. k)
  if p.points then leveled = leveled + 1 assert(p.points.X > 0 and p.points.X <= room, "more points than there are in skill world " .. k) end
end
assert(leveled > 100, "too few plans with points: " .. leveled)
