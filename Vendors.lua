-- Where vendors stand, from QuestieDB when it is installed.
local _, ns = ...

local quests, zones -- the library, and its tables from area to map. False when it is missing or has changed
local places = {} -- item -> { { name, map, x, y, world } }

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

local function vendorsOf(id)
  local out, side = {}, UnitFactionGroup("player") == "Horde" and "H" or "A"
  for _, npc in ipairs(quests.Item.vendors(id) or {}) do
    if (quests.Npc.friendlyToFaction(npc) or ""):find(side) then
      for area, spots in pairs(quests.Npc.spawns(npc) or {}) do
        local map, spot = zones[1][area] or zones[2][area], spots[1]
        if map and map > 0 and spot and spot[1] >= 0 then -- inside a dungeon there is no spot on a map
          local x, y = spot[1] / 100, spot[2] / 100
          local continent, at = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
          if at then out[#out + 1] = { name = quests.Npc.name(npc), map = map, x = x, y = y, continent = continent, at = at } end
        end
      end
    end
  end
  return out
end

-- The nearest vendor of an item on this continent. Nil when unknown.
function ns.NearestVendor(id)
  local x, y, _, continent = UnitPosition("player") -- nil inside a dungeon
  if not x or not library() then return end
  if not places[id] then
    local ok, found = pcall(vendorsOf, id)
    places[id] = ok and found or {}
  end
  local best, least
  for _, v in ipairs(places[id]) do
    if v.continent == continent then
      local far = (v.at.x - x) ^ 2 + (v.at.y - y) ^ 2
      if not least or far < least then best, least = v, far end
    end
  end
  return best
end
