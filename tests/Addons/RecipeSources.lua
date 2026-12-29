-- Exercises where recipe items come from: creatures, objects, quests and drop chances.
local G = ...
local eq = G.eq

local function start()
  G.start()
  GetLibQuestieDB = function() return {
    Support = { Get = function() return { private = { areaIdToUiMapIdOverride = "return {}", areaIdToUiMapId = "return { [10] = 11 }" } } end },
    Item = { npcDrops = function(id) return id == 50 and { 7, 8 } or nil end, objectDrops = function(id) return id == 50 and { 9 } or nil end,
      questRewards = function(id) return id == 50 and { 600 } or nil end },
    Npc = { name = function(id) return "Creature" .. id end, friendlyToFaction = function() end,
      spawns = function(id) return { [10] = id == 8 and { { -1, -1 } } or { { 30, 40 } } } end },
    Object = { name = function(id) return "Object" .. id end, spawns = function() return { [10] = { { 50, 60 } } } end },
    Enum = { raceMaskById = {} },
    Quest = { requiredRaces = function() end, requiredClasses = function() end, name = function() return "Errand" end, startedBy = function() return { { 7 }, { 9 } } end, requiredLevel = function() return 30 end,
      requiredMinRep = function() return { 576, 3000 } end, preQuestSingle = function() end, preQuestGroup = function() return { 598, 599 } end,
      specialFlags = function(id) return id == 600 and 1 or 2 end, questFlags = function(id) return id == 601 and 4096 or 0 end,
      finishedBy = function() return { nil, { 9 } } end,
      reputationReward = function(id) return id == 600 and { { 576, 225 } } or nil end },
  } end
  return G.ns
end

local ns = start()
eq(table.concat(ns.ItemSources(50).drops, " "), "c7 c8 o9", "creatures and objects") eq(ns.ItemSources(50).quests[1], 600, "and quests")
eq(#ns.ItemSources(51).drops, 0, "nothing known")
eq(ns.Nearest("c7").name, "Creature7", "a hostile creature has a place too") eq(ns.Nearest("o9").x, 0.5, "and so has an object")
eq(ns.Nearest("c8"), nil, "not inside a dungeon") eq(ns.SourceName("c8"), "Creature8", "but it has a name") eq(ns.SourceName("o9"), "Object9", "an object")
eq(#ns.Vendors({ 7 }), 0, "a vendor must still be friendly")
local q = ns.Quest(600) eq(q.name, "Errand", "a quest") eq(table.concat(q.from, " "), "c7 o9", "who starts it") eq(q.level, 30, "its level")
eq(q.standing[2], 3000, "its standing") eq(#q.before, 2, "what comes first") eq(q.any, nil, "all of it") eq(q.again, true, "repeatable") eq(ns.Quest(601).again, false, "or not")
local delivery = ns.QuestieExchange(600)
eq(delivery.place, "o9", "who finishes it, not who starts it")
eq(delivery.gives[1].key, "f576", "the corrected standing")
eq(delivery.gives[1].qty, 225, "the corrected amount")
eq(delivery.limits.level, 30, "its required level")
eq(delivery.limits.before[2], 599, "its prerequisite")
eq(delivery.limits.once, nil, "the repeatable quest is not one-time")
eq(delivery.limits.min, nil, "standing gates do not come from QuestieDB")
eq(ns.QuestieExchange(601).limits.daily, true, "the reset flag")
GetLibQuestieDB = function() return { Support = {} } end
G.start() eq(G.ns.ItemSources(50), nil, "without QuestieDB") eq(G.ns.Quest(600), nil, "no quests") eq(G.ns.SourceName("c7"), nil, "no names")

-- ForeverDB
ns = start()
local tries = 0 C_AddOns.LoadAddOn = function() tries = tries + 1 end
eq(ns.Drops(50), nil, "not installed") ns.Drops(51) eq(tries, 1, "asked once")
ns = start()
local loads = 0
C_AddOns.LoadAddOn = function(name)
  loads = loads + 1 eq(name, "ForeverDB", "asked for")
  ForeverDBAPI = { GetDrops = function(id) return id == 50 and { { source = "c7", chance = 0.5, looted = 2 }, { source = "c8", chance = 0.02, looted = 500 },
    { source = "o9", chance = 0.1 }, { source = "c6" }, { source = "i5", chance = 1 } } or nil end }
end
local d = ns.Drops(50)
eq(d.c7.sure, false, "two bodies tell nothing") eq(d.c7.chance, 0.5, "though it can be shown") eq(d.c8.sure, true, "500 do") eq(d.o9.sure, true, "a server database does")
eq(d.c6.sure, false, "unknown") eq(d.i5, nil, "a container is no place") eq(next(ns.Drops(51)), nil, "nothing known") eq(loads, 1, "loaded once")
ForeverDBAPI = {} eq(ns.Drops(50), nil, "it has changed") ForeverDBAPI = nil

-- AllTheThings: the parents of a recipe tell where it comes from.
do
  local root = { mapID = 1 }
  local vendors, quests = { headerID = -58, parent = root }, { headerID = -45, parent = root }
  local list = {
    { itemID = 50, cost = { { "c", 3402, 240 } }, minReputation = { 576, 9000 }, parent = { npcID = 1, parent = vendors } },
    { itemID = 50, parent = { questID = 600, cost = { { "i", 77, 3 } }, parent = quests } },
    { itemID = 50, crs = { 7, 8 }, parent = { headerID = -63, parent = root } }, { itemID = 50, cr = 9, parent = root },
    { itemID = 50, parent = { npcID = 5, e = 14, parent = root } }, { itemID = 50, parent = { objectID = 6, parent = root } },
    { itemID = 50, parent = root }, { itemID = 50, cost = 100, parent = { npcID = 2, parent = vendors } },
  }
  G.start() local active = false
  ATTC = { HeaderConstants = { VENDORS = -58 }, Modules = { Events = { GetEventActive = function(e) return e == 14 and active end } },
    GetRawFieldContainer = function() return {} end, GetRawField = function(_, id) return id == 90 and list or nil end }
  local s = G.ns.RecipeSources(90)
  eq(#s, 7, "a world drop has no place") eq(s[1].vendor[1], 1, "a vendor") eq(s[1].item, 50, "his item") eq(s[1].costs[1].key, "c3402", "a currency") eq(s[1].costs[1].qty, 240, "how much")
  eq(s[1].standing[2], 9000, "standing") eq(s[2].quest, 600, "a quest") eq(s[2].costs[1].key, "i77", "what it takes") eq(table.concat(s[3].drops, " "), "c7 c8", "creatures")
  eq(s[4].drops[1], "c9", "one creature") eq(s[5].drops[1], "c5", "one who is no vendor") eq(s[5].event, true, "not during its event") eq(s[6].drops[1], "o6", "an object")
  eq(s[7].costs, nil, "gold is no special cost") active = true eq(G.ns.RecipeSources(90)[5].event, nil, "its event runs")
  eq(#G.ns.RecipeSources(91), 0, "unknown") ATTC = nil eq(#G.ns.RecipeSources(90), 0, "not installed")
end
