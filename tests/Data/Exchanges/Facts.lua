local G = ...
local eq = G.eq

G.start()
eq(G.ns.Exchanges.Missing(), "AllTheThings", "name the missing addon")
eq(G.ns.Exchanges.Ready(), false, "the workflow stays off")
ATTC = {}
eq(G.ns.Exchanges.Missing(), "QuestieDB", "name the other missing addon")
eq(G.ns.Exchanges.OfUse(248682), nil, "local data alone does not turn it on")
G.ns.ATTExchangesReady = function() error("do not probe readiness without both addons") end
G.fire("PLAYER_LOGIN")

G.new()
local cached, paid = nil, false
local quest = { questID = 91899, key = "questID", qs = 248765, maxReputation = { 7, 3000 }, g = { { currencyID = 3402 } } }
local unknown = { questID = 93862, key = "questID", g = { { objectiveID = 1, providers = { { "i", 262917 } } } } }
local refused = { questID = 3, key = "questID", g = { { objectiveID = 1, cost = { { "i", 10, 4 } } } } }
local noQuestie = { questID = 4, key = "questID", g = refused.g }
ATTC = {
  AddEventHandlerOnce = function(_, fn) cached = fn end,
  GetRawFieldContainer = function(field)
    if field == "questID" then return { [91899] = { quest }, [93862] = { unknown }, [3] = { refused }, [4] = { noQuestie } } end
    if field == "itemID" then
      return {
        [248682] = { { key = "itemID", itemID = 248682, spellID = 1, g = { { key = "itemID", itemID = 248765 } } } },
        [80] = { { key = "itemID", itemID = 80, spellID = 2, g = { { key = "itemID", itemID = 81 } } } },
      }
    end
  end,
}
GetLibQuestieDB = function() return {
  Support = { Get = function() return { private = { areaIdToUiMapIdOverride = "return {}", areaIdToUiMapId = "return {}" } } end },
  Enum = { raceMaskById = {} },
  Quest = {
    requiredRaces = function() end, requiredClasses = function() end, name = function(id) if id ~= 4 then return "Lieferung" end end,
    startedBy = function() end, requiredLevel = function() return 10 end, requiredMinRep = function() return { 8, 999 } end,
    preQuestSingle = function() end, preQuestGroup = function() end, specialFlags = function() return 1 end, questFlags = function() end,
    finishedBy = function() return { { 27 } } end, reputationReward = function(id) return id == 91899 and { { 7, 225 } } or nil end,
  },
} end
C_QuestLog = {
  RequestLoadQuestByID = function(id)
    assert(id ~= 93862, "quests without known inputs are not queried")
    if id == 3 then G.fire("QUEST_DATA_LOAD_RESULT", id, false) end
  end,
  GetQuestRewardCurrencies = function() assert(paid) return { { currencyID = 3402, totalRewardAmount = 5 } } end,
}
C_TaskQuest = { RequestPreloadRewardData = function() end }
HaveQuestRewardData = function(id) return id == 91899 and paid end
GetQuestLogRewardMoney = function() assert(paid) return 250 end

G.login()
local X, calls, refreshes = G.ns.Exchanges, {}, 0
G.ns.Refresh = function() refreshes = refreshes + 1 end
X.OnChange(function() calls[#calls + 1] = "first" end)
X.OnChange(function() calls[#calls + 1] = "second" end)
eq(X.Missing(), nil, "both addons are loaded")
eq(X.Ready(), false, "the ATT index is not ready yet")
eq(X.OfQuest(91899), nil, "no record from a partial cache")
cached()
eq(table.concat(calls, ","), "first,second", "both listeners run in order after the build")
eq(refreshes, 1, "refresh once after the build")
local r = X.OfQuest(91899)
eq(r.by.starter, 248765, "the starter comes from ATT")
eq(r.limits.max[2], 3000, "an ATT standing ceiling")
eq(r.limits.min, nil, "do not take standing gates from QuestieDB")
eq(r.limits.level, 10, "QuestieDB required level")
eq(r.place, "c27", "QuestieDB finisher")
eq(r.gives[1].qty, 225, "QuestieDB corrected reward")
eq(#X.Giving("c3402"), 0, "do not guess a currency reward from ATT")
eq(X.OfQuest(93862), nil, "a provider alone does not establish a consumed input")
eq(X.OfQuest(4), nil, "QuestieDB must know the quest")
eq(X.OfUse(248683), nil, "local fill inputs cannot prove the result without ATT")
eq(X.OfUse(80), nil, "an ATT result alone is not a known exchange")
for _, id in ipairs(G.ns.Sources.Wanted({})) do assert(id ~= 81, "do not scan results of uses with unknown inputs") end
local fill = X.OfUse(248682)
eq(fill.takes[1][2].qty, 20, "local data supplies input counts")
eq(fill.gives[1].key, "i248765", "ATT supplies the result")
eq(X.Ready(), false, "still waiting for the reward")
X.Add({ id = r.id, by = r.by, takes = r.takes, gives = r.gives, place = r.place, limits = r.limits, bound = true, extra = "keep" })
paid = true
G.retry()
eq(X.Ready(), true, "all rewards answered or refused")
eq(X.Giving("c3402")[1].by.quest, 91899, "the late reward is indexed")
eq(X.Giving("c3402")[1].gives[3].qty, 5, "its total amount")
eq(X.Giving("g")[1].gives[2].qty, 250, "and the late copper")
eq(X.OfQuest(91899).bound, true, "binding metadata survives a reward answer")
eq(X.OfQuest(91899).extra, "keep", "new record fields survive too")
eq(#X.Giving("f7"), 1, "the corrected standing stays indexed once")
eq(#X.Taking("i248765"), 1, "the starter cost stays indexed once")
eq(X.OfQuest(3).gives, nil, "refused rewards are still unknown")
eq(table.concat(calls, ","), "first,second,first,second", "notify again only when ready")
eq(refreshes, 2, "reward answers do not refresh the window individually")
