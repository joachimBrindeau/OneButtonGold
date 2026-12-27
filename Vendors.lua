-- Where vendors, mailboxes, auctioneers and bankers are, and which items teach recipes, from QuestieDB when it is installed.
local _, ns = ...

local quests, zones -- the library, and its tables from area to map. False when it is missing or has changed
local places = {} -- item, or the name of a service -> list of map and world positions

-- QuestieDB keeps these tables as text. They hold data only, so they run without access to anything.
local function decode(text)
  local chunk = assert(loadstring(text))
  setfenv(chunk, {})
  return chunk()
end

local function library()
  if quests ~= nil or not GetLibQuestieDB then return quests end
  quests = GetLibQuestieDB(6, "NextGold") or false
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
  return folk and folk.factionSpecificTownsfolk and folk.factionSpecificTownsfolk[UnitFactionGroup("player")].Mailbox
end

local function spotsOf(id)
  local ids = type(id) == "number" and (quests.Item.vendors(id) or {}) or service(id)
  if not ids then return end
  local out, folk, side = {}, {}, UnitFactionGroup("player") == "Horde" and "H" or "A"
  local isObject = id == "Mailbox"
  local from = isObject and quests.Object or quests.Npc
  for _, who in ipairs(ids) do
    local friend = not isObject and from.friendlyToFaction(who) or ""
    -- An auctioneer who serves both sides has the neutral Auction House, see Auction.lua.
    if isObject or friend == side or id ~= "Auctioneer" and friend:find(side) then
      folk[(isObject and "GameObject" or "Creature") .. who] = true
      for area, spots in pairs(from.spawns(who) or {}) do
        local map = zones[1][area] or zones[2][area]
        for _, spot in ipairs(map and map > 0 and spots or {}) do
          local x, y = spot[1] / 100, spot[2] / 100
          local continent, at
          if x >= 0 then continent, at = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y)) end -- below 0: inside a dungeon
          if at then out[#out + 1] = { name = from.name(who), map = map, x = x, y = y, continent = continent, at = at, folk = folk } end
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
    local ok, found = pcall(spotsOf, id)
    if ok and not found then return {} end -- Questie is still starting, try again next time
    places[id] = ok and found or {}
  end
  return places[id]
end

local function sliced(run, done)
  local work = coroutine.create(run)
  local function part()
    local ok = coroutine.resume(work)
    if ok and coroutine.status(work) ~= "dead" then return C_Timer.After(0, part) end
    if not ok then quests = false end -- it has changed
    done()
  end
  part()
end

-- Gives each recipe its items, those that teach it. By name, as in "Pattern: Barbaric Bracers", because QuestieDB
-- does not know the spell. Some each frame, and saved with the recipe. Returns true while it is busy.
local searching
function ns.FindRecipeItems(recipes)
  if searching then return true end
  local wanted = {}
  for spell, r in pairs(recipes) do
    local name = not r.items and C_Spell.GetSpellName(spell)
    if name then wanted[name] = { recipe = r, items = {} } end
  end
  if not next(wanted) or not library() then return end
  searching = true
  sliced(function()
    local at = 0
    while true do
      local ids, item = quests.Item.GetAllIds(), quests.Item.GetRaw
      for i = at + 1, math.min(at + 250, #ids) do
        local match = wanted[(item(ids[i], "name") or ""):match(": (.+)$")]
        if match and item(ids[i], "class") == Enum.ItemClass.Recipe then table.insert(match.items, ids[i]) end
      end
      at = at + 250
      if at >= #ids then break end
      coroutine.yield()
    end
    for _, match in pairs(wanted) do match.recipe.items = match.items end
  end, function() searching = false end)
  return searching
end

-- The item with this name that a friendly vendor sells. The second result is true while QuestieDB still sorts its names.
local named -- nil, "busy" or "ready"
function ns.VendorItem(name)
  if not library() or not quests.Item.BuildNameIndexAsync then return end
  if not named then
    named = "busy"
    sliced(quests.Item.BuildNameIndexAsync, function()
      named = "ready"
      ns.Refresh()
    end)
  end
  if named == "busy" then return nil, true end
  for _, id in ipairs(quests and quests.Item.IdsByName(name) or {}) do if #ns.Vendors(id) > 0 then return id end end
end

-- What a unit is, as in the lists of QuestieDB: "Creature" or "GameObject", and its ID.
local function whois(unit)
  local guid = UnitGUID(unit)
  if not guid or issecretvalue(guid) then return end
  local kind, _, _, _, _, id = strsplit("-", guid)
  return kind .. (id or "")
end

-- True when the game's interact key would now pick one of those who serve at this place, whichever is closest.
function ns.InReach(near)
  local who = near and whois("softinteract")
  return who and near.folk[who] or false
end

-- Where we stand, as a place. Nil inside a dungeon. map is missing when the game has none.
function ns.Here()
  local x, y, _, continent = UnitPosition("player")
  local map = x and C_Map.GetBestMapForUnit("player")
  local on = map and C_Map.GetPlayerMapPosition(map, "player")
  return x and { map = on and map, x = on and on.x, y = on and on.y, continent = continent, at = { x = x, y = y } } or nil
end
-- Yards between two places, in a straight line. Endless between continents.
function ns.Far(a, b)
  return a.continent == b.continent and ((a.at.x - b.at.x) ^ 2 + (a.at.y - b.at.y) ^ 2) ^ 0.5 or math.huge
end
ns.SAME = 20 -- yards within which two places are the same

-- Remembers where a vendor or a service is, by name: the player just opened its window.
function ns.Learn(name)
  local here, who = ns.Here(), whois("npc")
  if not (name and here and here.map) then return end
  local spots, spot = ns.char.spots[name] or {}, nil
  for _, s in ipairs(spots) do if ns.Far(s, here) <= ns.SAME then spot = s end end
  if not spot then
    spot, here.name, here.folk = here, name, {}
    table.insert(spots, spot)
  end
  if who then spot.folk[who] = true end -- several can serve side by side
  ns.char.spots[name] = spots
end

-- The nearest vendor of an item, or "Mailbox", "Auctioneer" or "Banker", on this continent. Nil when unknown.
-- From QuestieDB and from where the player has been. from: another such place to start at, instead of where we stand.
function ns.Nearest(id, from)
  from = from or ns.Here()
  local best, least = nil, math.huge
  local function look(spots, more)
    for _, v in ipairs(from and spots or {}) do
      local far = ns.Far(from, v) + more
      if far < least then best, least = v, far end
    end
  end
  look(ns.Vendors(id), 0)
  local seen = ns.db.vendor[id]
  look(ns.char.spots[seen and seen.who or id], ns.SAME) -- the same place in QuestieDB comes first: it knows all who serve there
  return best
end
