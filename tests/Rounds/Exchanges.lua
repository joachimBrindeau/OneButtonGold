local G = ...
local eq = G.eq

local function round(cost, action, held, contest)
  G.new()
  local cache, points, orders = nil, held or 0, 0
  local localized = action == "localized"
  local title, input, token, faction = "Delivery", "Item1", "Token", "Faction"
  if localized then
    title, input, token, faction = "Fracht für die Küste", "Ballentuch", "Hafenmarke", "Küstenwache"
    GetLocale = function() return "deDE" end
    GetTitleText = function() return title end
    C_QuestLog.GetTitleForQuestID = GetTitleText
    local name = C_Item.GetItemNameByID
    C_Item.GetItemNameByID = function(id) return id == 1 and input or id == 5 and "Seemannsmesser" or name(id) end
    C_Reputation.GetFactionDataByID = function(id) if id == 7 then return { name = faction, currentStanding = 300 } end end
    ACCEPT, CONTINUE, COMPLETE_QUEST = "Annehmen", "Weiter", "Quest abschließen"
    UnitName = function() return "Händlerin" end
  end
  local quest = { questID = 10, key = "questID", g = { { objectiveID = 1, cost = { { "i", 1, 1 } } } } }
  if localized then quest.minReputation = { 7, 300 } end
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
      specialFlags = function() return 1 end, name = function() return title end, finishedBy = function() return { { 27 } } end },
  } end
  C_QuestLog.GetQuestRewardCurrencies = function() return { { currencyID = 9, totalRewardAmount = 2 } } end
  HaveQuestRewardData = function() return true end
  GetQuestLogRewardMoney = function() return 20 end
  C_CurrencyInfo.GetCurrencyInfo = function() return { name = token, quantity = points, maxQuantity = 0 } end
  local buy = BuyMerchantItem
  BuyMerchantItem = function(slot, n)
    local offer = G.goods[slot]
    if offer.extended then
      orders = orders + 1
      if action == "no payment" then return end
      points = points - cost
    end
    buy(slot, n)
  end
  local C = G.login(action == "skip")
  local ns = G.ns
  local vendor = { name = UnitName("npc"), continent = 1, at = { x = 0, y = 0 }, map = 1, x = 0, y = 0 }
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
  if action == "poor" then ns.char.rounds = { n = 5, wage = 100000, at = G.clock } end
  C.MakePlan(action ~= "poor" or nil)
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
  eq(ns.Deliveries.Rows()[1].name, title .. " at " .. vendor.name, "the row names the source")
  eq(ns.Deliveries.Rows()[1].note, "1 " .. input, "the row shows the known cost")
  eq(ns.KeptAside(1), 1, "the turn-in is kept out of the posting stock")
  if action == "replace" then
    G.questLog[10] = true
    ns.Sources.Opportunities = function() return {}, {} end
    C.MakePlan()
    for _ = 1, 4 do G.frameEnds() end
    eq(ns.Line(5), nil, "the replacement plan no longer has the resale")
    eq(ns.Deliveries.Active(), false, "adopting the plan retires the orphaned resale")
    eq(ns.KeptAside(1), 1, "the accepted quest still keeps its goods")
    return
  end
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
  if localized then
    G.has(ns.Sources.CostText(0, { { key = "f7", qty = 300 } }), faction)
    G.questWindow(10, "detail")
    eq(C.NextStep().text, ACCEPT .. " " .. title, "the button uses the localized accept caption")
    C.Run()
    eq(G.questLog[10], true, "acceptance uses the open quest ID")
  end
  G.questLog[10] = true
  G.questItems = { { 1, 1 } }
  G.questWindow(10, "progress", 0)
  if localized then
    eq(C.NextStep().text, CONTINUE .. " " .. title, "the progress caption is localized")
    G.questWindow(10, "reward", 0)
    eq(C.NextStep().text, COMPLETE_QUEST .. " " .. title, "the reward caption is localized")
    G.refusal = "Kein Platz im Inventar"
    C.Run()
    G.second()
    eq(C.NextStep().text, G.refusal, "the refusal is shown verbatim")
    eq(G.turns, 0, "the refusal did not complete the quest")
    G.refusal = nil
    ns.Deliveries.Scanned()
    G.questWindow(10, "progress", 0)
  end
  G.onTurn = function() G.bag[1], points, G.questPaid = nil, points + 2, 50 end
  C.Run()
  eq(G.turns, 1, "one confirmed turn-in")
  local entry = ns.char.log[#ns.char.log]
  eq(entry.kind, "delivered", "the completed delivery is logged")
  eq(entry.copper, 50, "the log stores event copper, not the quoted 20")
  eq(entry.why, nil, "unobserved reward amounts are not logged as receipts")
  eq(ns.KeptAside(1), 0, "the confirmation releases the goods")
  G.second()
  G.goods = { { id = 5, price = 0, stock = 1, extended = true, costs = { { 9, cost, token } } } }
  G.fire("MERCHANT_SHOW")
  eq(orders, 0, "opening the shop does not spend currency")
  if cost ~= 2 then
    eq(ns.Line(5).left, 0, "a different live cost closes the resale")
    eq(orders, 0, "no order at a different price")
    ns.Deliveries.Scanned()
    eq(ns.Deliveries.Active(), false, "the new scan releases the refused resale for replanning")
    return
  end
  G.has(C.NextStep().text, "2 " .. token)
  if localized then G.has(C.NextStep().text, C_Item.GetItemNameByID(5)) end
  if action == "no answer" or action == "no payment" then
    G.slow = true
    C.Run()
    C.Run()
    eq(orders, 1, "the awaiting purchase cannot be clicked again")
    if action == "no payment" then
      G.add(5, 1)
      eq(ns.Line(5).toPost, 0, "an unrelated arrival alone is not a purchase receipt")
    end
    G.clock = G.clock + ns.ANSWER
    G.second()
    eq(ns.Deliveries.Next().done, 0, "a click without the item cannot finish the step")
    if action == "no payment" then
      G.has(ns.Deliveries.Next().refused, "did not confirm")
    else
      eq(ns.Deliveries.Next().refused, nil, "payment without an item is not a definite refusal")
      G.has(C.NextStep().text, "not confirmed")
      ns.Deliveries.Scanned()
      C.Run()
      eq(orders, 1, "a scan cannot release an unconfirmed paid order")
      ns.Sources.Opportunities = function() return {}, {} end
      C.MakePlan()
      for _ = 1, 4 do G.frameEnds() end
      G.has(C.NextStep().text, "not confirmed")
      C.SkipStep(C.NextStep())
      eq(ns.Deliveries.Active(), false, "skip releases the unconfirmed order")
      eq(ns.char.merchantOrder, nil, "the retired owner's receipt lock still requires a skip")
    end
    return
  end
  C.Run()
  eq(orders, 1, "only the explicit click spends the currency")
  eq(points, 0, "the tokens were spent once")
  eq(ns.Line(5).toPost, 1, "the confirmed purchase is ready to post")
end

round(2)
round(2, "localized")
round(3)
round(2, "skip")
round(2, "poor")
round(2, "replace")
round(2, "no payment")
round(2, "no answer")
round(2, "count", 2)
round(2, "count", 0, true)
round(2, "count", 2, true)
round(2, "count", 2, "lesson wins")

do
  local C = G.start()
  local ns = G.ns
  local vendor = { name = UnitName("npc"), continent = 1, at = { x = 0, y = 0 }, map = 1, x = 0, y = 0 }
  ns.Nearest = function() return vendor end
  ns.AtStopNPC = function(near) return near == vendor end
  ns.Exchanges.Ready, ns.Exchanges.Missing = function() return true end, function() end
  ns.Exchanges.Add({ id = "v5:27", by = { vendor = { 27 }, item = 5 }, place = { 27 },
    takes = { { { key = "i9", qty = 2 } } }, gives = { { key = "i5", qty = 1 } } })
  G.bank[9], G.items[5], G.scan["5"] = 2, true, 1000
  G.goods = { { id = 5, price = 0, stock = 1, extended = true, costs = { { 9, 2 } } } }
  C.MakePlan(true)
  for _ = 1, 4 do G.frameEnds() end
  eq(ns.Line(5) and ns.Line(5).left, 1, "bank stock can fund the resale's own merchant price")
  eq(C.NextStep().text, "Get 2 Item9 from your bank", "the resale asks for its payment before visiting the seller")
  local payment = ns.Deliveries.Fetch(ns.Bags, ns.Bank)[1]
  eq(payment and payment.id, 9, "the resale's own purchase is a delivery fetch")
  eq(payment.qty, 2, "it fetches the whole price")
  G.fire("BANKFRAME_OPENED")
  eq(ns.Bags(9), 2, "the bank stop retrieves the payment")
  eq(ns.Bank(9), 0, "the payment left the bank")
  G.fire("BANKFRAME_CLOSED")
  G.fire("MERCHANT_SHOW")
  local step = C.NextStep()
  eq(step.text, "Buy Item5, 2 Item9", "the merchant opens checkout at the planned price")
  eq(type(step.run), "function", "the purchase needs an explicit click")
end

G.start()
local ns = G.ns
local near = {}
local lesson = { item = 50, recipe = 6, from = "vendor", cost = 100, worth = 100, stop = "v", place = near,
  costs = { { key = "c9", qty = 1 } } }
ns.Worthwhile.All = function() return { lesson } end
ns.AtStopNPC = function(place) return place == near end
ns.at.merchant = true
ns.Core.Budget = function() return 20 end
C_CurrencyInfo.GetCurrencyInfo = function() return { name = "Token", quantity = 1 } end
G.goods = { { id = 50, price = 100, stock = 1, extended = true, costs = { { 9, 1, "Token" } } } }
eq(ns.Lesson.Here(), nil, "a mixed-cost lesson cannot exceed the current lesson budget")
ns.Core.Budget = function() return 100 end
eq(ns.Lesson.Here().buys, nil, "the exact mixed offer needs a click even within budget")
lesson.place = nil
eq(ns.Lesson.Here(), nil, "a quoted lesson with no known seller location does not open")
lesson.place = near
lesson.baseCost, lesson.cost, lesson.chain = 100, 140, { gold = 40 }
ns.Deliveries.Earned = function() return true end
eq(type((ns.Lesson.Here() or {}).run), "function", "the completed earning chain does not count against checkout gold")
ns.Deliveries.Earned = function() return false end
lesson.chain.peak, lesson.title = 150, "Seller"
ns.Core.Budget = function() return 140 end
eq(ns.Lesson.Away(), nil, "a chain is not started without the gold its worst moment needs")
ns.Core.Budget = function() return 150 end
eq((ns.Lesson.Away() or {}).learnWay, lesson, "with that gold the chain can start")
ns.Core.Budget = function() return 100 end
lesson.baseCost, lesson.cost, lesson.chain, lesson.title = nil, 100, nil, nil
G.goods[1].price = 101
eq(ns.Lesson.Here(), nil, "the live gold part must agree with the quote")
G.goods[1].price, G.goods[1].costs[1][2] = 100, 2
eq(ns.Lesson.Here(), nil, "the live currency part must agree with the quote")
lesson.costs, lesson.chain = nil, { gold = 40 }
ns.Deliveries.Active = function() return true end
G.goods[1].price, G.goods[1].extended = 50, false
eq(ns.Lesson.Here(), nil, "a standing-only lesson cannot buy before its chain completes")

lesson.chain, lesson.costs = nil, { { key = "c9", qty = 1 } }
ns.Deliveries.Active = function() return false end
G.goods[1].extended, G.goods[1].price, G.goods[1].costs[1][2] = true, 100, 1
do
  local scan, close, refresh = ns.Merchant.ScanOffers, ns.Sources.Close, ns.Core.RefreshLessons
  local scans, closes, refreshes = 0, 0, 0
  ns.Merchant.ScanOffers = function() scans = scans + 1 return scan() end
  ns.Sources.Close = function(...) closes = closes + 1 return close(...) end
  ns.Core.RefreshLessons = function() refreshes = refreshes + 1 end
  G.goods[1].costs[1][2] = 3
  SetMerchantFilter(LE_LOOT_FILTER_ALL)
  G.fire("MERCHANT_UPDATE")
  eq(scans, 1, "the merchant update scans the still-listed offer")
  eq(refreshes, 1, "the new terms request a refresh")
  eq(ns.Lesson.Here(), nil, "the stale quote cannot buy at the new price")
  eq(ns.Lesson.Here(), nil, "the same stale quote still cannot buy")
  eq(scans, 1, "a second evaluation at unchanged terms does not rescan")
  eq(refreshes, 1, "unchanged terms do not request another refresh")
  eq(closes, 0, "neither evaluation closes the still-listed lesson")
  ns.Merchant.ScanOffers, ns.Sources.Close, ns.Core.RefreshLessons = scan, close, refresh
  G.goods[1].costs[1][2] = 1
end
G.goods[1].costCount = 2
local refused
local function offer(costs)
  return ns.Merchant.Exchange("learn", 50, 100, costs, near, nil, function(why) refused = why end)
end
eq(offer(lesson.costs), nil, "one readable row is not a two-row price")
eq(refused, nil, "an incomplete price is not a changed offer")
G.goods[1].costCount = nil
local available = offer(lesson.costs)
eq(type(available.run), "function", "the next update can reveal a complete offer")
local lessonPurchase = ns.Merchant.Lesson(50, 100)

local have = ns.Sources.Have
ns.Sources.Have = function(key, ...)
  if key == "c9" then eq(select("#", ...), 0, "checkout uses the current balance contract") return nil end
  return have(key, ...)
end
eq(offer(lesson.costs).run, nil, "an exchange cannot spend an unknown balance")
eq(ns.Merchant.Lesson(50, 100), nil, "a lesson cannot spend an unknown balance")
available.run()
lessonPurchase.run()
eq(ns.char.merchantOrder, nil, "a balance lost before the click does not start a checkout")
eq(ns.Bags(50), 0, "no item was bought with an unknown balance")
ns.Sources.Have = have

ns.Exchanges.Add({ id = "q10", by = { quest = 10 }, takes = { { { key = "i1", qty = 1 } } } })
G.questLog[10], G.bag[1] = true, 1
G.goods[1].costs = { { 1, 1 } }
eq(offer({ { key = "i1", qty = 1 } }).run, nil, "checkout cannot spend an accepted quest's only copy")
eq(ns.Merchant.Lesson(50, 100), nil, "a live lesson price also excludes the accepted quest's copy")
