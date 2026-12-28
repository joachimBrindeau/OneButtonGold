-- Exercises recommendations for recipes worth learning.
local G, S = ...
local eq = G.eq
local phase, plan = S.phase, S.plan
local C

-- Recipes worth learning. The game lists recipe 90, which makes Item8 from one Item2. QuestieDB knows that Item50 teaches it.
do
  local items, side
  local function advise(change)
    C = G.start() G.scan["8"] = 1000 G.professions = { "Tailoring" } G.requires = "Requires Tailoring (300)"
    items, side = { [50] = { "Pattern: Robe", 9 } }, "H"
    for i = 100, 400 do items[i] = { "Thing " .. i, 0 } end
    local ids = { 50 } for i = 100, 400 do ids[#ids + 1] = i end
    local name, schematic = C_Spell.GetSpellName, C_TradeSkillUI.GetRecipeSchematic
    C_Spell.GetSpellName = function(id) return id == 90 and "Robe" or name(id) end
    C_TradeSkillUI.GetRecipeSchematic = function(id, ...)
      return id == 90 and { outputItemID = 8, quantityMin = 1, reagentSlotSchematics = { { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 2 } } } } } or schematic(id, ...)
    end
    GetLibQuestieDB = function() return { Support = { Get = function() return { private = { areaIdToUiMapIdOverride = "return {}", areaIdToUiMapId = "return { [10] = 11 }" } } end },
      Item = { GetAllIds = function() return ids end, Get = function(id, key) return items[id][key == "name" and 1 or 2] end, vendors = function(id) return id == 50 and { 1 } or nil end },
      Npc = { name = function() return "Ann" end, friendlyToFaction = function() return side end, spawns = function() return { [10] = { { 30, 40 } } } end } } end
    G.list = { 77, 90 }
    if change then change() end
    G.learn("Tailoring") plan() for _ = 1, 3 do G.frameEnds() end C.MakePlan() for _ = 1, 3 do G.frameEnds() end
    local learn = phase("learn") or phase("level")
    return learn and learn[1].learn
  end
  local l = advise() eq(l.from, "vendor", "sold by a vendor") eq(l.cost, 100, "four times what vendors pay") eq(l.about, true, "an estimate")
  eq(l.gain > l.cost, true, "repays its cost") eq(l.skill, nil, "we have the skill") eq(phase("learn")[1].id, 50, "shows the recipe item") eq(C.Lines()[1].output ~= 8, true, "not planned before it is learned")
  C.PinLesson(l) eq(G.pin.x, 0.3, "marks the vendor")
  items[50][1] = "Changed" G.learn("Tailoring") C.MakePlan() G.frameEnds() eq(#phase("learn"), 1, "searched once, also when the profession is opened again")
  G.learned[90] = true eq(phase("learn"), nil, "gone once learned") G.learn("Tailoring") eq(OneButtonGoldCharDB.lessons[90], nil, "forgotten") eq(OneButtonGoldCharDB.recipes[90].output, 8, "and known")
  l = advise(function() OneButtonGoldDB.vendor[50] = { price = 70 } end) eq(l.cost, 70, "the price we saw") eq(l.about, false, "is exact")
  local function soldOut() OneButtonGoldDB.vendor[50] = { price = 70, stock = 0 } end eq(advise(soldOut), nil, "not when the vendor sold out")
  l = advise(function() soldOut() G.scan["50"] = 300 end) eq(l.from, "ah", "then from the Auction House")
  l = advise(function() side = "A" G.scan["50"] = 300 end) eq(l.from, "ah", "the other side's vendor: Auction House") eq(l.cost, 300, "its price there")
  l = advise(function() G.sells = 0 G.scan["50"] = 300 end) eq(l.from, "ah", "what vendors do not buy says nothing about its price") eq(l.cost, 300, "not free")
  eq(advise(function() side = "A" end), nil, "not for sale")
  l = advise(function() items[100] = { "Pattern: Robe", 9 } side = "A" G.scan["50"], G.scan["100"] = 300, 200 end) eq(l.cost, 200, "the cheaper of two items that teach it")
  eq(advise(function() side = "A" G.scan["50"] = 1e8 end), nil, "does not repay its cost")
  l = advise(function() G.requires = "Requires Tailoring (301)" end) eq(l.skill, 301, "worth more skill") eq(l.prof, "Tailoring", "of this profession") eq(phase("learn"), nil, "not to learn yet")
  eq(advise(function() G.requires = "Requires Cooking (1)" end), nil, "not our profession")
  eq(advise(function() items[50][2] = 0 end), nil, "not a recipe item")
  eq(advise(function() OneButtonGoldDB.never.r90 = true end), nil, "never suggest")
  eq(advise(function() C_TooltipInfo.GetItemByID = function() end end), nil, "still loading") eq(G.ns.Sources.loading, true, "asked again")
  eq(advise(function() items[200] = nil end), nil, "QuestieDB has changed") eq(#C.Lines() > 0, true, "the plan still works")
  eq(advise(function() GetLibQuestieDB = nil end), nil, "not installed") eq(#C.Lines() > 0, true, "nor needed")
end
