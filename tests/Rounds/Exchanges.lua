local G = ...
local eq = G.eq

local function round(cost, action, held, contest)
  G.new()
  local cache, points, orders = nil, held or 0, 0
  local quest = { questID = 10, key = "questID", g = { { objectiveID = 1, cost = { { "i", 1, 1 } } } } }
  local sale = { itemID = 5, cost = { { "c", 9, 2 } }, parent = { npcID = 27 } }
  ATTC = {
    AddEventHandlerOnce = function(_, fn) cache = fn end,
    GetRawFieldContainer = function(field)
      if field == "questID" then return { [10] = { quest } } end
      if field == "currencyIDAsCost" then return { [9] = { sale } } end
    end,
  }
  local nothing = function() end
  GetLibQuestieDB = function() return {
    Support = { Get = function() return { private = { areaIdToUiMapIdOverride = "return {}", areaIdToUiMapId = "return {}" } } end },
    Enum = { raceMaskById = {} },
    Quest = { requiredRaces = nothing, requiredClasses = nothing, startedBy = nothing, preQuestSingle = nothing,
      preQuestGroup = nothing, questFlags = nothing, reputationReward = nothing, requiredMinRep = nothing,
      requiredLevel = function() return 1 end,
      specialFlags = function() return 1 end, name = function() return "Delivery" end, finishedBy = function() return { { 27 } } end },
  } end
  C_QuestLog.GetQuestRewardCurrencies = function() return { { currencyID = 9, totalRewardAmount = 2 } } end
  HaveQuestRewardData = function() return true end
  GetQuestLogRewardMoney = function() return 0 end
  C_CurrencyInfo.GetCurrencyInfo = function() return { name = "Token", quantity = points, maxQuantity = 0 } end
  local buy = BuyMerchantItem
  BuyMerchantItem = function(slot, n)
    local offer = G.goods[slot]
    if offer.extended then orders, points = orders + 1, points - cost end
    buy(slot, n)
  end
  local C = G.login(action == "skip")
  local ns = G.ns
  local vendor = { name = "Trader Bob", continent = 1, at = { x = 0, y = 0 }, map = 1, x = 0, y = 0 }
  ns.Nearest = function() return vendor end
  ns.AtStopNPC = function(near) return near == vendor end
  cache()
  G.retry()
  eq(ns.Exchanges.Missing(), nil, "both exchange addons are present")
  eq(ns.Exchanges.Ready(), true, "the exchange facts are ready")
  G.bag[1], G.scan["5"], G.items[5] = 1, 1000, true
  if contest then
    local offer = { recipe = 6, costs = { { key = "c9", qty = 2 } }, cost = 0, seconds = 0 }
    ns.Worthwhile.Options = function(_, _, _, earn, have)
      return { { offer = offer, learn = assert(ns.Planner.PriceWay(offer, have, earn)) } }
    end
    ns.Planner.Learn = function(_, options)
      local learn = options[1].learn
      learn.worth, learn.benefit = contest == "lesson wins" and 2000 or 100, 10000
      return { learn }
    end
  end
  local plan, calls = ns.Planner.Plan, 0
  ns.Planner.Plan = function(...)
    calls = calls + 1
    return plan(...)
  end
  C.MakePlan(true)
  for _ = 1, 4 do G.frameEnds() end
  eq(calls, contest and held and held > 0 and 2 or 1, "only a contested held balance triggers a second plan")
  if action == "count" then
    if contest and held > 0 then
      local lessonWins = contest == "lesson wins"
      eq(ns.Line(5).exchange.chain ~= nil, lessonWins, "allocate by net benefit, not gross benefit")
      eq(ns.char.learn[1].chain ~= nil, not lessonWins, "only one use gets the held tokens")
      if not lessonWins then
        points = 4
        ns.Worthwhile.Refresh()
        for _ = 1, 4 do G.frameEnds() end
        eq(ns.char.learn[1].chain, nil, "the next lesson score uses the new balance")
      end
    end
    return
  end
  eq(ns.Line(5) and ns.Line(5).left, 1, "the reward makes a resale worthwhile")
  eq(C.NextStep().phase, "delivery", "the chosen resale leads to its quest first")
  eq(ns.Deliveries.Rows()[1].name, "Delivery at Trader Bob", "the row names the source")
  eq(ns.Deliveries.Rows()[1].note, "1 Item1", "the row shows the known cost")
  eq(ns.KeptAside(1), 1, "the turn-in is kept out of the posting stock")
  if action == "skip" then
    OneButtonGoldFrame:Show()
    local skip = OneButtonGoldFrame.skip
    eq(skip.enabled, true, "the delivery's owner can be skipped")
    skip.scripts.OnClick(skip, "LeftButton")
    eq(ns.Deliveries.Active(), false, "skipping releases the chain")
    eq(ns.KeptAside(1), 0, "skipping releases its inputs")
    eq(ns.Line(5), nil, "the existing skip action drops its resale")
    return
  end
  G.questLog[10] = true
  G.questWindow(10, "progress", 0)
  G.onTurn = function() G.bag[1], points = nil, points + 2 end
  C.Run()
  eq(G.turns, 1, "one confirmed turn-in")
  local entry = ns.char.log[#ns.char.log]
  eq(entry.kind, "delivered", "the completed delivery is logged")
  eq(entry.why, "2 Token", "the log shows what it paid")
  eq(ns.KeptAside(1), 0, "the confirmation releases the goods")
  G.second()
  G.goods = { { id = 5, price = 0, stock = 1, extended = true, costs = { { 9, cost, "Token" } } } }
  G.fire("MERCHANT_SHOW")
  eq(orders, 0, "opening the shop does not spend currency")
  if cost ~= 2 then
    eq(ns.Line(5).left, 0, "a different live cost closes the resale")
    eq(orders, 0, "no order at a different price")
    ns.Deliveries.Scanned()
    eq(ns.Deliveries.Active(), false, "the new scan releases the refused resale for replanning")
    return
  end
  G.has(C.NextStep().text, "2 Token")
  if action == "no answer" then
    G.slow = true
    C.Run()
    C.Run()
    eq(orders, 1, "the awaiting purchase cannot be clicked again")
    G.clock = G.clock + ns.ANSWER
    G.second()
    eq(ns.Deliveries.Next().done, 0, "a click without the item cannot finish the step")
    G.has(ns.Deliveries.Next().refused, "did not confirm")
    return
  end
  C.Run()
  eq(orders, 1, "only the explicit click spends the currency")
  eq(points, 0, "the tokens were spent once")
  eq(ns.Line(5).toPost, 1, "the confirmed purchase is ready to post")
end

round(2)
round(3)
round(2, "skip")
round(2, "no answer")
round(2, "count", 2)
round(2, "count", 0, true)
round(2, "count", 2, true)
round(2, "count", 2, "lesson wins")
