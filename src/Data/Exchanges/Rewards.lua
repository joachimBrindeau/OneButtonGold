-- Reads quest copper and currency before acceptance without selecting a quest. Of the items, only pouches of coins count.
local _, ns = ...
local pending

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
    local coins = ns.Exchanges.COINS[item]
    if coins then gives[#gives + 1] = { key = "g", qty = coins * count } end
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
