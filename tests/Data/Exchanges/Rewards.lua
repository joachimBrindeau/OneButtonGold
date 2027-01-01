local G = ...
local eq = G.eq
G.start()
local requested, preloaded, known, answered, done = {}, {}, {}, {}, false
C_QuestLog = {
  RequestLoadQuestByID = function(id) requested[id] = true end,
  GetQuestRewardCurrencies = function(id)
    assert(known[id], "currency rewards must wait")
    return { { currencyID = 3402, baseRewardAmount = 4, totalRewardAmount = 5 } }
  end,
}
C_TaskQuest = { RequestPreloadRewardData = function(id) preloaded[id] = true end }
HaveQuestRewardData = function(id) return known[id] end
GetQuestLogRewardMoney = function(id) assert(known[id], "coin rewards must wait") return 250 end
GetNumQuestLogRewards = function(id) assert(known[id], "item rewards must wait") return 2 end
GetQuestLogRewardInfo = function(i, id) assert(known[id]) return "Reward", 1, 1, 1, true, i == 1 and 284586 or 5 end

G.ns.ReadQuestRewards({ 91899, 91900 }, function(id, gives) answered[id] = gives end, function() done = true end)
eq(requested[91899], true, "request the quest by ID")
eq(preloaded[91899], true, "request the rewards as well")
eq(answered[91899], nil, "payment is unknown before the reply")
eq(done, false, "waiting for the game")
known[91899] = true
G.fire("QUEST_DATA_LOAD_RESULT", 91899, true)
G.retry()
eq(answered[91899][1].key, "g", "the coin reward")
eq(answered[91899][1].qty, 250, "read in copper")
eq(answered[91899][2].key, "c3402", "the currency reward")
eq(answered[91899][2].qty, 5, "the total, not the base reward")
eq(answered[91899][3].key, "g", "a pouch counts as the coins in it")
eq(answered[91899][3].qty, 42000, "the least that was seen in it")
eq(#answered[91899], 3, "other item rewards are not counted")
G.fire("QUEST_DATA_LOAD_RESULT", 91900, false)
G.retry()
eq(answered[91900], nil, "a refusal is not a zero payment")
eq(done, true, "a refusal does not block the rest of the store")
