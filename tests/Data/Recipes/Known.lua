-- Exercises discovery of the player’s recipes.
local G, S = ...
local eq = G.eq
local line = S.line
local C

---------------------------------------------------------------- what we learn
local function known() local n = 0 for _ in pairs(OneButtonGoldCharDB.recipes) do n = n + 1 end return n end
for _, who in ipairs({ "linked", "guild", "npc" }) do G.start() G.viewing = who G.learn() eq(known(), 0, "recipes of others: " .. who) end
G.start() G.slot = { reagentType = 2, required = true } G.learn() eq(known(), 0, "a special reagent is needed")
G.slot.required = false G.learn() eq(known(), 1, "or not")
-- A recipe we do not know is kept also when it cannot be planned for gold, such as one that makes no item.
do
  C = G.start() G.slot = { reagentType = 2, required = true } G.learned = { [79] = true } G.list = { 78, 79 } G.learn()
  local r = OneButtonGoldCharDB.lessons[78]
  eq(r.recipe, 78, "kept") eq(r.prof, "Leatherworking", "with its profession") eq(r.takes, nil, "nothing to plan with")
  eq(#G.ns.Sources.Learnable(G.ns.Line), 0, "never worth learning for gold") C.MakePlan()
  G.learned[78] = true G.fire("NEW_RECIPE_LEARNED", 78) eq(OneButtonGoldCharDB.lessons[78], nil, "gone once learned")
  eq(OneButtonGoldCharDB.recipes[78], nil, "and never planned") G.list = nil
end
do -- an enchant makes no item, and is kept with what it takes, known or not
  G.start() G.skill, G.enchants, G.learned, G.list = { color = 0, grey = 90 }, { [90] = true, [91] = true }, { [90] = true }, { 90, 91 } G.learn("Enchanting")
  for id, r in pairs({ [90] = OneButtonGoldCharDB.recipes[90], [91] = OneButtonGoldCharDB.lessons[91] }) do
    eq(r.recipe, id, "kept") eq(r.takes[1][1].key, "i1", "with its materials") eq(r.grey, 90, "and where it turns grey")
    eq(G.ns.Planner.Product(r), nil, "it makes nothing")
  end
  eq(S.planned(), 0, "nothing to sell") G.list = nil
end
for what, slot in pairs({ ["no item"] = { reagents = {}, quantityRequired = 1 }, ["no ID"] = { reagents = { {} }, quantityRequired = 1 }, ["no quantity"] = { reagents = { { itemID = 4 } }, quantityRequired = 0 } }) do
  G.start() slot.reagentType = 1 G.slot = slot G.learn() eq(known(), 0, "a reagent the game tells only in part: " .. what)
end
G.start() G.learn()
G.learned, G.list = { [78] = true }, { 78 } G.learn("Tailoring") eq(known(), 2, "one more profession") G.list = nil
G.learned = {} G.learn() eq(known(), 2, "an empty list is not loaded yet") G.learned = { [79] = true, [78] = true } G.learn() eq(OneButtonGoldCharDB.recipes[77], nil, "unlearned")
G.start() G.cooldown = 100 G.learn() eq(OneButtonGoldCharDB.recipes[77].stock, 1, "waiting for its cooldown: once")
do -- The day cooldown reports time remaining, not the length of the cooldown.
  G.start() G.cooldown = 10 G.learn() G.meetMerchant()
  eq(S.planned(), 0, "not ready until the daily reset")
  G.clock, G.cooldown = G.clock + 10, nil
  eq(S.planned(), 1, "ready after the reset")
  eq(line().left, 1, "only one craft after the daily reset")
end
for wait, stock in pairs({ [60000] = false, [60001] = 1 }) do -- a minute is no reason to make only one
  G.start() GetSpellBaseCooldown = function() return wait end G.learn() eq(OneButtonGoldCharDB.recipes[77].stock or false, stock, wait .. " ms")
end
-- Totem requirements remain in Blizzard's list when met. The tool can leave the bags while the profession is closed.
do
  G.start() G.bag[9], G.needs = 1, { { "Item9", 1 } }
  G.learn() G.meetMerchant()
  eq(S.planned(), 1, "can plan while carrying the tool")
  G.bag[9] = nil
  eq(S.planned(), 0, "no materials planned after removing the required tool")
  eq(S.logged("skipped", "No vendor known"), true, "says why") local at = S.entry("skipped").at
  G.clock = G.clock + 60 S.planned() eq(S.entry("skipped").at, at, "once, not with every plan")
  G.bag[9] = 1
  eq(S.planned(), 1, "can plan again when the tool is back")
end

-- The spell name and QuestieDB's composed name are localized, but the raw name is English.
for _, names in ipairs({ { "frFR", "Brassards barbares", "Patron : Brassards barbares" },
  { "zhCN", "优质皮靴", "图样：优质皮靴" }, { "zhTW", "優質皮靴", "圖樣：優質皮靴" } }) do
  local locale, spell, pattern = unpack(names)
  G.start() G.learned, G.list = { [77] = true }, { 77, 78 }
  GetLocale = function() return locale end
  local spellName = C_Spell.GetSpellName
  C_Spell.GetSpellName = function(id) return id == 78 and spell or spellName(id) end
  local ids = { 12 }
  GetLibQuestieDB = function() return {
    Support = G.zones("{}"),
    Item = { GetAllIds = function() return ids end,
      GetRaw = function(_, key) return key == "name" and "Pattern: Barbaric Bracers" or Enum.ItemClass.Recipe end,
      Get = function(_, key) return key == "name" and pattern or Enum.ItemClass.Recipe end },
  } end
  G.learn()
  local recipes = OneButtonGoldCharDB.lessons
  recipes[78].items = {} -- the first scan with the old lookup already cached a miss
  recipes[78].itemsLocale = locale ~= "frFR" and locale or nil -- it knew the locale but not its recipe separator
  local ns = G.ns
  if locale == "frFR" then
    for i = 2, 250 do ids[i] = i + 12 end
    for _, when in ipairs({ "started", "already searching" }) do
      ns.Sources.loading = false
      eq(ns.FindRecipeItems(recipes), true, when)
      eq(ns.Sources.loading, true, when .. ": the caller should retry")
    end
    G.frameEnds()
  else
    ns.Sources.loading = false
    eq(ns.FindRecipeItems(recipes), false, "one item can be matched immediately")
    eq(ns.Sources.loading, false, "no retry is needed")
  end
  eq(recipes[78].items[1], 12, "finds a recipe item on " .. locale .. " even after a cached miss")
  local cache = recipes[78].itemsLocale
  G.learn()
  eq(recipes[78].itemsLocale, cache, "keeps the language of cached matches when rereading the profession")
end
do
  C = G.start() G.bag[10], G.bag[1], G.bag[2], G.needs = 1, 200, 100, { { "Item9", 1 } }
  local requirements = C_TradeSkillUI.GetRecipeRequirements
  C_TradeSkillUI.GetRecipeRequirements = function(id)
    local all = requirements(id)
    if all[1] and G.bag[10] then all[1].met = true end
    return all
  end
  G.learn() G.meetMerchant()
  eq(S.planned(), 1, "a different tool that meets the requirement still allows planning")
  C.MakePlan()
  eq(G.ns.Craft.Craftable(line()) > 0, true, "the alternative tool still allows crafting")
end
-- A recipe on cooldown is not planned until it is ready again, so that no materials are bought for it.
do
  C = G.start() G.cooldown = 600 G.learn() G.meetMerchant() C.SetLimit(80000)
  eq(S.planned(), 0, "on cooldown") G.clock = G.clock + 599 eq(S.planned(), 0, "still") G.clock = G.clock + 1 eq(S.planned(), 1, "ready again, without opening it") eq(line().left, 1, "once")
  G.charges = 1 G.learn() eq(S.planned(), 1, "it has a charge left") eq(line().left, 1, "and only one") G.charges = 0 G.learn() eq(S.planned(), 0, "none left") G.cooldown = nil G.learn() eq(S.planned(), 1, "over") eq(line().left > 1, true, "no limit")
  -- Making it starts the cooldown, also for the next plan.
  G.cooldown = 600 G.charges = 1 G.learn() C.MakePlan() G.charges = 0 G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77) G.fire("SPELL_UPDATE_COOLDOWN") eq(line().toPost > 0, true, "made")
  G.cooldown = nil G.fire("SPELL_UPDATE_COOLDOWN") G.cooldown = 600 -- of another spell: ours is not forgotten
  G.bag[3] = 0 line().toPost = 0 eq(S.planned(), 0, "not twice")
