-- Adapts the Questie database for One Button Gold.
local _, ns = ...

local quests, zones -- the library, and its tables from area to map. False when it is missing or has changed
local dungeons -- by area: { name, other areas, zone, entrances }, each entrance an area and a place on its map
local places = {} -- item, or the name of a service -> list of map and world positions

-- QuestieDB keeps these tables as text. They hold data only, so they run without access to anything.
local function decode(text)
  return setfenv(assert(loadstring(text)), {})()
end

-- An error while we read the library means that it has changed: it is shown, and the library counts as missing from then on.
local function changed(why)
  quests = false
  CallErrorHandler(why)
end
-- Runs a look in the library, which gives up to two answers. Nil when it has changed.
local function guarded(look, ...)
  local ok, found, more = pcall(look, ...)
  if ok then return found, more end
  changed(found)
end

local function library()
  if quests ~= nil or not GetLibQuestieDB then return quests end
  quests = GetLibQuestieDB(6, "OneButtonGold") or false
  if quests then
    guarded(function()
      local z = quests.Support.Get("ZoneDB").private
      zones, dungeons = { decode(z.areaIdToUiMapIdOverride), decode(z.areaIdToUiMapId) }, z.dungeons or {}
    end)
  end
  return quests
end
-- The same for a library that may not be there.
local function ask(look, ...) if library() then return guarded(look, ...) end end

-- Whether its database can be asked, and whether Questie itself is there, with its lists of services.
-- The database is not there when it is missing, has changed or refused our version. It never loads later than we do.
function ns.HasQuestie() return library() and true or false, QuestieLoader ~= nil end

-- Questie's own lists for its map icons. Nil until Questie has started, or without it.
local function service(name)
  local folk = QuestieLoader and QuestieLoader:ImportModule("Townsfolk")
  if name ~= "Mailbox" then return folk and folk.townsfolk and folk.townsfolk[name] end
  local faction = folk and folk.factionSpecificTownsfolk and folk.factionSpecificTownsfolk[UnitFactionGroup("player")]
  return faction and faction.Mailbox
end

-- Searches the library, some each frame.
local function search(kind, run, done)
  ns.Sliced(kind, run, function(ok, why)
    done(ok)
    if not ok then changed(why) end
  end)
end

-- Everything with this name, in the language of the game. list: "Item", "Object" or "Npc". Nil without any, or while QuestieDB still sorts its names.
local sorted = {} -- by list: false while QuestieDB sorts its names, then true
local function idsByName(list, name)
  if not library() or not quests[list].BuildNameIndexAsync then return end
  if sorted[list] == nil then
    sorted[list] = false
    search("names", quests[list].BuildNameIndexAsync, function() sorted[list] = true ns.Refresh() end)
  end
  if sorted[list] then return quests and quests[list].IdsByName(name) end
  ns.Sources.loading, ns.Sources.awaited = true, "QuestieDB names"
end

-- "c" and a creature, or "o" and an object, that gives an item: the names ForeverDB uses. Returns the letter and the ID.
function ns.SourceOf(key)
  local kind, id = tostring(key):match("^([co])(%d+)$")
  return kind, tonumber(id)
end

local SERVICES = { Mailbox = true, Auctioneer = true, Banker = true } -- only Questie lists who serves there
-- Who or what is meant: their IDs, whether they are objects, and whose side counts: "listed" when Questie lists them for a service,
-- so that QuestieDB alone decides, "any" when it does not matter. id: as ns.Vendors takes it.
local function meant(id)
  if type(id) == "table" then return id, false end -- the NPCs themselves
  if type(id) == "number" then return quests.Item.vendors(id) or {}, false end
  local kind, source = ns.SourceOf(id)
  if source then return { source }, kind == "o", "any" end
  local listed = service(id)
  if listed or SERVICES[id] then return listed, id == "Mailbox", "listed" end
  local objects = idsByName("Object", id) -- a place to craft at, like an anvil
  if objects then return objects, true end
  return idsByName("Npc", id), false -- or a vendor
end

