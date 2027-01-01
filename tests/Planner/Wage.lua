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

-- Two products share a far vendor: neither pays for the trip alone, both together do. The slow one makes the first plan worse.
do
  local way = 300
  local p = plan({ recipes = { recipe(3, { 1, 1 }), recipe(4, { 6, 1 }), recipe(5, { 7, 1 }), recipe(9, { 8, 1 }) },
    prices = { [3] = sale(1987), [4] = sale(1500), [5] = sale(1500), [9] = sale(130) }, vendor = { [1] = 500, [6] = 500, [7] = 500, [8] = 100 },
    seconds = function(id) return id == 9 and 1 or 0 end,
    errand = function(todo, kind, id) if kind == "vendor" and (id == 6 or id == 7) then todo["at far"] = way end end })
  eq(F.find(p, 4) ~= nil and F.find(p, 5) ~= nil, true, "both from the far vendor") eq(F.find(p, 9), nil, "not the slow one")
  eq(p.seconds, way, "the trip counts, once")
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
