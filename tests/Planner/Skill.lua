-- Exercises how skill points affect which products are planned.
local G, P, F = ...
local eq = G.eq
local sale, recipe, plan, find, follow = F.sale, F.recipe, F.plan, F.find, F.follow

-- Item3 is quick and pays well. Item4 is too slow for what it earns: only points bring it in.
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
eq(p.wage < gold.wage, true, "for less gold per hour") eq(math.abs(p.wage - p.profit / (p.seconds + P.TRIPS)) < 0.001, true, "what a second earns is real gold only")

-- where a point is worth something: never too slow or too far
local function patient(points, w) w = w or {} w.profile = { point = w.worth or 60, skillTime = 0 } return world(points, w) end
local function ages(id) return id == 4 and 100000 or 3 end
p = patient(gives({ [4] = 0.25 }), { seconds = ages })
eq(find(p, 4) ~= nil, true, "however slow, and however rare the point") eq(p.seconds > 100000, true, "its real time is still told")
eq(find(patient(gives({ [4] = 1 }), { seconds = ages, price = 500, loss = 1000 }), 4) ~= nil, true, "also within the loss we accept")
local function far(way)
  return { recipes = { recipe(3, { 1, 1 }), recipe(4, { 6, 1 }) }, vendor = { [6] = 500 },
    errand = function(todo, kind, id) if kind == "vendor" and id == 6 then todo.far = way end end }
end
eq(find(world(gives({ [4] = 1 }), far(1e6)), 4) ~= nil, true, "a far vendor") eq(find(patient(gives({ [4] = 1 }), far(1e6)), 4) ~= nil, true, "for skill too")
local function unsold() return { rate = function() return 1 end, daily = function(id) return id == 4 and 0.002 or 1000 end } end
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

do -- What gives skill is planned at its usual price where the profile says so, never above today's, and never for gold alone.
  local function usual(typical, each, now, median)
    return world(gives({ [4] = each }), { recipes = { recipe(4, { 1, 1 }) }, profile = { point = 60, typical = typical },
      prices = { [1] = sale(500), [4] = { now = now or 900, low = 400, median = median or 800, days = 10, listed = 1000 } } })
  end
  eq(find(usual(0, 1), 4), nil, "the low end does not pay") local l = find(usual(1, 1), 4) eq(l and l.price, 800, "the usual price does")
  eq(find(usual(1, 0), 4), nil, "not without skill") eq(find(usual(1, 1, 450), 4), nil, "nor when it is cheap today") eq(find(usual(1, 1, 5000, 500), 4), nil, "nor when only today's price pays")
end

