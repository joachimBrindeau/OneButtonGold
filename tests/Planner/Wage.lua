-- Exercises how time affects which products pay.
local G, P, F = ...
local eq = G.eq
local sale, recipe, plan = F.sale, F.recipe, F.plan

-- crafting time: what earns little for its time, compared with the plan, is left out. The profit shown is real gold
do
  local function timed(sec, scale, price)
    return plan({ recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }) }, budget = 1000000 * scale, seconds = function(id) return id == 4 and sec or 3 end,
      prices = { [1] = sale(500 * scale), [3] = sale(2000 * scale), [4] = sale((price or 1800) * scale) } })
  end
  for _, scale in ipairs({ 1, 10, 100 }) do
    eq(#timed(3, scale).lines, 2, "as quick as the other") eq(#timed(60, scale).lines, 1, "slow for little, whatever the amounts")
    eq(#timed(10, scale).lines, 1, "three times as slow for less")
    eq(#timed(3, scale, 1400).lines, 1, "a gain that lowers the gold per hour is left out")
  end
  eq(timed(3, 1).profit, 200 * (1400 + 1210), "the profit shown stays the same") eq(timed(3, 1).wage, 200 * (1400 + 1210) / (1200 + P.TRIPS), "what a second earns, also when the first plan is the best")
  eq(#plan({ recipes = { recipe(3, { 1, 1 }) }, prices = { [1] = sale(500), [3] = sale(1000) }, seconds = function() return 60 end }).lines, 1, "nothing better to do: slow is fine")
  local function far(way, shared) -- the second product needs an item from another vendor
    return plan({ recipes = { recipe(3, { 1, 1 }), recipe(4, { shared and 1 or 6, 1 }) }, prices = { [3] = sale(2000), [4] = sale(1500) }, vendor = { [1] = 500, [6] = 500 }, seconds = function() return 1 end,
      errand = function(todo, kind, id) if kind == "vendor" then todo["at " .. id] = id == 6 and way or 10 end end })
  end
  eq(#far(10).lines, 2, "a vendor nearby") eq(#far(5000).lines, 1, "too far for what it earns") eq(#far(5000, true).lines, 2, "the same vendor counts once")
end

do -- far from the Auction House a slower product pays too, as the long way is the same for both
  local function from(trips)
    return plan({ recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }) }, budget = 1000000, trips = trips, seconds = function(id) return id == 4 and 10 or 3 end,
      prices = { [1] = sale(500), [3] = sale(2000), [4] = sale(1800) } })
  end
  local usual, near, far = from(), from(80), from(20000)
  eq(#usual.lines, 1, "the quick one alone") eq(near.wage, usual.wage, "a short way costs the least that every plan costs")
  eq(#far.lines, 2, "both for a long way") eq(far.wage, far.gain / (far.seconds + 20000), "which its gold per hour counts")
end

-- No limit on how long a plan may take: what earns the most per hour stays in full, also when that takes many hours.
do
  local function long(sec) return plan({ recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }) }, prices = { [1] = sale(500), [3] = sale(20000), [4] = sale(20000) }, budget = 10000000,
    seconds = function() return sec end }) end
  local p = long(120)
  eq(#p.lines, 2, "both pay as well for their time") eq(F.find(p, 3).runs, F.find(long(1), 3).runs, "no smaller batch for a longer plan")
  eq(p.seconds > 10 * 3600, true, "more than ten hours")
end

-- A batch too small to pay for its trip is not tried: counting down one by one made planning slow.
do
  local _, planner, F = ...
  local function world(trip)
    local tried = 0
    local w = { recipes = { F.recipe(3, { 1, 1 }), F.recipe(4, { 7, 1 }) }, prices = { [1] = F.sale(100), [3] = F.sale(1000), [4] = F.sale(110), [7] = F.sale(90) },
      seconds = function(id) if id == 4 then tried = tried + 1 end return 0 end,
      errand = function(todo, kind, id) todo[kind .. id] = id == 7 and trip or 0 end }
    return F.find(F.plan(w), 4), tried
  end
  assert(planner.TRIPS == 300, "the trips below are chosen for this")
  local line, tried = world(5000)
  assert(not line, "never pays for its trip") assert(tried < 300, "tried " .. tried .. " batches")
  line = world(1.5)
  assert(line and line.runs == 200, "a full batch still pays for a short one")
end

do -- many slow goods that earn a little: the search starts from what the plan earned before they filled it
  local recipes, prices, looks = {}, { [1] = sale(500) }, 0
  for i = 1, 120 do recipes[i], prices[100 + i] = recipe(100 + i, { 1, 1 }), sale(i == 1 and 2950 or 700 + (i * 37) % 400) end
  local p = plan({ recipes = recipes, prices = prices, budget = 1e6, seconds = function(id) return id == 101 and 3 or 20 + id % 50 end,
    pause = function() looks = looks + 1 end })
  eq(#p.lines, 1, "only what is worth its time") eq(p.lines[1].key, "r101", "the quick one")
  eq(looks < 4409, true, "without a plan of all the slow ones on the way: " .. looks .. " looks")
end

-- A part that runs out, or costs more gold than there is, limits the batch at once: counting down one by one made planning slow.
for what, w in pairs({ supply = { ore = 400, budget = 1e9 }, gold = { ore = 1e6, budget = 30000 } }) do
  local looks = 0
  local p = plan({ recipes = { recipe(3, { 1, 1 }), recipe(1, { 6, 1 }) }, prices = { [1] = sale(900, 40), [3] = sale(2000, 1e5), [6] = sale(100, w.ore) },
    budget = w.budget, pause = function() looks = looks + 1 end })
  eq(F.find(p, 3) ~= nil and F.find(p, 1, true) ~= nil, true, "made with its part: " .. what)
  eq(looks < 1000, true, "without trying each batch: " .. looks .. " looks, short of " .. what)
end

do -- vendors on one way: the second costs only what it adds to it
  local function two(saves)
    return plan({ recipes = { recipe(3, { 1, 1 }), recipe(4, { 6, 1 }) }, prices = { [3] = sale(2000), [4] = sale(1500) }, vendor = { [1] = 500, [6] = 500 },
      seconds = function() return 1 end, spots = { ["at 1"] = true, ["at 6"] = true },
      saved = function(stops) return stops == "at 1\nat 6" and saves or 0 end,
      errand = function(todo, kind, id) if kind == "vendor" then todo["at " .. id] = 5000 end end })
  end
  eq(#two(0).lines, 1, "a trip of its own does not pay")
  local both = two(4900)
  eq(#both.lines, 2, "beside the first it does")
  eq(both.seconds < 2 * 5000, true, "and the plan counts the way once")
end
