-- Simulates map positions, NPCs, waypoints.
local G = ...

-- AllTheThings with these entries, by recipe.
function G.allTheThings(recipes)
  ATTC = { HeaderConstants = { VENDORS = -58 }, GetRawFieldContainer = function() return {} end,
    GetRawField = function(f, id) return f == "recipeID" and recipes[id] or nil end }
end
-- Its entry for a recipe item that NPC 1 sells. more: what else it tells.
function G.soldEntry(item, more)
  local entry = { itemID = item, parent = { npcID = 1, parent = { headerID = -58 } } }
  for k, v in pairs(more or {}) do entry[k] = v end
  return entry
end

-- What QuestieDB tells of its areas, as text: the map of each. Area 10 is map 11 unless told otherwise.
function G.zones(maps, dungeons)
  return { Get = function() return { private = { areaIdToUiMapIdOverride = "return {}", areaIdToUiMapId = "return " .. (maps or "{ [10] = 11 }"),
    dungeons = dungeons or {} } } end }
end

-- AllTheThings with these entries by field, and QuestieDB. quest: what that tells of a quest, by question. The rest it does not know.
-- Returns what tells the addon that AllTheThings is loaded.
function G.exchangeAddons(fields, quest)
  local loaded
  fields.recipeID = fields.recipeID or {} -- always there once it is loaded
  ATTC = { AddEventHandlerOnce = function(_, fn) loaded = fn end, GetRawFieldContainer = function(field) return fields[field] end,
    GetRawField = function(field, id) return fields[field] and fields[field][id] end }
  quest.specialFlags = function() return 1 end
  for _, question in ipairs({ "requiredRaces", "requiredClasses", "startedBy", "requiredLevel", "requiredSkill", "requiredMinRep", "preQuestSingle",
    "preQuestGroup", "questFlags", "reputationReward", "finishedBy" }) do quest[question] = quest[question] or function() end end
  GetLibQuestieDB = function() return { Support = G.zones("{}"), Enum = { raceMaskById = {} }, Quest = quest, Item = { vendors = function() end }, Npc = {}, Object = {} } end
  return function() loaded() end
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
  C_Map = { GetMapLevels = function() return 0, 0 end, GetAreaInfo = function(area) return "Area" .. area end, GetBestMapForUnit = function() return G.map end, GetPlayerMapPosition = function() return { x = G.place[1] / 100, y = G.place[2] / 100 } end, GetWorldPosFromMapPos = function(map, at) return map < 100 and 1 or 2, { x = at.x * 100, y = at.y * 100 } end,
    CanSetUserWaypointOnMap = function(map) return map ~= 13 end, SetUserWaypoint = function(p) G.pin = p end,
    ClearUserWaypoint = function() G.pin = nil end, GetUserWaypoint = function() return G.pin and { uiMapID = G.pin.map, position = { x = G.pin.x, y = G.pin.y } } end }
  QuestieLoader, ATTC, TomTom, Polestar, ShortestPathForever, ForeverDBAPI, ForeverDB = nil, nil, nil, nil, nil, nil, nil
  G.questLog, G.questDone, G.turns = {}, {}, 0
  G.questMoney, G.questPaid = 0, 0
  GetNumQuestLogRewards = function() return 0 end
  G.questItems, G.questCurrencies = {}, {}
  G.progressError, G.refusal, G.onTurn = nil, nil, nil
  C_QuestLog = { IsQuestFlaggedCompleted = function(id) return G.questDone[id] or false end,
    IsOnQuest = function(id) return G.questLog[id] == true end,
    GetTitleForQuestID = function() end }
  G.questWindow = function(id, kind, choices)
    G.questID, G.questPanel, G.questChoices = id, kind, choices or 0
    G.fire(kind == "reward" and "QUEST_COMPLETE" or kind == "detail" and "QUEST_DETAIL" or "QUEST_PROGRESS")
  end
  local function panel(kind) return { IsVisible = function() return G.questPanel == kind end } end
  QuestFrameProgressPanel, QuestFrameRewardPanel, QuestFrameDetailPanel = panel("progress"), panel("reward"), panel("detail")
  GetQuestID = function() return G.questID end
  GetTitleText = function() return "Entrega" end
  ACCEPT, CONTINUE, COMPLETE_QUEST = "Accept", "Continue", "Complete Quest"
  GetNumQuestChoices = function() return G.questChoices end
  GetNumQuestItems = function() return #G.questItems end
  GetNumQuestCurrencies = function() return #G.questCurrencies end
  GetQuestItemInfo = function(_, i) return nil, nil, G.questItems[i][2] end
  GetQuestItemLink = function(_, i) return "item:" .. G.questItems[i][1] end
  C_QuestOffer = { GetQuestRequiredCurrencyInfo = function(i) return G.questCurrencies[i] end }
  IsQuestCompletable = function() return true end
  GetQuestMoneyToGet = function() return G.questMoney end
  QuestDetailAcceptButton_OnClick = function()
    local id = G.questID
    G.questLog[id], G.questPanel = true, nil
    G.fire("QUEST_ACCEPTED", id)
  end
  QuestProgressCompleteButton_OnClick = function()
    if G.progressError then G.fire("UI_ERROR_MESSAGE", 1, G.progressError) end
    G.questWindow(G.questID, "reward", G.questChoices)
  end
  QuestRewardCompleteButton_OnClick = function()
    assert(G.questChoices == 0, "only the player can choose a quest reward")
    if G.refusal then G.fire("UI_ERROR_MESSAGE", 1, G.refusal) return end
    G.turns = G.turns + 1
    local id = G.questID
    G.questLog[id], G.questDone[id], G.questPanel = nil, true, nil
    if G.onTurn then G.onTurn() end
    G.fire("QUEST_TURNED_IN", id, 0, G.questPaid)
    G.fire("QUEST_FINISHED")
  end
  C_Reputation = { GetFactionDataByID = function() end }
  C_AddOns = { LoadAddOn = function() end, IsAddOnLoadable = function() return false, "MISSING" end, DoesAddOnExist = function() return false end, -- nothing is installed
    GetAddOnMetadata = function(addon, field)
      for line in io.lines(assert(addon, "no addon") .. ".toc") do
        local value = line:match("^## " .. field .. ": (.-)%s*$")
        if value then return value end
      end
    end }
  C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on) G.tracked = on end }
end
