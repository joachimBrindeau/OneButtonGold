-- Prints what the addon decides from the saved variables of a real character, for each profile and several budgets.
-- Run it for two versions and compare: a change that should keep every plan must print the same. See docs/DEVELOPMENT.md.
-- It reads only results, so the records inside the planner may change their form.
local account, character = arg[1], arg[2]
assert(character, "usage: lua5.1 tests/Rounds/Decisions.lua ACCOUNT_FILE CHARACTER_FILE")
local write = io.write
local G = dofile("tests/Game/Game.lua")

local RANKS = { { 75, 150 }, { 160, 225 }, { 225, 300 } } -- skill and cap of every profession
local BUDGETS = { 20000, 200000, 2000000 }
local LOSSES = { 0, 1000 } -- for a skill point

local function settle() for _ = 1, 60 do G.frameEnds() G.retry() end end
local function number(n) return n and ("%.4f"):format(n) or "-" end

local function start(mode, gold, loss, level)
  G.new()
  dofile(account) dofile(character)
  local db, char = OneButtonGoldDB, OneButtonGoldCharDB
  G.clock, G.gold = char.scanned + 60, gold
  time = function(t) return t and os.time(t) or G.clock end
  char.mode, char.loss, char.plan, char.learn, char.rounds, char.limit = mode, loss, nil, nil, nil, nil
  char.deliveries, char.deliveryBuys = nil, nil
  local profs, teaches = {}, {}
  G.professions = {}
  for _, recipes in ipairs({ char.recipes, char.lessons }) do
    for _, r in pairs(recipes) do
      if not profs[r.prof] then profs[r.prof] = true table.insert(G.professions, r.prof) end
      -- The game's tooltip tells the skill. The save does not, so take one that follows from the recipe.
      for _, item in ipairs(r.items or {}) do teaches[item] = { r.prof, math.max(1, (r.grey or 100) - 60) } end
    end
  end
  table.sort(G.professions)
  char.read = {}
  for _, prof in ipairs(G.professions) do char.read[prof] = level[1] .. "/" .. level[2] end
  GetProfessionInfo = function(i) return G.professions[i], 1, level[1], level[2], 0, 0, 100 + i end
  local tip = C_TooltipInfo.GetItemByID
  C_TooltipInfo.GetItemByID = function(id)
    local t = teaches[id]
    return t and { lines = { { leftText = "Recipe" }, { leftText = ("Requires %s (%d)"):format(t[1], t[2]) } } } or tip(id)
  end
  local market = next(db.prices)
  local C = G.login()
  db.prices[G.ns.market] = db.prices[market]
  G.ns.Sources.History = G.realHistory
  G.ns.Sources.UsualSales = G.usualSales
  G.ns.Planner.BASE.maxListed = 0.05 -- the real one: G.login sets another for the tests
  G.ns.FindRecipeItems = function() return false end -- saved with each recipe
  return C, char
end

local function show(C, char)
  C.MakePlan() settle()
  local plan = char.plan
  write("  plan spend ", number(plan.spend), " profit ", number(plan.profit), " seconds ", number(plan.seconds), " wage ", number(plan.wage), "\n")
  local points = {}
  for prof, n in pairs(plan.points or {}) do points[#points + 1] = prof .. " " .. number(n) end
  table.sort(points)
  if points[1] then write("  points ", table.concat(points, ", "), "\n") end
  for _, l in ipairs(plan.lines) do
    write(("  line %s x%d part %s cost %s price %s loss %s\n"):format(l.key, l.left, tostring(l.part or false), number(l.unitCost), number(l.price), number(l.loss)))
  end
  for _, l in ipairs(char.learn or {}) do
    write(("  learn %s from %s skill %s cost %s worth %s gain %s points %s\n"):format(G.ns.LessonKey(l), l.from, tostring(l.skill),
      number(l.cost), number(l.worth), number(l.gain), number(l.points)))
  end
  for _, l in ipairs(G.ns.Collector.List() or {}) do write(("  route r%d from %s cost %s\n"):format(l.recipe, l.from, number(l.cost))) end
  write("  step ", C.NextStep().text, "\n")
end

for _, mode in ipairs({ "earner", "crafter", "leveler", "learner" }) do
  for _, level in ipairs(RANKS) do
    for _, gold in ipairs(BUDGETS) do
      for _, loss in ipairs(mode == "leveler" and LOSSES or { 0 }) do
        write(("%s skill %d gold %d loss %d\n"):format(mode, level[1], gold, loss))
        show(start(mode, gold, loss, level))
      end
    end
  end
end
