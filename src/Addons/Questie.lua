-- Adapts the Questie database for One Button Gold.
local _, ns = ...

-- Whether its database is there, and whether Questie itself is, with its lists of services.
function ns.HasQuestie() return GetLibQuestieDB ~= nil, QuestieLoader ~= nil end

local quests, zones -- the library, and its tables from area to map. False when it is missing or has changed
local places = {} -- item, or the name of a service -> list of map and world positions

-- QuestieDB keeps these tables as text. They hold data only, so they run without access to anything.
local function decode(text)
  return setfenv(assert(loadstring(text)), {})()
end

local function library()
  if quests ~= nil or not GetLibQuestieDB then return quests end
  quests = GetLibQuestieDB(6, "OneButtonGold") or false
  if quests and not pcall(function()
    local z = quests.Support.Get("ZoneDB").private
    zones = { decode(z.areaIdToUiMapIdOverride), decode(z.areaIdToUiMapId) }
  end) then quests = false end
  return quests
end

-- Questie's own lists for its map icons. Nil until Questie has started, or without it.
local function service(name)
  local folk = QuestieLoader and QuestieLoader:ImportModule("Townsfolk")
  if name ~= "Mailbox" then return folk and folk.townsfolk and folk.townsfolk[name] end
  local faction = folk and folk.factionSpecificTownsfolk and folk.factionSpecificTownsfolk[UnitFactionGroup("player")]
  return faction and faction.Mailbox
end

-- Everything with this name, in the language of the game. list: "Item", "Object" or "Npc". Nil without any, or while QuestieDB still sorts its names.
local named = {} -- by list: "busy" or "ready"
local function idsByName(list, name)
  if not library() or not quests[list].BuildNameIndexAsync then return end
  if not named[list] then
    named[list] = "busy"
    ns.Sliced("names", quests[list].BuildNameIndexAsync, function(ok)
      named[list], quests = "ready", ok and quests -- false: it has changed
      ns.Refresh()
    end)
  end
  if named[list] == "ready" then return quests and quests[list].IdsByName(name) end
  ns.Sources.loading = true
end

-- "c" and a creature, or "o" and an object, that gives an item: the names ForeverDB uses. Returns the letter and the ID.
function ns.SourceOf(key)
  local kind, id = tostring(key):match("^([co])(%d+)$")
  return kind, tonumber(id)
end

