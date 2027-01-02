-- Exercises the route to recipes, on a line: a place is a number, and a yard takes a second.
local G, P = ...
local eq = G.eq

local function env(change)
  local e = { wage = 1, start = 0, far = function(a, b) return math.abs((a or 0) - (b or 0)) end, have = function() return 0 end, pause = function() end }
  for k, v in pairs(change or {}) do e[k] = v end
  return e
end
-- A way: where, its gold, its seconds of work, and what else differs.
local function way(at, cost, seconds, more)
  local w = { stop = "at " .. at, place = at, cost = cost, seconds = seconds }
  for k, v in pairs(more or {}) do w[k] = v end
  return w
end
local function hunt(at, chance) return way(at, 0, 30 / chance, { chance = chance }) end
local function recipes(...)
  local out = {}
  for i, ways in ipairs({ ... }) do out[i] = { id = i, ways = ways } end
  return out
end
-- The stops in order, each with its recipes: "10:1,2 30:3".
local function told(route)
  local out = {}
  for i, s in ipairs(route.stops) do
    local ids = {}
    for n, item in ipairs(s.items) do ids[n] = item.recipe.id end
    out[i] = s.place .. ":" .. table.concat(ids, ",")
  end
  return table.concat(out, " ")
end
local function go(list, change) return P.Route(list, env(change)) end

-- stops
eq(told(go({})), "", "nothing to learn")
eq(told(go(recipes({ way(10, 5, 1) }))), "10:1", "one recipe")
eq(told(go(recipes({ way(10, 5, 1) }, { way(10, 5, 1) }))), "10:1,2", "two at one stop")
eq(told(go(recipes({ way(50, 5, 1) }, { way(10, 5, 1), way(50, 5, 1) }))), "50:1,2", "where we go anyway")
eq(told(go(recipes({ way(30, 0, 1) }, { way(10, 0, 1) }, { way(20, 0, 1) }))), "10:2 20:3 30:1", "the nearest next")

-- the order also counts the way from the last stop to where the round ends
local function first(finish) return P.Order({ { place = -5 }, { place = 6 } }, 0, env(), finish)[1].place end
eq(first(), -5, "the nearest first") eq(first(-30), 6, "the far one first, when the round ends behind the near one")

-- gold against time
local dear = recipes({ way(5, 1000, 1), way(500, 10, 1) })
eq(told(go(dear, { wage = 100 })), "5:1", "time is worth more than the gold")
eq(told(go(dear, { wage = 0.1 })), "500:1", "gold is worth more than the time")
eq(told(go(dear, { wage = 0 })), "500:1", "unknown: the cheapest in gold")
eq(told(go(recipes({ way(50, 10, 1), way(5, 10, 1) }), { wage = 0 })), "5:1", "then the shortest")
local item = go(dear, { wage = 100 }).stops[1].items[1]
eq(item.other, dear[1].ways[2], "tells the next best way") eq(item.gap > 0, true, "and what it takes more")

do -- in the game any way takes at least one trip, also to where we stand: only a stop we go to anyway costs none
  local function trip(a, b) return math.max(10, math.abs((a or 0) - (b or 0))) end
  eq(told(go(recipes({ way(50, 0, 1) }, { way(50, 5, 1), way(45, 0, 1) }), { far = trip })), "50:1,2", "a little gold saves a stop")
end

-- hunts: 2% is 50 kills of 30 seconds
eq(told(go(recipes({ hunt(5, 0.02), way(9, 1000, 1) }))), "9:1", "a listing for less than the time of the hunt")
eq(told(go(recipes({ hunt(5, 0.02), way(9, 2000, 1) }))), "5:1", "a listing for more")
local r = go(recipes({ hunt(1, 0.5) }, { way(90, 0, 1) }))
eq(told(r), "1:1 90:2", "a hunt on the way comes before a sure stop that is far") eq(r.seconds, 90 + 60 + 1, "and the time is that of this order")
eq(told(go(recipes({ hunt(-10, 0.5) }, { way(10, 0, 1) }))), "10:2 -10:1", "equally near, what is sure comes first")
eq(told(go(recipes({ hunt(10, 0.5) }, { way(10, 0, 1) }))), "10:2 10:1", "also at one place")
eq(told(go(recipes({ way(1, 0, nil) }, { hunt(50, 0.5) }, { way(90, 0, 1) }))), "50:2 90:3 1:1", "without an estimate comes last")
eq(told(go(recipes({ way(1, 0, nil), hunt(50, 0.02) }))), "50:1", "and never counts as no time at all")

