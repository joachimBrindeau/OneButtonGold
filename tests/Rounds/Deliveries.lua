local G = ...
local eq = G.eq

do
  local setup = { On = function() end }
  assert(loadfile(G.path("src/Stops/Delivery.lua")))("OneButtonGold", setup)
  setup.Deliveries, setup.Exchanges = { Ready = function() return false end }, { COINS = {} }
  eq(setup.Delivery.Step(), nil, "the delivery stop reads the plan module at call time")
end

local C, ns, cache, facts, rewards
local function title(id) return "Auftrag " .. id end
local function boot(reload, window)
  if not reload then G.new() end
  facts, rewards = {}, false
  cache = G.exchangeAddons({ questID = facts }, { name = title })
  C_QuestLog.RequestLoadQuestByID = function() end
  C_TaskQuest = { RequestPreloadRewardData = function() end }
  C_QuestLog.GetQuestRewardCurrencies = function() return {} end
  HaveQuestRewardData = function() return rewards end
  GetQuestLogRewardMoney = function() return 100 end
  C = G.login(window)
  ns = G.ns
  if not reload then cache() end
end
boot()
local windowRefreshes, stepRefreshes = 0, 0
ns.Refresh = function() windowRefreshes = windowRefreshes + 1 end
ns.RefreshStep = function() stepRefreshes = stepRefreshes + 1 end
G.fire("QUEST_LOG_UPDATE")
eq(windowRefreshes + stepRefreshes, 0, "quest log updates do not redraw without plans")
local function quest(id, qty)
  if ns.Exchanges.Ready() then
    ns.Exchanges.Add({ id = "q" .. id, by = { quest = id }, takes = { { { key = "i1", qty = qty } } } })
  else
    facts[id] = { { key = "questID", questID = id, g = { { objectiveID = 1, cost = { { "i", 1, qty } } } } } }
  end
end

local function answerRewards()
  rewards = true
  G.retry()
end
-- A /reload after which quest 10 still asks for as many.
local function reload(qty)
  boot(true)
  quest(10, qty)
  cache()
  answerRewards()
end
-- A new game in which quest 10 asks for so many Item1.
local function bootQuest(qty)
  boot()
  quest(10, qty)
end
-- Starts a delivery of one step. buys: what may be bought for it.
local function deliver(id, buys, runs)
  return ns.Deliveries.Set({ steps = { { id = id, alt = 1, runs = runs or 1 } }, buys = buys or {} })
end

