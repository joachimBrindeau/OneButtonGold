-- Exercises that profiles are all defined the same way, and that each of their settings reaches the planner.
local G, P, F = ...
local eq, sale, recipe = G.eq, F.sale, F.recipe

local seen = {}
for i, p in ipairs(P.PROFILES) do
  assert(type(p.key) == "string" and type(p.label) == "string" and type(p.about) == "string", "profile " .. i .. " needs a key, a label and what it does")
  eq(seen[p.key], nil, p.key .. " only once") seen[p.key] = true
  for name, value in pairs(p) do
    if name ~= "key" and name ~= "label" and name ~= "about" then
      assert(P.BASE[name], p.key .. " sets " .. name .. ", which no profile has") eq(type(value), "number", p.key .. "." .. name)
    end
  end
  for name in pairs(P.BASE) do assert(p[name] >= 0, p.key .. "." .. name) end
  for _, name in ipairs({ "gold", "share", "maxListed" }) do assert(p[name] > 0 and p[name] <= 1, p.key .. "." .. name .. " is a part of a whole") end
  assert(p.listed <= p.maxListed, p.key .. " starts with more than its most")
end
eq(P.PROFILES[1].key, "balanced", "the default") for _, key in ipairs({ "balanced", "crafter", "leveler", "learner" }) do eq(seen[key], true, key .. " is saved by players") end

-- One setting at a time, against the same world.
local function runs(profile, w)
  w = w or {} w.profile = profile
  w.recipes, w.prices = w.recipes or { recipe(3, { 1, 1 }) }, w.prices or { [1] = sale(500), [3] = sale(2000, 1000) }
  local l = F.find(F.plan(w), w.item or 3) return l and l.runs or 0
end
local most = P.BASE.maxListed P.BASE.maxListed = P.BASE.listed
eq(runs({}), 20, "2% of what is listed") eq(runs({ listed = 0.03, maxListed = 0.03 }), 30, "listed") eq(runs({ maxListed = 0.04 }), 40, "maxListed")
eq(runs({}, { budget = 10000 }), 6, "a third of the gold") eq(runs({ share = 0.5 }, { budget = 10000 }), 10, "share")
local function slow() return { item = 4, recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }) }, prices = { [1] = sale(500), [3] = sale(2000), [4] = sale(1800) }, seconds = function(id) return id == 4 and 60 or 3 end } end
eq(runs({}, slow()), 0, "too slow") eq(runs({ craft = 0 }, slow()) > 0, true, "craft")
do -- plain
  local function points(r) return r.output == 4 and 1 or 0, "X", 1000 end
  local function plain(n, item) local w = slow() w.points, w.item = points, item return runs({ point = 60, plain = n }, w) > 0 end
  eq(plain(1, 3), true, "also what only earns gold") eq(plain(0, 3), false, "plain") eq(plain(0, 4), true, "what gives skill stays")
end
local function daily(profile) return runs(profile, { rate = function() return 1 end, daily = function() return 1000 end }) end
eq(daily({ days = 1, listed = 0.02 }) * 3, daily({ days = 3, listed = 0.02 }), "days")
local function proven(profile) return runs(profile, { rate = function() return 1 end, daily = function() return 100 end, sales = function() return 100, 0, nil, 0 end }) end
eq(proven({}), 100, "our own sales raise it to what sells in a day") eq(proven({ demand = 0.5 }), 50, "demand")
local function waits(profile) return runs(profile, { rate = function() return 1 end, daily = function() return 0.5 end }) end
eq(waits({}), 1, "two days for one is fine when it pays well") eq(waits({ hold = 3 }), 0, "hold")
do -- payback
  local prices = { [1] = sale(100), [3] = sale(1000) }
  local env = { recipes = {}, skip = {}, price = function(id) return prices[id] end, vendor = function() end, most = function() return 10 end, errand = function() end, seconds = function() return 0 end,
    have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end }
  local lesson = recipe(3, { 1, 1 }) lesson.learn = { recipe = 3, cost = 1 }
  local function learn() return P.Learn({}, { lesson }, select(2, P.Plan({}, env, 1000000)), 1000000) end
  local cost = learn()[1].gain * 5 lesson.learn.cost = cost
  local function learns(payback) env.profile = setmetatable({ payback = payback }, { __index = P.BASE }) return #learn() end
  eq(learns(6), 1, "payback") eq(learns(4), 0, "not repaid in time")
end
P.BASE.maxListed = most