end
-- The player switches professions without closing the window: for a moment the name and the list are of different ones.
for _, first in ipairs({ "name", "list" }) do
  G.start() G.learned = { [77] = true, [88] = true, [99] = true }
  local lists, old = { Leatherworking = { 77 }, ["First Aid"] = { 88 }, Cooking = { 99 } }, nil
  local function event(prof, list) G.profession, G.list = prof, lists[list] G.fire("TRADE_SKILL_LIST_UPDATE") end
  for _, new in ipairs({ "Leatherworking", "First Aid", "Cooking" }) do
    if old then if first == "name" then event(new, old) else event(old, new) end end
    event(new, new) G.frameEnds() old = new
  end
  local r = OneButtonGoldCharDB.recipes
  eq(known(), 3, "nothing lost, new first: " .. first) eq(r[77].prof, "Leatherworking", first) eq(r[88].prof, "First Aid", first) eq(r[99].prof, "Cooking", first)
  -- Even when they differ for longer, nothing is lost, and the next event puts it right.
  event("Cooking", "Leatherworking") G.frameEnds() eq(known(), 3, "kept") event("Leatherworking", "Leatherworking") G.frameEnds() eq(r[77].prof, "Leatherworking", "put right")
end

do -- a long list is read over several frames, and only kept when it is complete
  local function reads() -- how many recipes the next frame reads
    local n, info = 0, C_TradeSkillUI.GetRecipeInfo
    C_TradeSkillUI.GetRecipeInfo = function(id) n = n + 1 return info(id) end
    G.frameEnds() C_TradeSkillUI.GetRecipeInfo = info
    return n
  end
  local function start()
    G.start() G.lag, G.list, G.learned = 1, {}, {}
    for i = 1, 50 do G.list[i], G.learned[100 + i] = 100 + i, true end
    S.open("Leatherworking")
  end
  start() local first = reads()
  eq(first > 0 and first < 20, true, "some in each frame") eq(known(), 0, "nothing yet") eq(OneButtonGoldCharDB.read.Leatherworking, nil, "nor called read")
  G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds(20) eq(known(), 50, "all of them, also when the list came again") eq(reads(), 0, "and then it rests")
  start() reads() G.profession, G.list = "Cooking", { 201 } G.learned[201] = true G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds(20)
  eq(known(), 1, "switched meanwhile: only the new one") eq(OneButtonGoldCharDB.recipes[201].prof, "Cooking", "under its own name")
  start() reads() G.closeProfession() G.frameEnds(20) eq(known(), 0, "closed too soon: read at the next visit") eq(OneButtonGoldCharDB.read.Leatherworking, nil, "which is asked for")
  G.lag, G.list = 0, nil
