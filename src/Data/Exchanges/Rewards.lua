-- Reads quest copper and currency before acceptance without selecting a quest. Of the items, only pouches of coins count.
local _, ns = ...
local X = ns.Exchanges
local pending

-- The part of the most that a pouch holds on average: players report 67% to 85%. It counts as much as START pouches we opened.
local SHARE, START = 0.75, 5
function X.Coins(pouch)
  local seen = ns.db.coins[pouch] or { n = 0, copper = 0 }
  return math.floor((X.COINS[pouch] * SHARE * START + seen.copper) / (START + seen.n))
end

local counted, slots = {}, {} -- separate seeing the contents from taking them, once each per pouch GUID
ns.On("LOOT_READY", function() -- before auto loot takes the coins
  slots = {}
  for slot = 1, GetNumLootItems() do
    local guid, copper, other = GetLootSourceInfo(slot)
    if GetLootSlotType(slot) == Enum.LootSlotType.Money and not issecretvalue(guid) and guid and not issecretvalue(other) and other == nil
      and not issecretvalue(copper) and (copper or 0) > 0 and counted[guid] ~= "looted" then
      local pouch = C_Item.GetItemIDByGUID(guid)
      if X.COINS[pouch] then
        slots[slot] = { guid = guid, id = pouch, copper = copper }
        if not counted[guid] then
          local seen = ns.db.coins[pouch] or { n = 0, copper = 0 }
          counted[guid], ns.db.coins[pouch] = "seen", { n = seen.n + 1, copper = seen.copper + copper }
          X.Each(function(r)
            for _, g in ipairs(r.gives or {}) do if g.pouch == pouch then g.qty = X.Coins(pouch) * g.count end end
          end)
        end
      end
    end
  end
end)
ns.On("LOOT_CLOSED", function() slots = {} end)
ns.On("LOOT_SLOT_CLEARED", function(slot)
  local loot = slots[slot]
  if not loot then return end
  slots[slot] = nil
  if counted[loot.guid] == "looted" then return end
  counted[loot.guid] = "looted"
  ns.Log("looted", { id = loot.id, qty = 1, copper = loot.copper })
  ns.Refresh()
end)

ns.On("QUEST_DATA_LOAD_RESULT", function(id, ok)
  if pending and pending[id] and not ok then pending[id] = false end
end)

local function rewards(id)
  local gives, money = {}, GetQuestLogRewardMoney(id)
  if money and money > 0 then gives[1] = { key = "g", qty = money } end
  for _, currency in ipairs(C_QuestLog.GetQuestRewardCurrencies(id)) do
    gives[#gives + 1] = { key = "c" .. currency.currencyID, qty = currency.totalRewardAmount }
  end
  for i = 1, GetNumQuestLogRewards(id) do
    local _, _, count, _, _, item = GetQuestLogRewardInfo(i, id)
    if X.COINS[item] then gives[#gives + 1] = { key = "g", qty = X.Coins(item) * count, pouch = item, count = count } end
  end
  return gives
end

function ns.ReadQuestRewards(ids, answer, done)
  local index = 1
  pending = {}
  local function read()
    for i = index, math.min(index + 7, #ids) do
      local id = ids[i]
      pending[id] = time()
      if not HaveQuestRewardData(id) then
        C_QuestLog.RequestLoadQuestByID(id)
        securecallfunction(C_TaskQuest.RequestPreloadRewardData, id) -- most quests are not tasks: an error must not end the reading
      end
      index = i + 1
    end
    for id, at in pairs(pending) do
      if HaveQuestRewardData(id) then
        pending[id] = nil
        answer(id, rewards(id))
      elseif not ns.Recent(at) then pending[id] = nil end
    end
    if index <= #ids then C_Timer.After(0, read)
    elseif next(pending) then C_Timer.After(0.25, read)
    else pending = nil done() end
  end
  read()
end