-- Whether an NPC serves our side. Nil while AllTheThings still loads, which may know it when QuestieDB does not.
local function serves(who, id, listed)
  local friend = quests.Npc.friendlyToFaction(who)
  if friend == (UnitFactionGroup("player") == "Horde" and "H" or "A") then return true end
  -- An auctioneer who serves both sides has the neutral Auction House, see Auction/Visit.lua.
  if friend == "AH" then return id ~= "Auctioneer" end
  if listed or friend and friend ~= "" then return false end
  return ns.ATTSellerFriendly(who)
end

local function spotsOf(id)
  local ids, isObject, whose = meant(id)
  if not ids then return end
  local out, folk, pending = {}, {}, false
  local from = isObject and quests.Object or quests.Npc
  for _, who in ipairs(ids) do
    local allowed = isObject or whose == "any"
    if not allowed then
      allowed = serves(who, id, whose == "listed")
      pending = pending or allowed == nil
    end
    if allowed then
      local unit = (isObject and "GameObject" or "Creature") .. who
      folk[unit] = true
      -- inside: the name of the dungeon he is in, when the place is its entrance.
      local function add(area, x, y, inside)
        local map = zones[1][area] or zones[2][area]
        if not (map and map > 0) then return end
        x, y = x / 100, y / 100
        local continent, at = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
        if at then
          out[#out + 1] = { name = from.name(who), map = map, x = x, y = y, continent = continent, at = at, folk = folk, unit = unit, inside = inside }
        end
      end
      for area, spots in pairs(from.spawns(who) or {}) do
        local door = false
        for _, spot in ipairs(spots) do
          -- Below 0: inside a dungeon. Who serves there is reached through its entrance. What we kill or loot there has no place.
          if spot[1] < 0 then door = whose ~= "any" else add(area, spot[1], spot[2]) end
        end
        for _, at in ipairs(door and dungeons[area] and dungeons[area][4] or {}) do add(at[1], at[2], at[3], C_Map.GetAreaInfo(area)) end
      end
    end
  end
  return out, pending
end

-- All friendly vendors of an item, places of a service, or NPCs of a list of IDs, that stand on a map.
function ns.Vendors(id)
  if not library() then return {} end
  if places[id] then return places[id] end
  local found, pending = ask(spotsOf, id)
  if found and not pending then places[id] = found end -- else the lists are still loading
  return found or {}
end

-- Visits every item of a class. Runs in search, some each frame.
local function eachItem(class, visit)
  local get = quests.Item.Get
  for i, id in ipairs(quests.Item.GetAllIds()) do
    if get(id, "class") == class then visit(id) end
    if i % 250 == 0 then coroutine.yield() end
  end
end

local matching = false -- true while recipes are matched to their items
-- True while our own work that a plan waits for goes on: it ends by itself, so looking again before that finds nothing new.
function ns.QuestieBusy()
  for _, done in pairs(sorted) do if not done then return true end end
  return matching
end

local function matchRecipes(recipes)
  local wanted, locale = {}, GetLocale()
  if locale == "zhCN" or locale == "zhTW" then locale = locale .. ":：" end -- retry misses from before full-width colons
  for spell, r in pairs(recipes) do
    local name = r.itemsLocale ~= locale and C_Spell.GetSpellName(spell)
    if name then wanted[name] = { recipe = r, items = {} } end
  end
  if not next(wanted) or not library() then return end
  matching = true
  search("recipe items", function()
    local item = quests.Item.Get
    eachItem(Enum.ItemClass.Recipe, function(id)
      local name = item(id, "name") or ""
      local match = wanted[name:match(":%s*(.+)$")] or wanted[name:match("：%s*(.+)$")]
      if match then table.insert(match.items, id) end
    end)
    for _, match in pairs(wanted) do match.recipe.items, match.recipe.itemsLocale = match.items, locale end
  end, function() matching = false end)
end
-- Gives each recipe its items, those that teach it. By name, as in "Pattern: Barbaric Bracers", because QuestieDB
-- does not know the spell. Some each frame, and saved with the recipe. True while that goes on: the caller should look again.
function ns.FindRecipeItems(recipes)
  if not matching then matchRecipes(recipes) end
  if matching then ns.Sources.loading, ns.Sources.awaited = true, "QuestieDB recipe items" end
  return matching
end

-- The bags that QuestieDB knows. Looked up once per session, some each frame. Until then, those of the last time.
local lookedForBags
function ns.FindBags()
  if not lookedForBags and library() then
    lookedForBags = true
    local found = {}
    search("bags", function()
      eachItem(Enum.ItemClass.Container, function(id) found[#found + 1] = id end)
    end, function(ok) if ok then ns.db.bags = found end end)
  end
  return ns.db.bags
end

local function keyed(out, kind, ids)
  for _, id in ipairs(ids or {}) do out[#out + 1] = kind .. id end
  return out
end

-- The name of a source of an item, also of one inside a dungeon, which has no place on the map.
function ns.SourceName(key)
  local kind, id = ns.SourceOf(key)
  return ask(function() return (kind == "o" and quests.Object or quests.Npc).name(id) end)
end

-- What drops an item, and the quests that reward it: { drops, quests }. Nil without the library.
function ns.ItemSources(item)
  return ask(function()
    return { drops = keyed(keyed({}, "c", quests.Item.npcDrops(item)), "o", quests.Item.objectDrops(item)), quests = quests.Item.questRewards(item) or {} }
  end)
end

local REPEATABLE = 1 -- of specialFlags
-- Whether a quest for some races or classes is for the one with this bit. By division, as bit.band stops at 32 bits.
local function hasBit(mask, bit) return math.floor((mask or 0) / bit) % 2 == 1 end
local function allows(mask, bit) return (mask or 0) == 0 or not bit or hasBit(mask, bit) end
-- A quest: { name, from, level, skill, standing, before, any, again }. from: who starts it. skill: the profession skill it asks.
-- standing: { faction, value }. before: quests to do first, any: one of them is enough. again: it can be done more than once.
function ns.Quest(id)
  return ask(function()
    local q = quests.Quest
    local race, class = select(3, UnitRace("player")), select(3, UnitClass("player"))
    if not (allows(q.requiredRaces(id), quests.Enum.raceMaskById[race]) and allows(q.requiredClasses(id), 2 ^ (class - 1))) then return end
    local by, any, skill = q.startedBy(id) or {}, q.preQuestSingle(id), q.requiredSkill(id)
    return { name = q.name(id), skill = skill and skill[2], from = keyed(keyed({}, "c", by[1]), "o", by[2]), level = q.requiredLevel(id) or 0,
      standing = q.requiredMinRep(id),
      before = any and any[1] and any or q.preQuestGroup(id) or {}, any = any and any[1] ~= nil or nil, again = hasBit(q.specialFlags(id), REPEATABLE) }
  end)
end

local DAILY, WEEKLY = 4096, 32768 -- questFlags, not specialFlags
function ns.QuestieExchange(id)
  local info = ns.Quest(id)
  if not (info and info.name) then return end
  return ask(function()
    local q = quests.Quest
    local ends, flags, gives = q.finishedBy(id) or {}, q.questFlags(id), {}
    for _, rep in ipairs(q.reputationReward(id) or {}) do gives[#gives + 1] = { key = ns.Planner.StandingKey(rep[1]), qty = rep[2] } end
    local daily, weekly = hasBit(flags, DAILY), hasBit(flags, WEEKLY)
    return { place = keyed(keyed({}, "c", ends[1]), "o", ends[2])[1], gives = gives[1] and gives or nil,
      limits = { level = info.level, before = info.before, any = info.any, daily = daily or nil, weekly = weekly or nil,
        once = not (daily or weekly or info.again) or nil } }
  end)
end

-- The item with this name that a friendly vendor sells.
function ns.VendorItem(name)
  for _, id in ipairs(ask(idsByName, "Item", name) or {}) do if #ns.Vendors(id) > 0 then return id end end
end
