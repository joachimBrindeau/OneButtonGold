-- Simulates map positions, NPCs, waypoints.
local G = ...

-- What QuestieDB tells of its areas, as text: the map of each. Area 10 is map 11 unless told otherwise.
function G.zones(maps)
  return { Get = function() return { private = { areaIdToUiMapIdOverride = "return {}", areaIdToUiMapId = "return " .. (maps or "{ [10] = 11 }") } } end }
end

return function()
  -- The map: one world unit per map point.
  loadstring, setfenv = loadstring or load, setfenv or function() end
  G.pin, G.place, GetLibQuestieDB = nil, { 0, 0, 0, 1 }, nil
  G.side = "Horde" -- of the NPC we talk to, nil when neutral
  UnitExists = function() return true end
  UnitFactionGroup = function(unit) if unit == "npc" then return G.side end return "Horde" end
  UnitRace = function() return "Orc", "Orc", 2 end
  UnitClass = function() return "Warrior", "WARRIOR", 1 end
  CalculateDistance = function(x1, y1, x2, y2) return math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) end
  UnitPosition = function() return unpack(G.place, 1, 4) end
  CreateVector2D = function(x, y) return { x = x, y = y } end
  UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { map = map, x = x, y = y } end }
  G.map, G.npc = nil, nil -- the map we are on: without one, no place is learned
  C_Map = { GetBestMapForUnit = function() return G.map end, GetPlayerMapPosition = function() return { x = G.place[1] / 100, y = G.place[2] / 100 } end, GetWorldPosFromMapPos = function(map, at) return map < 100 and 1 or 2, { x = at.x * 100, y = at.y * 100 } end,
    CanSetUserWaypointOnMap = function(map) return map ~= 13 end, SetUserWaypoint = function(p) G.pin = p end,
    ClearUserWaypoint = function() G.pin = nil end, GetUserWaypoint = function() return G.pin and { uiMapID = G.pin.map, position = { x = G.pin.x, y = G.pin.y } } end }
  QuestieLoader, ATTC, TomTom, Polestar, ShortestPathForever, ForeverDBAPI = nil, nil, nil, nil, nil, nil
  C_QuestLog = { IsQuestFlaggedCompleted = function() return false end }
  C_Reputation = { GetFactionDataByID = function() end }
  C_AddOns = { LoadAddOn = function() end } -- nothing is installed
  C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on) G.tracked = on end }
end