local function spotsOf(id)
  local ids, isObject = type(id) == "string" and service(id) or nil, id == "Mailbox"
  local listed = ids ~= nil -- Questie's own list of a service: its side alone decides
  local kind, source = ns.SourceOf(id)
  if source then ids, isObject = { source }, kind == "o" end
  if type(id) == "table" then ids = id -- the NPCs themselves
  elseif type(id) == "number" then ids = quests.Item.vendors(id) or {} end
  if not ids and not isObject then ids, isObject = idsByName("Object", id), true end -- a place to craft at, like an anvil
  if not ids and id ~= "Mailbox" then ids, isObject = idsByName("Npc", id), false end -- or a vendor
  if not ids then return end
  local out, folk, side = {}, {}, UnitFactionGroup("player") == "Horde" and "H" or "A"
  local from = isObject and quests.Object or quests.Npc
  local pending
  for _, who in ipairs(ids) do
    local friend = not isObject and not source and from.friendlyToFaction(who)
    -- An auctioneer who serves both sides has the neutral Auction House, see Auction/Visit.lua.
    local allowed = isObject or source or friend == side or id ~= "Auctioneer" and friend == "AH"
    if not allowed and not listed and (not friend or friend == "") then
      allowed = ns.ATTSellerFriendly(who)
      pending = pending or allowed == nil
    end
    if allowed then
      local unit = (isObject and "GameObject" or "Creature") .. who
      folk[unit] = true
      for area, spots in pairs(from.spawns(who) or {}) do
        local map = zones[1][area] or zones[2][area]
        for _, spot in ipairs(map and map > 0 and spots or {}) do
          local x, y = spot[1] / 100, spot[2] / 100
          local continent, at
          if x >= 0 then continent, at = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y)) end -- below 0: inside a dungeon
          if at then out[#out + 1] = { name = from.name(who), map = map, x = x, y = y, continent = continent, at = at, folk = folk, unit = unit } end
        end
      end
    end
  end
  return out, pending
end

-- All friendly vendors of an item, places of a service, or NPCs of a list of IDs, that stand on a map.
function ns.Vendors(id)
  if not library() then return {} end
  if not places[id] then
    local ok, found, pending = pcall(spotsOf, id)
    -- The lists may still be loading.
    if not ok or found and not pending then places[id] = ok and found or {} end
    if ok then return found or {} end
  end
  return places[id] or {}
end

-- Gives each recipe its items, those that teach it. By name, as in "Pattern: Barbaric Bracers", because QuestieDB
-- does not know the spell. Some each frame, and saved with the recipe.
local searching
-- Visits every item of a class. Runs in ns.Sliced, some each frame.
local function eachItem(class, visit)
  local get = quests.Item.Get
  for i, id in ipairs(quests.Item.GetAllIds()) do
    if get(id, "class") == class then visit(id) end
    if i % 250 == 0 then coroutine.yield() end
  end
end
-- True while the search is busy, so the caller can stop and try again.
local function searchPending()
  if searching then ns.Sources.loading = true end
  return searching
end
-- True while our own work on the library goes on: it ends by itself, so looking again before that finds nothing new.
function ns.QuestieBusy()
  if searching then return true end
  for _, state in pairs(named) do if state == "busy" then return true end end
  return false
end
function ns.FindRecipeItems(recipes)
  if searching then return searchPending() end
  local wanted, locale = {}, GetLocale()
  if locale == "zhCN" or locale == "zhTW" then locale = locale .. ":：" end -- retry misses from before full-width colons
  for spell, r in pairs(recipes) do
    local name = r.itemsLocale ~= locale and C_Spell.GetSpellName(spell)
    if name then wanted[name] = { recipe = r, items = {} } end
  end
  if not next(wanted) or not library() then return end
  searching = true
  ns.Sliced("recipe items", function()
    local item = quests.Item.Get
    eachItem(Enum.ItemClass.Recipe, function(id)
      local name = item(id, "name") or ""
      local match = wanted[name:match(":%s*(.+)$")] or wanted[name:match("：%s*(.+)$")]
      if match then table.insert(match.items, id) end
    end)
    for _, match in pairs(wanted) do match.recipe.items, match.recipe.itemsLocale = match.items, locale end
  end, function(ok) searching, quests = false, ok and quests end)
  return searchPending()
end

-- The bags that QuestieDB knows. Looked up once per session, some each frame. Until then, those of the last time.
local lookedForBags
function ns.FindBags()
  if not lookedForBags and library() then
    lookedForBags = true
    local found = {}
    ns.Sliced("bags", function()
      eachItem(Enum.ItemClass.Container, function(id) found[#found + 1] = id end)
    end, function(ok) if ok then ns.db.bags = found else quests = false end end)
  end
  return ns.db.bags
end

-- Runs a look in the library. Nil without it, or when it has changed.
local function ask(look, ...)
  if not library() then return end
  local ok, found = pcall(look, ...)
  return ok and found or nil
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
-- A quest: { name, from, level, standing, before, any, again }. from: who starts it. standing: { faction, value }. before: quests to
-- do first, any: one of them is enough. again: it can be done more than once.
function ns.Quest(id)
  return ask(function()
    local q = quests.Quest
    local race, class = select(3, UnitRace("player")), select(3, UnitClass("player"))
    if not (allows(q.requiredRaces(id), quests.Enum.raceMaskById[race]) and allows(q.requiredClasses(id), 2 ^ (class - 1))) then return end
    local by, any = q.startedBy(id) or {}, q.preQuestSingle(id)
    return { name = q.name(id), from = keyed(keyed({}, "c", by[1]), "o", by[2]), level = q.requiredLevel(id) or 0, standing = q.requiredMinRep(id),
      before = any and any[1] and any or q.preQuestGroup(id) or {}, any = any and any[1] ~= nil or nil, again = hasBit(q.specialFlags(id), REPEATABLE) }
  end)
end

-- The corrected database is ready when the library publishes its getter.
function ns.QuestieExchangesReady()
  return library() and quests.Quest and quests.Quest.finishedBy and quests.Quest.reputationReward and true or false
end

local DAILY, WEEKLY = 4096, 32768 -- questFlags, not specialFlags
function ns.QuestieExchange(id)
  local info = ns.Quest(id)
  if not (info and info.name) then return end
  return ask(function()
    local q = quests.Quest
    local ends, flags, gives = q.finishedBy(id) or {}, q.questFlags(id), {}
    local place = ends[1] and ends[1][1] and "c" .. ends[1][1] or ends[2] and ends[2][1] and "o" .. ends[2][1] or nil
    for _, rep in ipairs(q.reputationReward(id) or {}) do gives[#gives + 1] = { key = "f" .. rep[1], qty = rep[2] } end
    local daily, weekly = hasBit(flags, DAILY), hasBit(flags, WEEKLY)
    return { id = "q" .. id, by = { quest = id }, place = place, gives = gives[1] and gives or nil,
      limits = { level = info.level, before = info.before, any = info.any, daily = daily or nil, weekly = weekly or nil,
        once = not (daily or weekly or info.again) or nil } }
  end)
end

-- The item with this name that a friendly vendor sells.
function ns.VendorItem(name)
  for _, id in ipairs(idsByName("Item", name) or {}) do if #ns.Vendors(id) > 0 then return id end end
end