-- nothing gives points: the plan of the other modes
for what, points in pairs({ grey = gives({}), ["at the cap"] = gives({ [3] = 1, [4] = 1 }, 0), ["past grey"] = gives({ [3] = 1, [4] = 1 }, -5) }) do
  p = world(points) eq(p.points, nil, what) eq(#p.lines, #gold.lines, what) eq(p.profit, gold.profit, what) eq(p.wage, gold.wage, what)
end

-- no more than can be gained
p = world(gives({ [4] = 1 }, 10)) eq(p.points.X, 10, "up to the cap") eq(find(p, 4).runs, 200, "more of them for their gold")
p = world(gives({ [4] = 1 }, 10), { worth = 600 }) eq(find(p, 4).runs, 200, "also when points are worth much")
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
  local function resell() return { recipes = { F.resale(5) }, prices = { [5] = sale(2000) }, vendor = { [5] = 500 } } end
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

do -- the loss a harder recipe needs is looked for within the profile's own part of what is listed
  local function needs(listed)
    return world(gives({ [4] = 1 }, 10), { recipes = { recipe(4, { 1, 1 }) }, prices = { [1] = sale(500), [4] = sale(400, 1000) }, have = { [4] = 30 },
      profile = { point = 60, skillTime = 0, plain = 0, least = 0.5, listed = listed } }).needs
  end
  eq(needs(0.02), nil, "20 of 1000, and we have 30") eq((needs(0.05) or {}).X ~= nil, true, "50 of 1000: room for more")
end

do -- a craft counts for the skill of a part, however deep, and a loop of recipes ends
  local parts = { a = { "b" }, b = { "c" }, c = { "a" } }
  local function makers(craft) return parts[craft] end
  eq(P.InChain("a", function(craft) return craft == "c" end, makers), true, "through a part") eq(P.InChain("a", function() return false end, makers), false, "none")
end

do -- easy crafts do not count while a harder recipe of the profession is planned. Where none fits, they do
  local function level(each, loss, profs, price)
    local w = { recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }) }, prices = { [1] = sale(500), [3] = sale(9000), [4] = price or sale(400) },
      profile = { point = 60, skillTime = 0, plain = 0, least = 0.5 }, loss = loss }
    return follow(w, world(gives(each, 10, profs), w), "easy left out")
  end
  local each = { [3] = 0.25, [4] = 1 }
  local points = P.CountedPoints(gives(each, 10), { least = 0.5 }, { X = true })
  eq(P.GivesSkill(recipe(3, {}), points), false, "the easy one gives none that count") eq(P.GivesSkill(recipe(4, {}), points), true, "the hard one does")
  eq(P.GivesSkill(recipe(3, {}), P.CountedPoints(gives(each, 10), { least = 0.5 })), true, "nothing harder: it counts")
  p = level(each) eq(find(p, 4), nil, "the orange one loses too much") eq(find(p, 3) ~= nil, true, "so the green one levels") eq(p.needs.X, 200, "and the plan still tells the loss a harder one needs")
  p = level(each, p.needs.X) eq(find(p, 4).runs, 10, "which is enough") eq(find(p, 3), nil, "still no green one") eq(p.needs, nil, "nothing more to accept")
  p = level({ [3] = 0.25 }) eq(find(p, 3) ~= nil, true, "green when nothing harder is known") eq(p.needs, nil, "no loss would help")
  p = level(each, 0, { [4] = "Y" }) eq(find(p, 3) ~= nil, true, "a harder one of another profession changes nothing") eq(p.needs.Y, 200, "each has its own") eq(p.needs.X, nil, "only that one")
  local young = sale(400) young.days = 1
  p = level(each, 0, nil, young) eq(find(p, 3) ~= nil, true, "nor one that cannot be planned at any loss")
  local function selling(n) -- one product may use 1020 of this budget, and each Item4 costs 500
    return world(gives(each, 10), { recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }) }, prices = { [1] = sale(500), [3] = sale(9000), [4] = sale(400) },
      profile = { point = 60, skillTime = 0, plain = 0, least = 0.5 }, have = { [4] = n }, budget = 3000 })
  end
  p = selling(1) eq(find(p, 3) ~= nil, true, "the easy one meanwhile") eq(p.needs.X, 200, "room for one more of the hard one, at this loss")
  p = selling(2) eq(find(p, 3) ~= nil, true, "nor one whose goods on sale use up its share of the gold") eq(p.needs, nil, "no loss would help")
  local function beside(budget) -- each Item4 costs 500 and each Item3 100
    return world(gives(each, 10), { recipes = { recipe(3, { 2, 1 }), recipe(4, { 1, 1 }) }, prices = { [1] = sale(500), [2] = sale(100), [3] = sale(300), [4] = sale(700) },
      profile = { point = 60, skillTime = 0, plain = 0, least = 0.5 }, budget = budget })
  end
  p = beside(3000) eq(find(p, 4) ~= nil, true, "the hard one") eq(find(p, 3) ~= nil, true, "and the easy one with the gold it leaves")
  eq(p.points.X > find(p, 4).runs, true, "for more points") eq(p.needs, nil, "no loss to accept")
  p = beside(100000) eq(find(p, 4).runs, 10, "all points from the hard one") eq(find(p, 3), nil, "none left for the easy one")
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

do -- an enchant makes no goods: a craft that brings nothing but skill, chosen by the same rule as the others
  local function enchant(material, n) local r = recipe(9, { material, n }) r.key, r.recipe, r.gives = "r90", 90, nil return r end
  local function line(p) for _, l in ipairs(p.lines) do if l.key == "r90" then return l end end end
  local function each(r) return 1, "X", r.recipe == 90 and 20 or 30 end
  local function enchants(loss, w, points)
    w = w or {}
    w.recipes, w.loss = w.recipes or { enchant(1, 1) }, loss
    w.prices, w.points = w.prices or { [1] = sale(100), [4] = sale(400), [6] = sale(500) }, points or each
    w.profile = w.profile or { point = 60, skillTime = 0, plain = 0, least = 0.5 }
    p = plan(w) return line(p), p
  end
  eq(enchants(0), nil, "none without a loss") eq(enchants(109), nil, "nor above it") eq(p.needs.X, 200, "the plan tells which loss allows one")
  local l = enchants(111) eq(l.runs, 20, "as many as give skill") eq(p.points.X, 20, "for their points") eq(p.profit, -2000, "the cost is told")
  eq(l.output, nil, "no goods") eq(l.part, nil, "nor a part") eq(P.Shortages(p.lines, function() return 0 end)[1].limit, 100 * P.SLIPPAGE, "the usual limit for its materials")
  P.Made(l, 100) eq(l.left, 19, "counted") eq(l.toPost, 0, "nothing to post")
  eq(enchants(111, { budget = 500 }).runs, 1, "within its share of the gold")
  eq(enchants(1000, { profile = { point = 0 } }), nil, "never where a point is worth nothing") eq(enchants(1000, nil, gives({})), nil, "nor when it gives none")
  eq(enchants(0, { free = { [1] = 50 } }), nil, "nor of materials we own, without a loss")
  -- Item4 sells for less than it costs: 380 after the cut. The cheaper point wins the room of the profession.
  local function room(r) return 1, "X", 5 end
  l = enchants(1000, { recipes = { enchant(1, 1), recipe(4, { 6, 1 }) } }, room) eq(l and l.runs, 5, "100 a point beats 120") eq(find(p, 4), nil, "alone")
  l = enchants(1000, { recipes = { enchant(1, 2), recipe(4, { 6, 1 }) } }, room) eq(l, nil, "200 a point does not") eq(find(p, 4).runs, 5, "the item does")
end
