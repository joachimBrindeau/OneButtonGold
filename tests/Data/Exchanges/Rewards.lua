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
eq(answered[91899][3].qty, 45000, "before one was opened: a share of the most Blizzard says it holds")
eq(#answered[91899], 3, "other item rewards are not counted")
G.fire("QUEST_DATA_LOAD_RESULT", 91900, false)
G.retry()
eq(answered[91900], nil, "a refusal is not a zero payment")
eq(done, true, "a refusal does not block the rest of the store")

do -- what pouches really hold
  local X, slots = G.ns.Exchanges, {}
  Enum.LootSlotType = { None = 0, Item = 1, Money = 2 }
  GetNumLootItems = function() return #slots end
  GetLootSlotType = function(i) return slots[i][1] end
  GetLootSourceInfo = function(i) return unpack(slots[i], 2) end
  C_Item.GetItemIDByGUID = function(guid) return tonumber(guid:match("^Item%-(%d+)")) end
  local function open(...) slots = { ... } G.fire("LOOT_READY", true) end
  local pouch = { id = "q1", by = { quest = 1 }, gives = { { key = "g", qty = 45000, pouch = 284586, count = 1 } } }
  X.Add(pouch)
  open({ 2, "Creature-1", 900 }, { 2, "Item-5-a", 800 }, { 1, "Item-284586-a", 1 })
  eq(X.Coins(284586), 45000, "not the coins of a corpse or another item, nor goods")
  local ns, before = G.ns, #G.ns.char.log
  open({ 2, "Item-284586-mixed", 1000, "Creature-1", 900 }) G.fire("LOOT_SLOT_CLEARED", 1)
  eq(#ns.char.log, before, "no receipt for a money slot with multiple sources")
  open({ 2, "Item-284586-a", 57000 })
  eq(X.Coins(284586), 47000, "the first one counts as much as each of the five the start stands for")
  eq(X.OfQuest(1).gives[1].qty, 47000, "quests pay the new amount at once")
  eq(#ns.char.log, before, "opening alone is not a cash receipt")
  G.fire("LOOT_READY", true)
  eq(X.Coins(284586), 47000, "one window counts once")
  G.fire("LOOT_CLOSED") G.fire("LOOT_SLOT_CLEARED", 1)
  eq(#ns.char.log, before, "a cleared slot after closing is not this pouch")
  G.fire("LOOT_READY", true)
  eq(X.Coins(284586), 47000, "nor again when it is opened a second time")
  G.fire("LOOT_SLOT_CLEARED", 1)
  eq(#ns.char.log, before + 1, "taking the pouch money records a cash receipt")
  local receipt = ns.char.log[#ns.char.log]
  eq(receipt.kind, "looted", "the receipt names the source of the cash")
  eq(receipt.id, 284586, "the receipt is for this pouch")
  eq(receipt.copper, 57000, "the cash is the actual loot, not the forecast")
  eq(receipt.profit, nil, "cash before input costs is not profit")
  G.fire("LOOT_SLOT_CLEARED", 1)
  G.fire("LOOT_READY", true) G.fire("LOOT_SLOT_CLEARED", 1)
  eq(ns.char.log[#ns.char.log].copper, 57000, "duplicate clears and opens never count cash twice")
  for i = 1, 200 do open({ 2, "Item-284586-" .. i, 57000 }) G.fire("LOOT_CLOSED") end
  assert(X.Coins(284586) > 56500, "after many, what was really in them")
  eq(X.Coins(284585), 18750, "each kind by itself")
end
