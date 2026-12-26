-- Where vendors, mailboxes, auctioneers and bankers are, and which items teach recipes, from QuestieDB when it is installed.
local _, ns = ...

local quests, zones -- the library, and its tables from area to map. False when it is missing or has changed
local places = {} -- item, or the name of a service -> { { name, map, x, y, world } }

-- QuestieDB keeps these tables as text. They hold data only, so they run without access to anything.
local function decode(text)
  local chunk = assert(loadstring(text))
  setfenv(chunk, {})
  return chunk()
end

local function library()
  if quests ~= nil then return quests end
  quests = GetLibQuestieDB and GetLibQuestieDB(6, "NextGold") or false
  local read = quests and pcall(function()
    local z = quests.Support.Get("ZoneDB").private
    zones = { decode(z.areaIdToUiMapIdOverride), decode(z.areaIdToUiMapId) }
  end)
  if not read then quests = false end
  return quests
end

-- Questie's own lists for its map icons. Nil until Questie has started, or without it.
local function service(name)
  local folk = QuestieLoader and QuestieLoader:ImportModule("Townsfolk")
  if name ~= "Mailbox" then return folk and folk.townsfolk and folk.townsfolk[name] end
  return folk and folk.factionSpecificTownsfolk and folk.factionSpecificTownsfolk[UnitFactionGroup("player")].Mailbox
end

local function spotsOf(ids, isObject)
  local out, side = {}, UnitFactionGroup("player") == "Horde" and "H" or "A"
  local from = isObject and quests.Object or quests.Npc
  for _, who in ipairs(ids) do
    if isObject or (from.friendlyToFaction(who) or ""):find(side) then
      for area, spots in pairs(from.spawns(who) or {}) do
        local map = zones[1][area] or zones[2][area]
        for _, spot in ipairs(map and map > 0 and spots or {}) do
          local x, y = spot[1] / 100, spot[2] / 100
          local continent, at
          if x >= 0 then continent, at = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y)) end -- below 0: inside a dungeon
          if at then out[#out + 1] = { name = from.name(who), map = map, x = x, y = y, continent = continent, at = at } end
        end
      end
    end
  end
  return out
end

-- All friendly vendors of an item, or places of a service, that stand on a map.
function ns.Vendors(id)
  if not library() then return {} end
  if not places[id] then
    local ok, found = pcall(function()
      local ids = type(id) == "number" and (quests.Item.vendors(id) or {}) or service(id)
      return ids and spotsOf(ids, id == "Mailbox")
    end)
    if ok and not found then return {} end -- Questie is still starting
    places[id] = ok and found or {}
  end
  return places[id]
end

-- Gives each recipe its items, those that teach it. By name, as in "Pattern: Barbaric Bracers", because QuestieDB
-- does not know the spell. Some each frame, and saved with the recipe. Returns true while it is busy.
local searching
function ns.FindRecipeItems(recipes)
  if searching then return true end
  local wanted, found, at = {}, {}, 0
  for spell, r in pairs(recipes) do
    local name = not r.items and C_Spell.GetSpellName(spell)
    if name then wanted[name], found[name] = r, {} end
  end
  if not next(wanted) or not library() then return end
  local function part()
    local ok, more = pcall(function()
      local ids, item = quests.Item.GetAllIds(), quests.Item.GetRaw
      for i = at + 1, math.min(at + 250, #ids) do
        local name = (item(ids[i], "name") or ""):match(": (.+)$")
        if wanted[name or 0] and item(ids[i], "class") == Enum.ItemClass.Recipe then table.insert(found[name], ids[i]) end
      end
      at = at + 250
      return at < #ids
    end)
    searching = ok and more
    if searching then return C_Timer.After(0, part) end
    if not ok then quests = false return end -- it has changed
    for name, r in pairs(wanted) do r.items = found[name] end
  end
  part()
  return searching
end

-- The item with this name that a friendly vendor sells. The second result is true while QuestieDB still sorts its names.
local named -- nil, "busy" or "ready"
function ns.VendorItem(name)
  if not library() or not quests.Item.BuildNameIndexAsync then return end
  if not named then
    named = "busy"
    local work = coroutine.create(function() quests.Item.BuildNameIndexAsync() end)
    local function part()
      local ok = coroutine.resume(work)
      if ok and coroutine.status(work) ~= "dead" then return C_Timer.After(0, part) end
      named = "ready"
      if not ok then quests = false end -- it has changed
      ns.Refresh()
    end
    part()
  end
  if named == "busy" then return nil, true end
  for _, id in ipairs(quests and quests.Item.IdsByName(name) or {}) do if #ns.Vendors(id) > 0 then return id end end
end

-- The nearest vendor of an item, or "Mailbox", "Auctioneer" or "Banker", on this continent. Nil when unknown.
function ns.Nearest(id)
  local x, y, _, continent = UnitPosition("player") -- nil inside a dungeon
  if not x then return end
  local best, least
  for _, v in ipairs(ns.Vendors(id)) do
    if v.continent == continent then
      local far = (v.at.x - x) ^ 2 + (v.at.y - y) ^ 2
      if not least or far < least then best, least = v, far end
    end
  end
  return best
end