quest(10, 3)
quest(11, 5)
G.questLog[10], G.questLog[11] = true, true
G.bag[1] = 8
eq(ns.KeptAside(1), 8, "two accepted quests keep their own copies even when the objectives are ready")
C_QuestLog.GetTitleForQuestID = title
local rows = ns.Deliveries.Rows()
eq(#rows, 2, "accepted quests outside the chain each explain their reserve")
G.has(rows[1].name, "Auftrag 10")
G.has(rows[1].note, "3 Item1")
G.questLog[10] = nil
G.fire("QUEST_LOG_UPDATE")
eq(ns.KeptAside(1), 5, "abandoning a quest releases only its own copies")
deliver("q11", nil, 2)
G.fire("QUEST_LOG_UPDATE")
eq(windowRefreshes, 0, "quest log updates do not redraw the whole plan")
eq(stepRefreshes, 1, "quest log updates redraw the active delivery button")
eq(ns.KeptAside(1), 10, "the accepted run is not counted twice")

G.bag[1], G.bank[1], ns.char.mail[1] = 2, 4, 3
ns.char.paid[1] = 10
eq(ns.Free(1), 0, "no bags are free")
eq(ns.Loose(1), 0, "no stock is loose")
eq(ns.Arriving(1), 0, "mail does not cover craft materials")
eq(ns.BankedMaterials(1), 0, "bank stock does not cover craft materials")
eq(ns.Incoming(1), 0, "reserving ten protects all nine held across locations")
eq(#ns.LeftOver(), 0, "nothing paid for is a surplus to sell")
G.bank[1] = 6
eq(ns.Incoming(1), 1, "only the eleventh copy is free")

local before = ns.char.plan
C.Replan()
eq(ns.char.plan, before, "an automatic replan keeps a plan with active deliveries")
C.MakePlan()
eq(ns.Deliveries.List()[1].runs, 2, "an explicit new plan carries the delivery over")
boot(true)
eq(ns.KeptAside(1), 10, "the reloaded plan reserves its commitments before the exchange store loads")
local notices = 0
ns.Exchanges.OnChange(function() notices = notices + 1 end)
quest(11, 5)
cache()
eq(ns.Exchanges.Ready(), false, "the exchange store still waits for the quest reward")
eq(notices, 1, "the built index notifies listeners before its rewards arrive")
answerRewards()
eq(notices, 2, "the real facts store announces the index and the completed rewards")
eq(ns.Deliveries.List()[1].done, 0, "delivery progress is saved per character")
eq(ns.KeptAside(1), 10, "the reloaded plan reserves the same goods")
local heldPlan = ns.char.plan
G.clock = G.clock + ns.Sources.OLD + 1
G.lastScan()
C.Replan()
eq(ns.char.plan == heldPlan, false, "an old delivery no longer prevents a fresh plan")
eq(ns.KeptAside(1), 10, "the new plan still carries the old delivery's reservations")

deliver("q11")
G.bag[1], G.bank[1], ns.char.mail[1] = 5, nil, nil
eq(ns.Time.Left(), 50, "a turn-in takes ten seconds plus a forty-second trip")

do -- The vendor lies between the Auction House and the delivery.
  boot()
  ns.Exchanges.Add({ id = "q10", by = { quest = 10 }, place = "Client", takes = { { { key = "i1", qty = 3 } } } })
  deliver("q10")
  G.bag[1], G.bag[5], G.bag[6], ns.char.banked = 3, 1, 1, {}
  ns.char.plan = ns.Planner.NewPlan({ ns.GoodsLine(5, 1, 10) })
  local x = { Auctioneer = 560, [ns.ANY_VENDOR] = 1120, Client = 1680 }
  ns.Nearest = function(id)
    if x[id] then return { name = id, continent = 1, at = { x = x[id], y = 0 } } end
  end
  ns.ToVendor = function() return G.bag[6] > 0 and { { id = 6, qty = 1 } } or {} end
  local left = ns.Time.Left()
  G.has(C.NextStep().text, "Auction House to post")
  G.place, G.bag[5], ns.Lines()[1].toPost = { 560, 0, 0, 1 }, 0, 0
  G.has(C.NextStep().text, "Sell 1 Item6")
  G.place, G.bag[6] = { 1120, 0, 0, 1 }, 0
  G.has(C.NextStep().text, "Deliver your goods to Client")
  eq(left, 325, "three forward legs, one post, one sale, one turn-in")
end

bootQuest(3)
ns.db.vendor[1] = { price = 100 }
deliver("q10", { [1] = { qty = 3, unit = 100, source = "vendor" } })
G.clock = G.clock + ns.Sources.OLD + 1
G.lastScan()
local regularPlan = ns.char.plan
regularPlan.at, regularPlan.counted = G.clock, true
eq(#ns.ToBuy(), 1, "the expired delivery still has its approved vendor purchase")
C.Replan()
eq(ns.char.plan == regularPlan, false, "an expired vendor errand cannot hold a newer plan")
eq(ns.KeptAside(1), 3, "replanning still leaves the vendor delivery reserved")

bootQuest(3)
G.bag[1] = 1
deliver("q10", { [1] = { qty = 2, unit = 100, source = "ah" } })
local _, ah = ns.ToBuy()
eq(ah[1] and ah[1].qty, 2, "the delivery buys just the missing copies")
eq(ns.BuyLimit(ns.Shortages()[1]), 110, "delivery goods use the same ten-percent minimum margin")
boot(true)
eq(ns.Exchanges.Ready(), false, "the store waits for the addon cache after a reload")
eq(#ns.Shortages(), 0, "loading records do not authorize a purchase")
eq(ns.KeptAside(1), 3, "loading records do not release commitments")
GetLibQuestieDB = nil
C = G.login()
ns = G.ns
eq(ns.Exchanges.Missing(), "QuestieDB", "the store names the missing addon")
eq(#ns.Shortages(), 0, "an absent addon does not authorize a purchase")
boot(true)
quest(10, 3)
cache()
answerRewards()
ns.Sources.Price = function() return { now = 111 } end
eq(#select(2, ns.ToBuy()), 0, "a newer higher price does not raise the approved limit")
boot(true)
quest(10, 4)
cache()
eq(ns.KeptAside(1), 3, "partly loaded data cannot rewrite saved delivery costs")
answerRewards()
eq(#ns.Shortages(), 0, "a changed record cannot authorize a purchase")
eq(ns.KeptAside(1), 0, "closing a changed delivery frees its saved costs")
eq(ns.Deliveries.List()[1].closed, "Delivery q10 changed", "the reason for closing is saved")
deliver("q10")
boot(true)
cache()
eq(ns.Deliveries.Active(), false, "a missing record closes the delivery")
eq(ns.Deliveries.List()[1].closed, "Delivery q10 is no longer known", "the reason for closing a missing delivery is saved")
eq(C.GoesOn(), false, "a closed delivery does not hold the current plan")
local closedPlan = ns.char.plan
C.Replan()
eq(ns.char.plan == closedPlan, false, "a closed delivery permits a fresh plan")

quest(10, 4)
deliver("q10")
reload(4)
eq(ns.Exchanges.OfQuest(10).gives[1].qty, 100, "the native reward arrived for the unchanged quest")
eq(ns.KeptAside(1), 4, "a different reward answer does not close an unchanged delivery")
eq(ns.Deliveries.List()[1].record, nil, "only the selected costs are saved, not the exchange record")

bootQuest(3)
local way = { recipe = 6, stop = "v", chain = { steps = { { id = "q10", alt = 1, runs = 1 } }, buys = {} } }
eq(ns.Deliveries.Choose(way), true, "the lesson starts its delivery")
boot(true)
cache()
eq(ns.Deliveries.Active(), false, "a missing record closes the lesson chain")
eq(not not ns.Deliveries.Earned(way), false, "closing a lesson chain does not earn its reward")
quest(10, 4)
eq(ns.Deliveries.Choose(way), true, "a new chain can be chosen for the same lesson")
G.fire("QUEST_TURNED_IN", 10, 0, 0)
eq(ns.Deliveries.Earned(way), true, "a completed chain earns its reward")
boot(true)
eq(ns.Deliveries.Earned(way), true, "the completed outcome is saved across reload")
ns.Deliveries.Skip({ learn = way })
eq(not not ns.Deliveries.Earned(way), false, "skipping forgets the earned chain")

bootQuest(3)
eq(ns.Deliveries.Choose(way), true, "there is a lesson delivery to keep or retire")
ns.Deliveries.Adopted({ way })
eq(ns.Deliveries.Active(), true, "a new plan still offering the same lesson keeps its chain")
ns.Deliveries.Adopted({ { recipe = way.recipe, stop = "other" } })
eq(ns.Deliveries.Active(), false, "a different source for the same lesson does not own the old chain")

bootQuest(3)
eq(ns.Deliveries.Choose(way), true, "a recipe to refuse")
ns.Core.SkipItem({ learn = way }, ns.LessonKey(way))
eq(ns.Deliveries.Active(), false, "never suggesting a recipe ends its delivery too")
eq(ns.db.never[ns.LessonKey(way)], true, "and it stays refused")

do -- costs that name one item twice, and gold nobody knows the amount of
  boot()
  quest(10, 1)
  ns.Exchanges.Add({ id = "q12", by = { quest = 12 }, takes = { { { key = "i1", qty = 2 }, { key = "i1", qty = 3 }, { key = "g" } } } })
  deliver("q12")
  eq(ns.KeptAside(1), 5, "both amounts are kept aside")
  G.has(ns.Deliveries.Rows()[1].note, "Unknown gold")
end

local function accepted()
  bootQuest(3)
  G.questLog[10] = true
  deliver("q10", nil, 2)
  G.questLog[10] = nil
end

-- Both native event orders count exactly one run and leave the next one reserved.
local function removed() G.fire("QUEST_REMOVED", 10, false) end
local function turnedIn() G.fire("QUEST_TURNED_IN", 10, 0, 0) end
for _, removalFirst in ipairs({ true, false }) do
  accepted()
  if removalFirst then removed() turnedIn() else turnedIn() removed() end
  G.second()
  local order = removalFirst and "removal before turn-in" or "removal after turn-in"
  eq(ns.Deliveries.List()[1].done, 1, order .. " counts exactly one run")
  eq(ns.KeptAside(1), 3, order .. " leaves the next run reserved")
end

accepted()
G.fire("QUEST_REMOVED", 10, false)
eq(ns.KeptAside(1), 6, "removal alone does not immediately release goods")
G.second()
eq(ns.KeptAside(1), 0, "an abandoned delivery releases its goods after waiting for the game")
eq(ns.Deliveries.List()[1].closed, "Delivery q10 was abandoned", "the abandonment reason is saved")
eq(C.GoesOn(), false, "abandonment no longer keeps the plan")

accepted()
G.fire("QUEST_REMOVED", 10, false)
G.questDone[10] = true
G.second()
eq(ns.Deliveries.List()[1].done, 1, "the game completion flag can confirm a missing turn-in event")
G.fire("QUEST_TURNED_IN", 10, 0, 0)
eq(ns.Deliveries.List()[1].done, 1, "a late turn-in event does not recount a recovered run")
eq(ns.KeptAside(1), 3, "the next run stays reserved after a late turn-in event")
G.questLog[10] = true
G.fire("QUEST_ACCEPTED", 10)
G.questLog[10] = nil
G.fire("QUEST_TURNED_IN", 10, 0, 0)
eq(ns.Deliveries.List()[1].done, 2, "the next accepted run is counted normally")

bootQuest(3)
G.questDone[10], G.questLog[10] = true, true
deliver("q10", nil, 2)
G.questLog[10] = nil
G.fire("QUEST_REMOVED", 10, false)
G.second()
eq(ns.Deliveries.List()[1].done, 0, "an old completion flag does not confirm this abandoned run")
G.has(ns.Deliveries.List()[1].closed, "was abandoned")

do -- two steps with the same quest: what the game tells of it is about the first that is not done
  bootQuest(3)
  G.questLog[10] = true
  ns.Deliveries.Set({ steps = { { id = "q10", alt = 1, runs = 2 }, { id = "q10", alt = 1, runs = 1 } }, buys = {} })
  G.questLog[10] = nil
  G.fire("QUEST_TURNED_IN", 10, 0, 0)
  G.fire("QUEST_REMOVED", 10, false)
  G.second()
  eq(ns.Deliveries.List()[1].done, 1, "one run of the first") eq(ns.Deliveries.List()[2].closed, nil, "the second was not abandoned")
end

bootQuest(3)
quest(11, 5)
ns.Exchanges.Add({ id = "v5:1", by = { vendor = { 1 }, item = 5 }, takes = { { { key = "c1", qty = 2 } } },
  gives = { { key = "i5", qty = 1 } } })
ns.Deliveries.Set({ steps = { { id = "q10", alt = 1, runs = 1 }, { id = "v5:1", alt = 1, runs = 1 },
  { id = "q11", alt = 1, runs = 1 } }, buys = {} })
G.fire("QUEST_TURNED_IN", 10, 0, 0)
G.questWindow(11, "progress", 0)
eq(C.NextStep().phase == "delivery", false, "the next quest waits behind the currency purchase")
G.fire("QUEST_TURNED_IN", 11, 0, 0)
eq(ns.Deliveries.List()[3].done, 0, "an unrelated turn-in cannot advance behind the vendor step")
ns.Deliveries.Finish(ns.Deliveries.Next())
eq(C.NextStep().phase, "delivery", "a confirmed vendor step hands control back to the next quest")

bootQuest(3)
G.bag[1], G.questLog[10] = 4, true
deliver("q10")
G.questItems = { { 1, 3 } }
G.questWindow(10, "progress", 2)
boot(true)
quest(10, 3)
eq(C.NextStep().phase == "delivery", false, "the delivery stop offers nothing while loading")
cache()
answerRewards()
eq(C.NextStep().phase, "delivery", "the main button can continue the open quest")
ACCEPT, CONTINUE, COMPLETE_QUEST = "Annehmen", "Weiter", "Abschließen"
eq(C.NextStep().text, CONTINUE .. " " .. GetTitleText(), "progress uses the native label")
C.Run()
eq(G.turns, 0, "continuing and taking a reward are separate clicks")
eq(C.NextStep().run, nil, "the player must choose a reward")
G.questMoney = 20
G.questWindow(10, "progress", 0)
C.Run()
eq(G.turns, 0, "a required gold payment is never confirmed by the button")
eq(C.NextStep().run, nil, "the player must review the gold cost")
G.questMoney = 0
G.questItems = { { 1, 3 } }
G.questCurrencies = { { currencyID = 9, requiredAmount = 2 } }
G.questWindow(10, "progress", 0)
C.Run()
eq(G.turns, 0, "an unplanned live currency cost cannot be claimed")
G.has(C.NextStep().text, "Review the cost")
G.questCurrencies = {}
G.questItems[1][2] = 4
G.questWindow(10, "reward", 0)
C.Run()
eq(G.turns, 0, "the reward window cannot charge a different item quantity")
G.questItems[1][2] = 3
G.questWindow(10, "progress", 0)
G.onTurn = function()
  eq(ns.Deliveries.List()[1].done, 0, "only the turn-in event counts the run")
  G.bag[1] = G.bag[1] - 3
end
G.progressError = "Unrelated error"
local requiredItems = GetNumQuestItems
GetNumQuestItems = function() return G.questPanel == "reward" and 0 or requiredItems() end
C.Run()
eq(G.turns, 1, "an unrelated error does not prevent the successful one-click turn-in")
eq(ns.Deliveries.List()[1].done, 1, "the game event counts the run")
eq(ns.KeptAside(1), 0, "turning in releases the reserve")
C.Run()
eq(G.turns, 1, "the same reward is not taken again")

local function rewardWithoutProof(progress, reopen)
  bootQuest(3)
  G.questLog[10], G.bag[1] = true, 5
  deliver("q10")
  if progress then
    G.questItems = { { 1, progress } }
    G.questWindow(10, "progress", 0)
    if reopen then
      G.questChoices = 1
      C.Run()
      G.questPanel = nil
      G.fire("QUEST_FINISHED")
    else C.Run() end
  end
  G.questItems = {}
  G.questWindow(10, "reward", 0)
  G.has(C.NextStep().text, "Review the cost")
  C.Run()
  eq(G.turns, 0, "without proof from this quest window, required costs must be readable")
end
rewardWithoutProof()
rewardWithoutProof(4)
rewardWithoutProof(3, true)

local function limitedReward(limits, complete, currency, panel, standing, rise)
  boot()
  local gives = { { key = "c9", qty = 2 } }
  if rise then gives[#gives + 1] = { key = "f7", qty = rise } end
  ns.Exchanges.Add({ id = "q10", by = { quest = 10 }, limits = limits,
    takes = { { { key = "i1", qty = 3 } } }, gives = gives })
  G.questLog[10], G.bag[1], G.questItems = true, 3, { { 1, 3 } }
  C_CurrencyInfo.GetCurrencyInfo = function()
    if type(currency) == "function" then return currency() end
    return currency
  end
  C_Reputation.GetFactionDataByID = function() return { currentStanding = standing } end
  deliver("q10")
  G.questDone[10] = complete
  G.questWindow(10, panel, 0)
  C.Run()
  return G.turns, ns.Deliveries.List()[1].refused
end

local currencyRoom = { quantity = 9, maxQuantity = 10 }
eq(limitedReward({ daily = true }, true, currencyRoom, "progress"), 0,
  "a completed daily quest with an overflowing reward cannot be claimed from progress")
eq(limitedReward({ weekly = true }, true, { maxQuantity = 0 }, "reward"), 0,
  "a completed weekly quest cannot be claimed from the reward panel")
local turns, reason = limitedReward(nil, false, currencyRoom, "reward")
eq(turns, 0, "a reward that no longer fits cannot be claimed")
G.has(reason, "Not enough room")
turns, reason = limitedReward(nil, false, nil, "progress")
eq(turns, 0, "a reward with an unreadable cap cannot be claimed")
G.has(reason, "Unknown")
turns, reason = limitedReward({ max = { 7, 100 } }, false, { maxQuantity = 0 }, "progress", 100)
eq(turns, 0, "a standing gate that no longer holds blocks the reward")
G.has(reason, "Standing requirement")
turns, reason = limitedReward({ max = { 7, 100 } }, false, { maxQuantity = 0 }, "progress", 99, 2)
eq(turns, 0, "a reward that crosses the standing ceiling cannot be claimed")
G.has(reason, "Standing ceiling")
turns, reason = limitedReward(nil, false, function()
  return { quantity = G.questPanel == "reward" and 9 or 8, maxQuantity = 10 }
end, "progress")
eq(turns, 0, "the automatic claim rechecks a cap changed since progress")
G.has(reason, "Not enough room")

local function currencyPayment(currency)
  boot()
  ns.Exchanges.Add({ id = "q10", by = { quest = 10 },
    takes = { { { key = "c9", qty = 2 } } }, gives = { { key = "c9", qty = 2 } } })
  G.questLog[10], G.questCurrencies = true, { { currencyID = 9, requiredAmount = 2 } }
  C_CurrencyInfo.GetCurrencyInfo = function() return currency end
  deliver("q10")
  G.questWindow(10, "reward", 0)
  C.Run()
  return G.turns, ns.Deliveries.List()[1].refused
end

turns, reason = currencyPayment({ quantity = 4, totalEarned = 10, maxQuantity = 10, useTotalEarnedForMaxQty = true })
eq(turns, 0, "a currency payment does not free room under a cap on total earned")
G.has(reason, "Not enough room")
eq(currencyPayment({ quantity = 4, totalEarned = 10, maxQuantity = 10 }), 1, "the same reward fits a cap on balance")
eq(currencyPayment({ quantity = 4, totalEarned = 10, maxQuantity = 4 }), 1, "the payment frees room at a full balance cap")
turns, reason = currencyPayment({ quantity = 4, maxQuantity = 10, useTotalEarnedForMaxQty = true })
eq(turns, 0, "an unreadable earned total cannot make room for a reward")
G.has(reason, "Unknown cap")

bootQuest(3)
G.questLog[10], G.bag[1], G.questItems = true, 3, { { 1, 3 } }
deliver("q10")
G.questWindow(10, "progress", 0)
G.questItems = {}
G.questWindow(10, "reward", 0)
C.Run()
eq(G.turns, 1, "manually continuing also preserves the validated progress costs")

bootQuest(3)
G.questLog[10], G.bag[1], G.questItems = true, 4, { { 1, 3 } }
deliver("q10")
G.questWindow(10, "progress", 0)
local continue = QuestProgressCompleteButton_OnClick
QuestProgressCompleteButton_OnClick = function()
  G.questItems[1][2] = 4
  continue()
end
C.Run()
eq(G.turns, 0, "automatically continuing does not claim a changed reward-panel price")
G.has(C.NextStep().text, "Review the cost")
C.Run()
eq(G.turns, 0, "a second click cannot use the older proof to pay the new price")
G.questItems, G.questMoney = {}, 20
eq(C.NextStep().run, nil, "readable gold overrides proof even when item costs disappear")

bootQuest(1)
quest(11, 1)
G.questLog[10], G.questLog[11], G.bag[1] = true, true, 2
ns.Exchanges.Add({ id = "u1", by = { use = 1 }, takes = { { { key = "i1", qty = 1 } } }, gives = { { key = "i2", qty = 1 } } })
ns.Exchanges.Add({ id = "q12", by = { quest = 12, starter = 1 }, takes = { { { key = "i1", qty = 1 } } } })
for _, id in ipairs({ "u1", "q12" }) do
  deliver(id)
  eq(ns.Delivery.Step(), nil, "neither starter nor use can take the accepted quests' stock")
  eq(ns.Deliveries.CraftStock(1), 0, "delivery craft stock also protects the accepted quests' shares")
  G.bag[1] = 3
  eq(ns.Delivery.Step().item, 1, "the step can use its own reserved copy")
  G.bag[1] = 2
end

boot(false, true)
ns.Exchanges.Add({ id = "u1", by = { use = 1 }, takes = {
  { { key = "i1", qty = 1 }, { key = "i2", qty = 3 } }, { { key = "i1", qty = 1 }, { key = "i4", qty = 1 } },
},
  gives = { { key = "i3", qty = 1 } } })
G.bag[1], G.bag[2], G.bag[4] = 2, 6, 1
deliver("u1")
OneButtonGoldFrame:Show()
local cast = OneButtonGoldCastButton
eq(cast:IsShown(), false, "the secure click cannot choose between two usable alternatives")
G.has(C.NextStep().text, "Item4")
G.add(4, -1)
G.tick()
eq(cast:GetAttribute("item"), "item:1", "the main button offers secure item use by ID")
cast:GetScript("PreClick")(cast, "LeftButton", false)
cast:GetScript("PostClick")(cast, "LeftButton", false)
eq(cast:IsShown(), false, "the same use cannot be clicked while waiting")
eq(ns.Deliveries.List()[1].done, 0, "a click by itself does not prove a use succeeded")
G.bag[3] = 1
G.fire("BAG_UPDATE_DELAYED")
G.tick()
eq(ns.Deliveries.List()[1].done, 1, "the result confirms the use even before input counts change")

bootQuest(3)
G.bag[1], G.questLog[10] = 3, true
deliver("q10", { [1] = { qty = 1, unit = 100, source = "ah" } })
G.questItems = { { 1, 3 } }
G.questWindow(10, "reward", 0)
G.refusal = "No hay espacio"
C.Run()
eq(ns.Deliveries.List()[1].refused, nil, "an error alone does not close the request")
G.second()
eq(C.NextStep().text, G.refusal, "the game's refusal is shown verbatim")
reload(3)
G.refusal = nil
C.Run()
eq(G.turns, 0, "reloading does not retry a refused turn-in")
eq(ns.KeptAside(1), 3, "a refusal does not release the reserved goods")
G.bag[1] = 2
eq(#ns.Shortages(), 0, "a refused delivery cannot buy replacements until the next scan")
eq(C.GoesOn(), false, "a refused delivery no longer holds the plan")
local refusedPlan = ns.char.plan
C.Replan()
eq(ns.char.plan == refusedPlan, false, "a fresh plan can be made while delivery retries wait")
G.bag[5], G.sells, G.goods = 3, 25, {}
ns.char.paid[5], G.scan["5"], G.market[5] = 100, 20, { { 20, 50 } }
ns.db.vendor[5] = { price = 100, stock = 0, who = "Vendor", at = G.clock }
G.fire("MERCHANT_SHOW")
eq(C.NextStep().phase, "sell", "a refused delivery does not hide other work on the button")
C.Run()
eq(#G.vendored, 1, "unrelated work still proceeds while the delivery waits")

bootQuest(3)
G.bag[1], G.market[1] = 1, { { 100, 50 } }
deliver("q10", { [1] = { qty = 2, unit = 100, source = "ah" } })
G.fire("AUCTION_HOUSE_SHOW")
for _ = 1, 3 do C.NextStep() G.results(1) end
G.has(C.NextStep().text, "Buy 2 Item1")
C.Run()
eq(G.confirmed, 0, "the first click only requests the final price")
G.fire("COMMODITY_PRICE_UPDATED", 110, 220)
C.Run()
eq(G.confirmed, 1, "the second click confirms at the approved limit")
G.fire("COMMODITY_PURCHASE_SUCCEEDED")
G.fire("AUCTION_HOUSE_CLOSED")
reload(3)
eq(#ns.Shortages(), 0, "the same goods still in transit are not bought after reload")
eq(ns.ToCollect()[1].qty, 2, "the next destination is the mailbox for those goods")
-- Even if the bought stock disappears, this plan already used all of its approval.
ns.char.mail[1], G.bag[1] = nil, nil
eq(#ns.Shortages(), 0, "lost stock does not restore the spent purchase allowance after reload")

boot()
ns.Exchanges.Add({ id = "q10", by = { quest = 10 }, takes = { { { key = "i8", qty = 1 } } } })
G.scan["8"] = 100
deliver("q10", { [8] = { qty = 1, unit = 100, source = "ah" } })
C_AuctionHouse.PlaceBid(9, 100)
eq(ns.char.deliveryBuys[8].qty, 1, "placing a bid does not spend the allowance")
G.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 9)
eq(ns.char.mail[8], 1, "the identified single-item receipt is counted as incoming")
eq(ns.char.deliveryBuys[8].qty, 0, "the single-item receipt spends the saved delivery allowance")
ns.char.mail[8] = nil
eq(#ns.Shortages(), 0, "losing that incoming item does not restore the purchase allowance")

for _, hadDelivery in ipairs({ true, false }) do
  boot()
  ns.Exchanges.Add({ id = "q10", by = { quest = 10 }, takes = { { { key = "i8", qty = 1 } } } })
  G.scan["8"] = 100
  local order = { steps = { { id = "q10", alt = 1, runs = 1 } }, buys = { [8] = { qty = 1, unit = 100, source = "ah" } } }
  if hadDelivery then ns.Deliveries.Set(order) end
  C_AuctionHouse.PlaceBid(9, 100)
  if hadDelivery then ns.Deliveries.TurnedIn(10) end
  ns.Deliveries.Set(order)
  G.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 9)
  eq(ns.char.mail[8], 1, "an earlier bid still counts as incoming")
  eq(ns.char.deliveryBuys[8].qty, 1, hadDelivery and "a repeat delivery does not pay for the earlier run's bid"
    or "a new delivery does not pay for a bid placed without one")
end

do
  boot()
  for _, id in ipairs({ 10, 11 }) do
    ns.Exchanges.Add({ id = "q" .. id, by = { quest = id }, takes = { { { key = "i8", qty = 1 } } } })
  end
  G.scan["8"] = 100
  ns.Deliveries.Set({ steps = { { id = "q10", alt = 1, runs = 1 }, { id = "q11", alt = 1, runs = 1 } },
    buys = { [8] = { qty = 2, unit = 100, source = "ah" } } })
  C_AuctionHouse.PlaceBid(9, 100)
  ns.Deliveries.TurnedIn(10)
  G.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 9)
  eq(ns.char.deliveryBuys[8].qty, 1, "a bid still pays from its own deliveries after their first one is done")
end

boot()
ns.Exchanges.Add({ id = "q12", by = { quest = 12, starter = 1 }, limits = { once = true },
  takes = { { { key = "i1", qty = 1 } } } })
G.bag[1] = 1
local chain = { steps = { { id = "q12", alt = 1, runs = 1 } }, buys = { [1] = { qty = 1, unit = 100, source = "ah" } } }
ns.Deliveries.Set(chain)
eq(C.NextStep().item, 1, "the starter item is a separate secure offer")
G.questWindow(12, "detail")
C.Run()
eq(G.questLog[12], true, "accepting is separate from using the starter")
G.bag[1] = nil
eq(#ns.Shortages(), 0, "an accepted starter is not bought again")
eq(ns.KeptAside(1), 0, "an accepted starter is no longer reserved")
G.bag[1] = 1
eq(ns.Free(1), 1, "a spare starter is free after acceptance")
G.questLog[12], G.questDone[12] = nil, true
G.fire("QUEST_TURNED_IN", 12, 0, 0)
eq(ns.Deliveries.List()[1].done, 1, "the once-only flag does not hide a matching manual turn-in event")
ns.Deliveries.Set(chain)
eq(#ns.Shortages(), 0, "a finished once-only quest never buys a second starter")
ns.Exchanges.Add({ id = "q13", by = { quest = 13, starter = 1 }, takes = { { { key = "i1", qty = 1 } } } })
G.questLog[13] = true
eq(ns.KeptAside(1), 0, "a manually accepted quest does not reserve a consumed starter either")

local S = assert(loadfile("tests/Game/Scenarios.lua"))(G)
C = S.bought()
ns = G.ns
ns.Exchanges.Add({ id = "q20", by = { quest = 20 }, takes = { { { key = "i5", qty = 98 } } } })
G.questLog[20] = true
S.arrive(5)
G.has(S.text(), "Post 2 of 100 Item5")
C.Run()
eq(G.bag[5], 98, "the Auction House keeps every reserved copy in the bags")

boot()
G.learn()
ns.Exchanges.Add({ id = "q20", by = { quest = 20 }, takes = { { { key = "i5", qty = 3 } } } })
G.questLog[20], G.bag[5], G.sells, G.goods = true, 5, 25, {}
ns.char.paid[5], G.scan["5"], G.market[5] = 100, 20, { { 20, 50 } }
ns.db.vendor[5] = { price = 100, stock = 0, who = "Vendor", at = G.clock }
C.MakePlan()
G.fire("MERCHANT_SHOW")
eq(C.NextStep().phase == "sell", false, "a vendor does not take a stack that would cross the reserve")
C.Run()
eq(#G.vendored, 0, "an ordinary main-button click keeps the reserved stack intact")
G.questLog[20] = false
G.fire("QUEST_LOG_UPDATE")
eq(C.NextStep().phase, "sell", "abandoning the quest makes the stack eligible for sale")
C.Run()
eq(#G.vendored, 1, "the merchant sale happens on the button")

bootQuest(1)
ns.db.vendor[1] = { price = 100 }
deliver("q10", { [1] = { qty = 1, unit = 100, source = "vendor" } })
ns.Planner.Shortages = function() return { { id = 1, qty = 3, unit = 100, limit = 110, source = "ah" } } end
G.goods = { { id = 1, price = 100, stock = 3 } }
G.fire("MERCHANT_SHOW")
eq(G.bag[1], nil, "an auction shortage cannot buy a delivery's goods automatically at a vendor")
G.has(ns.Merchant.Step().text, "Buy 1 Item1")
C.Run()
eq(G.bag[1], 1, "one click covers only the delivery quantity at its own limit")
G.bag[1] = nil
eq(ns.Deliveries.Shortages()[1], nil, "vendor receipts also use the delivery purchase allowance")

-- A line of Item7, made from three Item1, which can all be bought and sold.
local function product(key, source)
  local P = ns.Planner
  local line = P.NewLine({ key = key, recipe = 7, gives = P.Balances(7, 1) },
    { { id = 1, qty = 3, unit = 100, source = source } }, 300, { price = 1000, usual = 1000 })
  P.Grow(line, 1, { loss = 0, cost = 300, spend = 300, profit = 700 })
  G.scan["1"], G.market[1], G.market[7] = 100, { { 100, 50 } }, { { 1000, 50 } }
  return line
end

do
  bootQuest(1)
  ns.db.vendor[1] = { price = 100 }
  deliver("q10", { [1] = { qty = 1, unit = 100, source = "vendor" } })
  table.insert(ns.Lines(), product("r7", "ah"))
  G.fire("AUCTION_HOUSE_SHOW")
  local shops, auction = ns.ToBuy()
  eq(shops[1].delivery, 1, "the delivery still has its own vendor order")
  eq(#auction, 0, "the plan does not offer a competing auction order")
  eq(#ns.Auction.ChecksSoon(), 1, "only the product is on the price-check list")
  eq(ns.Auction.BuyStep(), nil, "there is no auction purchase while the delivery lacks the item")
  G.add(1, 1)
  shops, auction = ns.ToBuy()
  eq(#shops, 0, "the held copy covers the delivery")
  eq(auction[1].qty, 3, "the plan can buy once the delivery has its copy")
  eq(ns.Auction.ChecksSoon()[2], 1, "price checks can now prepare the plan order")
  ns.Auction.BuyStep()
  G.results(7)
  ns.Auction.BuyStep()
  G.results(1)
  local step = ns.Auction.BuyStep()
  G.has(step.text, "Buy 3 Item1")
  step.run()
  G.fire("COMMODITY_PRICE_UPDATED", 100, 300)
  G.has(ns.Auction.PurchaseStep().text, "Confirm 3 Item1")
  G.add(1, -1)
  eq(ns.Auction.PurchaseStep(), nil, "losing the delivery copy stops confirmation of the plan order")
end

do
  bootQuest(5)
  G.questLog[10] = true
  ns.db.vendor[1] = { price = 100 }
  ns.char.plan = ns.char.plan or ns.Planner.NewPlan()
  for key, source in pairs({ r7 = "ah", r8 = "vendor" }) do
    ns.char.plan.lines = { product(key, source) }
    eq(ns.KeptAside(1), 5, "the quest accepted by the player keeps what it needs aside")
    local shops, auction = ns.ToBuy()
    eq(#shops + #auction, 1, "a quest the player accepted himself does not stop the plan's own purchases: " .. source)
  end
end

bootQuest(3)
quest(11, 2)
deliver("q10", { [1] = { qty = 2, unit = 100, source = "ah" } })
G.bag[1], G.questLog[11] = 3, true
eq(#ns.Shortages(), 0, "an unrelated accepted quest cannot authorize another purchase")
eq(ns.KeptAside(1), 5, "the unrelated quest still reserves its own goods")
G.bag[1] = 1
eq(#ns.Shortages(), 1, "the approved delivery can still buy its own shortfall")
ns.Sources.Price = function() end
eq(#ns.Shortages(), 0, "no purchase when the current price is unknown")
G.has(ns.Delivery.Refused().text, "No price for Item1")

local function craftDelivery(owner)
  boot()
  G.learn()
  quest(10, 1)
  G.bag[2] = 1
  local recipe = assert(ns.char.recipes[77])
  recipe.takes, recipe.gives = { ns.Planner.Balances(2, 1) }, ns.Planner.Balances(1, 1)
  assert(ns.Deliveries.Set({ steps = { { id = "q10", alt = 1, runs = 1 } }, buys = {},
    makes = { [1] = { recipe = 77, qty = 1, unit = 10, units = { { id = 2, qty = 1, unit = 10, source = "vendor" } } } } }, owner))
  return assert(ns.Deliveries.CraftParts()[1])
end

do
  local part = craftDelivery({ round = 100 })
  eq(part.delivery, true, "new crafts are marked for the delivery")
  local char = ns.char
  char.form, part.delivery = char.form - 1, nil -- saved before the line had a delivery mark
  reload(1)
  part = assert(ns.Deliveries.CraftParts()[1])
  eq(part.delivery, true, "reload marks existing delivery crafts")
  C.ClearPlan()
  eq(#ns.Lines(), 0, "clearing the sale plan keeps the delivery separate")
  eq(ns.Deliveries.CraftParts()[1], part, "clearing a plan keeps the delivery's own line")
  local sale = ns.LineFor(part, 10)
  eq(sale.delivery, nil, "a sale line does not inherit the delivery mark")
end

do
  local part = craftDelivery({ round = 100 })
  G.profession = "Leatherworking"
  C_TradeSkillUI.CraftRecipe = function(id, n)
    eq(n, 1, "only one delivery cast can be in flight")
    G.fire("UNIT_SPELLCAST_START", "player", "g", id)
  end
  C.Run()
  ns.Deliveries.Skip({ pass = "round" })
  local sale = ns.Planner.NewLine(part, part.inputs, 10, { price = 100 })
  ns.Planner.Grow(sale, 1)
  table.insert(ns.Lines(), sale)
  local replacement = { round = 100 }
  quest(11, 1)
  assert(ns.Deliveries.Set({ steps = { { id = "q11", alt = 1, runs = 1 } }, buys = {},
    makes = { [1] = { recipe = part.recipe, qty = 1, unit = 10, units = part.inputs } } }, replacement))
  local newPart = assert(ns.Deliveries.CraftParts()[1])
  G.bag[2], ns.char.paid[2] = 0, 12
  G.add(1, 1)
  G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", part.recipe)
  eq(ns.Bags(1), 1, "the late craft made one item")
  eq(ns.char.paid[1], 12, "its material cost was counted")
  local crafted = 0
  for _, e in ipairs(ns.char.log) do if e.kind == "crafted" then crafted = crafted + e.qty end end
  eq(crafted, 1, "the late craft is logged once")
  eq(sale.toPost, 0, "the sale did not make it")
  eq(newPart.runs, 1, "the new chain did not use a craft allowance")
  eq(replacement.begun, nil, "the new chain did not begin from an obsolete cast")
end

craftDelivery()
G.profession = "Leatherworking"
G.has(C.NextStep().text, "Craft 1 Item1")
G.cooldown = 120
local shown = C.NextStep()
eq(shown.phase == "craft" and shown.run ~= nil, false, "a shared cooldown blocks a saved delivery craft")
eq(ns.Deliveries.Next().refused, "On cooldown", "the delivery is refused with its reason")
G.cooldown = nil
eq(#ns.Deliveries.CraftParts(), 0, "cooldown disappearing does not reopen the delivery before a scan")
ns.Deliveries.Scanned()
G.has(C.NextStep().text, "Craft 1 Item1")

craftDelivery({ line = "delivery" })
do -- the resale it is for
  local resale = ns.Planner.NewLine({ key = "delivery", output = 5, yield = 1, exchange = { costs = {} } }, {}, 0, { price = 100 })
  ns.Planner.Grow(resale, 1)
  table.insert(C.Lines(), resale)
end
G.profession = "Leatherworking"
G.sells, G.goods = 25, {}
ns.char.paid[2], G.scan["2"], G.market[2] = 100, 20, { { 20, 50 } }
ns.db.vendor[2] = { price = 100, stock = 0, who = "Vendor", at = G.clock }
eq(ns.PostingStock(2), 0, "a saved craft keeps its bought reagent aside")
do
  local ready = ns.Exchanges.Ready
  ns.Exchanges.Ready = function() return false end
  eq(#ns.Deliveries.CraftParts(), 0, "no craft is offered while the exchange facts are missing")
  eq(ns.PostingStock(2), 0, "the reagent stays aside while the exchange facts are missing")
  ns.Exchanges.Ready = ready
end
G.cooldown = 120
C.NextStep()
eq(ns.Deliveries.Next().refused, "On cooldown")
eq(ns.PostingStock(2), 0, "a refused craft still keeps its bought reagent aside")
G.fire("MERCHANT_SHOW")
eq(ns.Merchant.SellStep(), nil, "the merchant cannot offer the refused craft's reagent")
G.fire("MERCHANT_CLOSED")
G.profession, G.cooldown = "Leatherworking", nil
ns.Deliveries.Scanned()
G.has(C.NextStep().text, "Craft 1 Item1")
eq(ns.Deliveries.CraftStock(2), 1, "the reopened craft can use the same reagent")
ns.Deliveries.Skip({ line = { key = "delivery" } })
eq(ns.PostingStock(2), 1, "skipping releases the reagent")
G.fire("MERCHANT_SHOW")
G.has(ns.Merchant.SellStep().text, "Sell 1 Item2")

local part = craftDelivery()
local P = ns.Planner
local sale = P.NewLine(ns.char.recipes[77], part.inputs, 10, { price = 100 })
P.Grow(sale, 1)
table.insert(C.Lines(), sale)
G.bag[1] = 1
ns.Deliveries.SizeCrafts()
eq(part.left, 0, "held output already covers the delivery")
G.add(1, 1)
G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77)
eq(part.runs, 1, "a manual surplus craft does not consume delivery allowance")
eq(sale.toPost, 1, "the manual surplus counts toward the sale instead")

part = craftDelivery()
-- Approval can include both ways of getting an item. Once only the crafted share is needed, do not buy a second copy.
local boughtAndMade = { steps = { { id = "q10", alt = 1, runs = 1 } }, buys = { [1] = { qty = 1, unit = 100, source = "ah" } },
  makes = { [1] = { recipe = part.recipe, qty = 1, unit = 10, units = part.inputs } } }
G.scan["1"], G.market[1] = 100, { { 100, 50 } }
assert(ns.Deliveries.Set(boughtAndMade))
eq(ns.Shortages()[1], nil, "the approved craft covers the direct payment without a duplicate buy")

part = craftDelivery()
G.add(1, 1)
G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77)
eq(part.runs, 0, "a manual craft still counts when the delivery needed the output")

for _, craft in ipairs({ 0, 2 }) do -- what a second of crafting counts for when a plan is chosen
  craftDelivery()
  G.cast = 3000
  C.Profile = function() return { craft = craft, clean = 0 } end
  local withCraft = ns.Time.Left()
  G.bag[1] = 1
  ns.Deliveries.SizeCrafts()
  eq(withCraft - ns.Time.Left(), 3, "the time left has the real cast time in every profile, only while the output is needed")
end

boot()
G.learn()
ns.Exchanges.Add({ id = "q10", by = { quest = 10 },
  takes = { { { key = "i3", qty = 1 } } }, gives = { { key = "c9", qty = 1 } } })
ns.char.recipes[77].tools = { "Item9" }
C_CurrencyInfo.GetCurrencyInfo = function() return { quantity = 0, maxQuantity = 0 } end
ns.Exchanges.Seconds = function() return 10 end
ns.VendorItem = function(name) if name == "Item9" then return 9 end end
ns.db.vendor[1], ns.db.vendor[2], ns.db.vendor[3] = { price = 2 }, { price = 2 }, { price = 50 }
eq(#ns.Sources.Recipes()[3], 1, "the ordinary planner can consider a recipe with a vendor-buyable tool")
local function craftQuote() return assert(ns.Exchanges.Quote(0)({ { key = "c9", qty = 1 } })) end
local quote = craftQuote()
eq(quote.makes[3], nil, "the delivery quote cannot use a recipe whose tool is missing")
eq(quote.buys[3].source, "vendor", "buy the output instead")
G.bag[9] = 1
eq(craftQuote().makes[3].recipe, 77, "the same recipe is eligible once its tool is held")

do -- goods sold one by one, for a delivery: the game's own window asks for the second click
  local function open(listings, gold)
    boot()
    ns.Exchanges.Add({ id = "q10", by = { quest = 10 }, takes = { { { key = "i8", qty = 2 } } } })
    G.items[8], G.scan["8"], G.market[8], G.gold = true, 100, listings, gold or 100000
    AuctionHouseFrame.StartItemBuyout = function(_, auction, copper) G.buyout = { auction, copper } end
    G.buyout = nil
    deliver("q10", { [8] = { qty = 2, unit = 100, source = "ah" } })
    G.fire("AUCTION_HOUSE_SHOW")
    for _ = 1, 3 do C.NextStep() G.results(8) end
    return C.NextStep()
  end
  local step = open({ { 90, 1, true }, { 100, 1 }, { 110, 1 }, { 111, 1 } })
  G.has(step.text, "Buy 1 Item8, 100c")
  step.run()
  eq(G.buyout[1], 802, "the cheapest that is not our own")
  eq(G.buyout[2], 100, "at the price that was shown")
  eq(G.bid, nil, "nothing is paid before the game's own window is accepted")
  C_AuctionHouse.PlaceBid(802, 100)
  eq(C.NextStep().run, nil, "no second purchase while the first has no answer")
  G.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 802)
  eq(ns.char.mail[8], 1, "the first is on its way")
  eq(ns.char.deliveryBuys[8].qty, 1, "and one is still allowed")
  eq(ns.db.single[8], nil, "a delivery does not mark its goods as impossible to buy")
  step = open({ { 90, 2, true }, { 100, 3 } }) -- the game shows equal listings as one, with how many there are
  G.has(step.text, "Buy 1 Item8, 100c")
  step.run()
  eq(G.buyout[1], 802, "one of several at the same price") eq(G.buyout[2], 100, "at the price of one")
  step = open({ { 111, 1 } })
  eq(step.run, nil, "nothing above the limit is offered")
  eq(G.buyout, nil, "nor bought")
  step = open({ { 100, 1 } }, 99)
  eq(step.run, nil, "nor without the gold")
end

do -- a round of writs: bought together, handed in one after the other
  local function writs(coins, wage, budget, done, secondCoins)
    boot()
    if done then G.questDone[done] = true end
    ns.Exchanges.Ready, ns.Exchanges.Missing = function() return true end, function() end
    local town = { name = "Auctioneer", continent = 1, at = { x = 0, y = 0 }, map = 1, x = 0, y = 0 }
    local near = { Auctioneer = town }
    for i, quest in ipairs({ 31, 32 }) do
      near["c" .. quest] = { name = "Client " .. i, continent = 1, at = { x = 1000, y = i * 30 }, map = 1, x = 0.1, y = 0.1 }
      ns.Exchanges.Add({ id = "q" .. quest, by = { quest = quest, starter = quest }, limits = { once = true }, place = "c" .. quest,
        takes = { { { key = "i" .. quest, qty = 1 }, { key = "i8", qty = 1 } } },
        gives = { { key = "g", qty = quest == 32 and secondCoins or coins } } })
      G.scan[tostring(quest)] = 100
    end
    G.scan["8"] = 100
    ns.Nearest = function(id) return near[id] end
    ns.Sources.Price = function(id) if G.scan[tostring(id)] then return { now = 100, low = 100, median = 100, days = 9, listed = 9 } end end
    local earn, have = ns.Exchanges.Quote(0, ns.Incoming, C.Profile())
    return ns.Deliveries.Round(ns.Exchanges.Jobs(earn, have), earn, have, wage or 0, budget or 100000)
  end
  eq(writs(150), nil, "not for less than the goods cost")
  eq(writs(42000, 1e6), nil, "not when the plan earns more")
  eq(writs(42000, 0, 199), nil, "not without the gold for one")
  eq(#writs(42000, 0, 250).steps, 1, "one when the gold pays for one")
  local rest = writs(42000, 0, nil, 31).steps
  eq(#rest, 1, "a quest that was done is left out")
  eq(rest[1].id, "q32", "the other one stays")
  local chain = writs(42000, nil, nil, nil, 32000)
  eq(#chain.steps, 2, "both quests in one round")
  eq(chain.buys[8].qty, 2, "one order for what both need")
  do
    local T, town, one, two = ns.Time, ns.Nearest("Auctioneer"), ns.Nearest("c31"), ns.Nearest("c32")
    eq(math.floor(chain.seconds + 0.5), math.floor(2 * T.Pace("delivery") + 3 * (T.Pace("ah") + T.Pace("collect")) + T.Way(town, one) + T.Way(one, two) + T.Way(two, town) + 0.5),
      "each way once, and three orders, as both quests share one")
  end
  ns.Deliveries.Set(chain, { round = chain.gain })
  eq(#ns.Deliveries.Shortages(), 3, "all is bought before the trip")
  ns.Deliveries.Adopted({})
  eq(ns.Deliveries.Active(), true, "a new plan keeps the round")
  ns.Time.Left = function() return 1 end
  local plan = { spend = 1, profit = 100, time = 3600 }
  eq(ns.Time.PerHour(plan), 73700, "the rate starts with both quests")
  ns.Deliveries.Without(31, "Costs too much now")
  eq(ns.Deliveries.Next().id, "q32", "the round goes on without the quest whose writ is gone")
  eq(ns.KeptAside(8), 1, "and needs one less")
  eq(ns.Time.PerHour(plan), 31900, "the rate keeps only the second quest's gain")
  ns.Deliveries.Refuse(ns.Deliveries.Next(), "Refused")
  eq(ns.Deliveries.Active(), false, "the last one ends it")
  eq(ns.Time.PerHour(plan), 100, "no quest gain after both have been dropped")
  chain = writs(42000, nil, nil, nil, 32000)
  ns.Deliveries.Set(chain, { round = chain.gain })
  local first = ns.Deliveries.Next()
  local id, other = ns.Deliveries.Quest(first), first.id == "q31" and "q32" or "q31"
  G.questLog[id] = true
  G.fire("QUEST_ACCEPTED", id)
  G.questLog[id] = nil
  G.fire("QUEST_REMOVED", id, false)
  G.second()
  eq(ns.Deliveries.Active(), true, "an abandoned quest does not end its round")
  eq(ns.Deliveries.Next().id, other, "the round goes on with the other one")
  chain = writs(42000) -- starts a new game, so before ns is read
  ns.Deliveries.Set(chain, { round = chain.gain })
  ns.Deliveries.Finish((ns.Deliveries.Next()))
  eq(ns.Deliveries.RoundGain(), chain.gain, "turning in one quest does not remove its planned gain")
  ns.Deliveries.Skip(ns.Deliveries.SkipItem())
  eq(ns.Deliveries.Active(), false, "the player can skip it")
  eq(ns.Deliveries.RoundGain(), 41800, "skipping the rest keeps only the gain already earned")
  ns.Deliveries.Adopted({})
  eq(ns.Deliveries.RoundGain(), 0, "the next plan does not")
  G.bag[284586] = 1
  eq(ns.Delivery.Step().item, 284586, "the button opens a pouch")
  G.bag[284586] = nil
  eq(ns.Delivery.Step(), nil, "once")
  local open, level = boot, 39
  boot = function() open() UnitLevel = function() return level end C_Map.GetMapLevels = function() return 55, 60 end end
  eq(writs(42000), nil, "no trip into a zone above our level")
  level = 55
  eq(#writs(42000).steps, 2, "but into one of our level")
  boot = open
end

do -- one writ from the plan to the open pouch, each step by the main button
  boot()
  ns.Exchanges.Ready, ns.Exchanges.Missing = function() return true end, function() end
  local function place(name, x) return { name = name, continent = 1, at = { x = x, y = 0 }, map = 1, x = x / 1e4, y = 0, folk = {} } end
  local near = { Auctioneer = place("Auctioneer", 0), Mailbox = place("Mailbox", 10), c31 = place("Client", 1000) }
  ns.Nearest = function(id) return near[id] end
  ns.Exchanges.Add({ id = "q31", by = { quest = 31, starter = 31 }, limits = { once = true }, place = "c31",
    takes = { { { key = "i31", qty = 1 }, { key = "i8", qty = 1 } } }, gives = { { key = "g", qty = 42000 } } })
  G.items[31], G.items[8] = true, true
  G.scan["31"], G.scan["8"], G.market[31], G.market[8], G.gold = 100, 200, { { 100, 1 } }, { { 200, 1 } }, 100000
  G.lastScan()
  C.MakePlan()
  G.frameEnds(6)
  eq(ns.Deliveries.RoundGain(), 41700, "the plan has the writ, with what its goods cost taken off")
  AuctionHouseFrame.StartItemBuyout = function(_, auction, copper)
    C_AuctionHouse.PlaceBid(auction, copper)
    G.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", auction)
  end
  G.fire("AUCTION_HOUSE_SHOW")
  G.frameEnds(6)
  for _ = 1, 8 do
    local s = C.NextStep()
    if s.text:find("^Buy") and s.run then s.run() else G.results(31) G.results(8) end
  end
  eq(ns.char.mail[31], 1, "the writ is bought") eq(ns.char.mail[8], 1, "and what it asks for")
  G.fire("AUCTION_HOUSE_CLOSED")
  ns.char.mail[31], ns.char.mail[8], G.bag[31], G.bag[8] = nil, nil, 1, 1
  G.fire("BAG_UPDATE_DELAYED")
  eq(C.NextStep().item, 31, "the writ starts the quest")
  G.questWindow(31, "detail") G.has(C.NextStep().text, "Accept") C.Run()
  G.questPanel = nil
  G.has(C.NextStep().text, "Client")
  G.questItems = { { 31, 1 }, { 8, 1 } }
  G.questWindow(31, "progress", 0) C.Run() C.Run()
  G.bag[31], G.bag[8], G.bag[284586], G.questPanel = nil, nil, 1, nil
  G.fire("BAG_UPDATE_DELAYED")
  eq(ns.char.deliveryEnd, "done", "handed in")
  eq(C.NextStep().item, 284586, "then the pouch is opened")
end

do -- a round is chosen again with the gold of today, until work for it begins
  boot()
  ns.Exchanges.Ready, ns.Exchanges.Missing = function() return true end, function() end
  local function place(name, x) return { name = name, continent = 1, at = { x = x, y = 0 }, map = 1, x = x / 1e4, y = 0, folk = {} } end
  local near = { Auctioneer = place("Auctioneer", 0), Mailbox = place("Mailbox", 10), client = place("Client", 1000) }
  ns.Nearest = function(id) return near[id] end
  for quest = 31, 33 do
    ns.Exchanges.Add({ id = "q" .. quest, by = { quest = quest, starter = quest }, limits = { once = true }, place = "client",
      takes = { { { key = "i" .. quest, qty = 1 } } }, gives = { { key = "g", qty = 42000 } } })
    G.items[quest], G.scan[tostring(quest)], G.market[quest] = true, 300, { { 300, 1 } }
  end
  G.lastScan()
  local function planned(gold)
    G.gold = gold
    C.MakePlan()
    G.frameEnds(6)
    local n = 0
    for _, s in ipairs(ns.Deliveries.List()) do if ns.Deliveries.Remaining(s) > 0 then n = n + 1 end end
    return n
  end
  eq(planned(400), 1, "one for the gold we have, more than the half that goods may use")
  eq(ns.Deliveries.HoldsPlan(), false, "only chosen, so it holds no plan")
  local plan = ns.char.plan
  for _ = 1, 5 do G.second() G.fire("BAG_UPDATE_DELAYED") C.Continue() G.frameEnds(6) end
  eq(ns.char.plan, plan, "nor is it planned again and again while nothing changes")
  eq(planned(700), 2, "goods have sold: the same trip takes two")
  eq(planned(1100), 3, "and then all")
  eq(planned(400), 1, "or fewer when the gold went elsewhere")
  ns.Deliveries.Began()
  eq(planned(1100), 1, "a round that was begun stays")
  eq(ns.Deliveries.HoldsPlan(), true, "and holds the plan")
  ns.char.limit = 300
  eq(C.RoundExtra(), 0, "nothing on top of the limit the player set")
end
