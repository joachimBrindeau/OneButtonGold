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
eq(P.PROFILES[1].key, "earner", "the default") for _, key in ipairs({ "earner", "crafter", "leveler", "learner", "cleaner" }) do eq(seen[key], true, key .. " is saved by players") end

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
  local function points(r) return P.Product(r) == 4 and 1 or 0, "X", 1000 end
  local function plain(n, item) local w = slow() w.points, w.item = points, item return runs({ point = 60, plain = n }, w) > 0 end
  eq(plain(1, 3), true, "also what only earns gold") eq(plain(0, 3), false, "plain") eq(plain(0, 4), true, "what gives skill stays")
end
local function daily(profile) return runs(profile, { rate = function() return 1 end, daily = function() return 1000 end }) end
eq(daily({ days = 1, listed = 0.02 }) * 3, daily({ days = 3, listed = 0.02 }), "days")
eq(P.PROFILES[1].days > P.BASE.days, true, "Earner buys more for each trip") eq(P.PROFILES[3].days, P.BASE.days, "Leveler does not")
local function proven(profile) return runs(profile, { rate = function() return 1 end, daily = function() return 100 end, sales = function() return 100, 0, nil, 0 end }) end
eq(proven({}), runs({}, { rate = function() return 1 end, daily = function() return 100 end }), "our own sales give it no larger batch than new goods")
local function waits(profile) return runs(profile, { rate = function() return 1 end, daily = function() return 0.5 end }) end
eq(waits({}), 1, "two days for one is fine when it pays well") eq(waits({ hold = 3 }), 0, "hold")
eq(proven({ hold = 1000 }), proven({}), "what sells within a day does not wait")
do -- clean: only what uses something we hold, and no more of it than that goes into
  local function world(free, vendor) return { recipes = { recipe(3, { 1, 2, 6, 1 }) }, prices = { [1] = sale(100), [6] = sale(100), [3] = sale(2000) }, free = free, vendor = vendor } end
  eq(runs({}, world()) > 0, true, "others buy everything") eq(runs({ clean = 1 }, world()), 0, "clean")
  eq(runs({ clean = 1 }, world({ [1] = 10 })), 5, "buys the rest for what we hold") eq(runs({ clean = 1 }, world({ [1] = 9 })), 5, "the last one needs one more bought")
  local w = world({ [1] = 10 }) w.prices[3] = sale(250)
  eq(runs({ clean = 1 }, w), 0, "selling the goods brings more")
  local pays = function(id) return id == 1 and 1500 or 0 end
  w = { recipes = { recipe(3, { 1, 2 }) }, prices = { [1] = sale(100), [3] = sale(2000) }, free = { [1] = 10 }, profile = { clean = 1 } }
  eq(#F.plan(w).lines, 1, "crafted without a better price") w.pays = pays
  eq(#F.plan(w).lines, 0, "a vendor pays more for the goods than the craft brings")
end
do -- with the same goods in the bags: how many runs use some of them, need nothing bought, or can be paid for
  local function world(price, budget) return { recipes = { recipe(3, { 1, 2, 6, 1 }) }, prices = { [1] = sale(100), [6] = sale(100), [3] = sale(price) },
    free = { [1] = 10, [6] = 3 }, budget = budget } end
  eq(runs({ clean = 1 }, world(2000)), 5, "the rest is bought for what we hold")
  eq(runs({ share = 1 }, world(330)), 3, "nothing is bought when it only pays with what we own")
  eq(runs({ share = 1 }, world(2000, 900)), 7, "as many as the gold pays for")
end
do -- what we can make is not what we can buy
  local env = G.env({ recipes = { [1] = { recipe(1, { 6, 1 }) } }, prices = { [6] = sale(80) }, vendor = function(id) if id == 1 then return 50 end end })
  eq(P.BuyQuote(1, env).unit, 50, "from a vendor") eq(P.MakeQuote(1, env).unit, 80, "made, also when that costs more")
end
do -- payback
  local prices = { [1] = sale(100), [3] = sale(1000) }
  local env = G.env({ prices = prices })
  local lesson = recipe(3, { 1, 1 }) lesson.learn = { recipe = 3, cost = 1 }
  local cost = F.learn({}, { lesson }, env)[1].gain * 5 lesson.learn.cost = cost
  local function learns(payback) env.profile = F.profile({ payback = payback }) return #F.learn({}, { lesson }, env) end
  eq(learns(6), 1, "payback") eq(learns(4), 0, "not repaid in time")
end
P.BASE.maxListed = most