-- needs
r = go(recipes({ way(5, 0, 1, { needs = { "level 60" } }), way(9, 0, 1, { needs = { "a", "b" } }) }, {}, { way(5, 0, 1, { needs = { "x" } }), way(70, 0, 1) }))
eq(told(r), "70:3", "only what is open") eq(#r.locked, 1, "the first is locked")
eq(r.locked[1].way.needs[1], "level 60", "by the way that needs least") eq(r.unknown[1].recipe.id, 2, "no known source")

-- what is locked: the closest to open first
r = go(recipes({ way(5, 0, 1, { needs = { "a", "b" } }) }, { way(5, 0, 1, { needs = { "x 300", skill = 300 } }) }, { way(5, 0, 1, { needs = { "x 90", skill = 90 } }) }))
eq(r.locked[1].recipe.id .. r.locked[2].recipe.id .. r.locked[3].recipe.id, "321", "the least skill, then the most needs")

-- a currency for two of three
local function token(at, qty) return way(at, 0, 1, { costs = { { key = "c1", qty = qty } } }) end
local function purse(n) return { have = function(key) return key == "c1" and n or 0 end } end
r = go(recipes({ token(5, 9) }, { token(5, 3) }, { token(5, 4) }), purse(10))
eq(told(r), "5:2,3", "as many as possible") eq(r.locked[1].recipe.id, 1, "the dearest waits") eq(r.locked[1].short, true, "for its currency") eq(#r.costs, 1, "one currency") eq(r.costs[1].qty, 7, "all that the route takes of it")
eq(told(go(recipes({ token(5, 9), way(50, 0, 1) }), purse(3))), "50:1", "else the next way")
eq(told(go(recipes({ way(5, 0, 1, { costs = { { key = "c1", qty = 1 }, { key = "i2", qty = 1 } } }) }), purse(5))), "", "all that it costs")

local function earning(targets)
  if targets[1].key == "c1" and targets[1].qty == 2 then return { gold = 30, seconds = 12 } end
  return nil, "Reward amount unknown"
end
local change = purse(3) change.earn = earning
r = go(recipes({ token(5, 5) }), change)
eq(told(r), "5:1", "earn the two points we lack")
eq(r.gold, 30, "the chain adds its gold") eq(r.seconds, 18, "the chain adds its time")
r = go(recipes({ token(5, 6) }), change)
eq(r.locked[1].short, "Reward amount unknown", "says why the way cannot open")
local standing = { standing = { 7, 100 }, "Needs standing" }
change = { have = function() return 80 end, earn = function(targets)
  if targets[1].key == "f7" and targets[1].qty == 20 then return { gold = 40, seconds = 9 } end
end }
r = go(recipes({ way(5, 10, 1, { needs = standing }) }), change)
eq(told(r), "5:1", "earn only the standing needed for the gate")
eq(r.gold, 50, "standing adds to the price") eq(r.seconds, 15, "standing takes time")
eq(#r.costs, 0, "standing is not spent")
r = go(recipes({ way(5, 10, 1, { needs = standing }) }), { have = function() return 100 end })
eq(told(r), "5:1", "already satisfied standing does not lock the way")
change.budget = 49
r = go(recipes({ way(5, 10, 1, { needs = standing }) }), change)
eq(#r.stops, 0, "the priced standing way must fit the budget")
r = go(recipes({ token(5, 5) }, { token(6, 5), way(6, 10, 1) }), {
  wage = 0, have = function() return 5 end, earn = function() return { gold = 100, seconds = 1 } end,
})
eq(r.gold, 10, "a dearer shared quote gives way to the cheaper alternative")
local function wants(id, qty, benefit) return { id = id, way = token(5, qty), benefit = benefit } end
local served
P.ShareBalances({ wants(1, 3, 9), wants(2, 4, 20) }, purse(4), function(c) served = served or c.id end)
eq(served, 2, "five per point wins over three per point")

-- totals
r = go(recipes({ way(10, 5, 2) }, { way(30, 7, 3) }, { way(40, 0, nil) }, { way(30, 0, 1, { ask = true }) }))
eq(r.seconds, 30 + 6, "the way and the work, without the trip nobody can estimate") eq(r.gold, 12, "gold") eq(r.guesses, 1, "one without an estimate") eq(r.asks, 1, "one price only a trainer tells")

-- Random worlds: each recipe is in one place, the same facts give the same route, and no exchange makes the stops with an estimate
-- shorter, or those without one after them.
local function guess(stop) return not stop.items[1].way.seconds end
math.randomseed(7)
for world = 1, 150 do
  local list = {}
  for i = 1, math.random(0, 25) do
    local ways = {}
    for n = 1, math.random(0, 3) do
      local at, kind = math.random(1, 60), math.random(5)
      ways[n] = kind == 1 and hunt(at, math.random(1, 50) / 100) or kind == 2 and way(at, 0, nil) or kind == 3 and token(at, math.random(1, 5))
        or way(at, math.random(0, 500), 5, kind == 4 and { needs = { "x" } } or nil)
    end
    list[i] = { id = i, ways = ways }
  end
  local change = purse(12) change.wage = math.random(0, 3)
  local route, seen, n, spent = go(list, change), {}, 0, 0
  local function once(id) eq(seen[id], nil, "world " .. world .. ": listed twice") seen[id], n = true, n + 1 end
  for _, s in ipairs(route.stops) do
    for _, i in ipairs(s.items) do once(i.recipe.id) eq(i.way.needs, nil, "open") spent = spent + (i.way.costs and i.way.costs[1].qty or 0) end
  end
  for _, i in ipairs(route.locked) do once(i.recipe.id) end
  for _, x in ipairs(route.unknown) do once(x.recipe.id) end
  eq(n, #list, "world " .. world .. ": all of them") eq(spent <= 12, true, "within the currency")
  eq(told(go(list, change)), told(route), "world " .. world .. ": the same again")
  local first = 1
  while route.stops[first] do
    local last, from = first, first > 1 and route.stops[first - 1].place or 0
    while route.stops[last + 1] and guess(route.stops[last + 1]) == guess(route.stops[first]) do last = last + 1 end
    local at = {} for i = first, last do at[#at + 1] = route.stops[i].place end
    local function length() local sum, p = 0, from for _, x in ipairs(at) do sum, p = sum + math.abs(x - p), x end return sum end
    local best = length()
    for i = 1, #at do for j = i + 1, #at do
      at[i], at[j] = at[j], at[i] eq(length() >= best, true, "world " .. world .. ": no shorter exchange") at[i], at[j] = at[j], at[i]
    end end
    eq(first == 1 or guess(route.stops[first]), true, "world " .. world .. ": without an estimate comes last")
    first = last + 1
  end
end

-- 500 recipes take many short parts.
local many, pauses = {}, 0
for i = 1, 500 do many[i] = { id = i, ways = { way(i * 37 % 200, i, 1), way(i * 11 % 200, 500 - i, 1) } } end
go(many, { pause = function() pauses = pauses + 1 end }) eq(pauses > 500, true, "can wait for the next frame")

do -- a round of jobs: places on a line, one second for each step
  local function round(jobs, wage, budget)
    local env = { start = 0, finish = 0, wage = wage or 0, pause = function() end, far = function(a, b) return math.abs(a - b) end }
    local out = P.Round(jobs, env, budget or 1000)
    local ids = {}
    for i, job in ipairs(out or {}) do ids[i] = job.id end
    table.sort(ids) -- on a line, the way there and the way back are as good
    return table.concat(ids, ",")
  end
  local function job(id, place, gain, cost) return { id = id, place = place, gain = gain, cost = cost or 1, seconds = 10 } end
  local near, far, beside = job("near", 10, 54), job("far", 100, 200), job("beside", 101, 200)
  eq(round({ near }), "near", "the only job")
  eq(round({ near }, 1.79), "near", "while its gain pays for the way there and back and its work")
  eq(round({ near }, 1.8), "", "not when the plan earns as much")
  eq(round({ near, far }, 1.5), "near", "a far job that does not pay for its way stays out")
  eq(round({ near, far, beside }, 1.5), "beside,far,near", "two far jobs side by side pay for the trip")
  eq(round({ far, beside }, 1.7), "beside,far", "together, although neither pays alone")
  eq(round({ near, far, beside }, 1.5, 1), "near", "no more than the gold allows")
  eq(round({}), "", "no jobs")
end