end
G.start() G.list = {} G.learn() eq(OneButtonGoldCharDB.read.Leatherworking, nil, "a list that is still empty was not read") G.list = nil
do -- saved in an older form: every profession is asked for once, also when some recipes never get materials
  G.start() G.professions = { "Leatherworking" } G.learn()
  local char = OneButtonGoldCharDB
  char.form = nil
  char.recipes[79] = { recipe = 79, prof = "Leatherworking", inputs = { { 1, 2 } }, output = 3, yield = 1 }
  char.lessons[80] = { recipe = 80, prof = "Leatherworking", inputs = { { 1, 2 } }, output = 3, yield = 1 }
  G.login() char = OneButtonGoldCharDB
  eq(G.ns.Sources.UnreadProfession(), "Leatherworking", "asked for") eq(char.recipes[79], nil, "what cannot be used is gone") eq(char.lessons[80], nil, "also one we do not know") eq(char.recipes[77] ~= nil, true, "the rest stays")
  G.slot = { reagentType = 2, required = true } G.learn() eq(G.ns.Sources.UnreadProfession(), nil, "once it was open")
  G.login() eq(G.ns.Sources.UnreadProfession(), nil, "not again at the next login") G.slot = nil
end
-- A recipe whose time the game does not tell is not planned: it would count as free.
do
  G.start() G.learn() G.meetMerchant() eq(S.planned(), 1, "with a known time")
  C_Spell.GetSpellInfo = function() end
  eq(G.ns.Sources.CastTime(77), nil, "unknown, not 0") eq(next((G.ns.Sources.Recipes())), nil, "not offered") eq(S.planned(), 0, "nor planned")
end
