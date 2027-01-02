local G = ...
local eq = G.eq

-- The player stands at the vendor, who is the nearest for everything. Returns him.
local function atVendor()
  local vendor = { name = UnitName("npc"), continent = 1, at = { x = 0, y = 0 }, map = 1, x = 0, y = 0 }
  G.ns.Nearest = function() return vendor end
  G.ns.AtStopNPC = function(near) return near == vendor end
  return vendor
end

local function round(cost, action, held, contest)
  G.new()
  local points, orders = held or 0, 0
  local localized = action == "localized"
  local crafting = action and action:sub(1, 5) == "craft"
  local inputID = crafting and 3 or 1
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
  local quest = { questID = 10, key = "questID", g = { { objectiveID = 1, cost = { { "i", inputID, 1 } } } } }
  if localized then quest.minReputation = { 7, 300 } end
  local sale = { itemID = 5, cost = { { "c", 9, 2 } }, parent = { npcID = 27 } }
  local cache = G.exchangeAddons({ questID = { [10] = { quest } }, currencyIDAsCost = { [9] = { sale } } },
    { requiredLevel = function() return 1 end, name = function() return title end, finishedBy = function() return { { 27 } } end })
  C_QuestLog.GetQuestRewardCurrencies = function() return { { currencyID = 9, totalRewardAmount = 2 } } end
  HaveQuestRewardData = function() return true end
  GetQuestLogRewardMoney = function() return crafting and 0 or 20 end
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
  local function ready()
    local vendor = atVendor()
    cache()
    G.retry()
    return vendor
  end
  local vendor = ready()
  eq(ns.Exchanges.Missing(), nil, "both exchange addons are present")
  eq(ns.Exchanges.Ready(), true, "the exchange facts are ready")
  G.bag[1], G.scan["5"], G.items[5] = 1, 1000, true
  if crafting then
    G.bag[1], G.bag[2], G.yield = 2, 0, 1
    G.professions = { "Leatherworking" }
    G.learn()
    G.scan["1"], G.scan["3"] = 4, nil
    ns.db.vendor[2] = { price = 10, who = vendor.name }
    G.goods = { { id = 2, price = 10, stock = 30 } }
    local earn = ns.Exchanges.Quote(0, ns.Incoming)
    local chain, why = earn({ { key = "c9", qty = 2 } })
    assert(chain, why)
  end
  if contest then
    local offer = { recipe = 6, costs = { { key = "c9", qty = 2 } }, cost = 0, seconds = 0 }
    ns.Worthwhile.Options = function(_, _, earn, have)
      return { { offer = offer, learn = assert(ns.Planner.PriceWay(offer, have, earn)) } }
    end
    ns.Planner.Learn = function(_, options)
      local learn = options[1].learn
      learn.worth, learn.benefit = contest == "lesson wins" and 2000 or 100, 10000
      return { learn }, {}
    end
  end
  local plan, calls = ns.Planner.Plan, 0
  ns.Planner.Plan = function(...)
    calls = calls + 1
    return plan(...)
  end
  C.MakePlan()
  G.frameEnds(4)
  eq(calls, contest and 2 or 1, "only a contested held balance triggers a second plan")
  if action == "count" then
    if contest and held > 0 then
      local lessonWins = contest == "lesson wins"
      eq(ns.Line(5).exchange.chain ~= nil, lessonWins, "allocate by net benefit, not gross benefit")
      eq(ns.char.learn[1].chain ~= nil, not lessonWins, "only one use gets the held tokens")
      if not lessonWins then
        points = 4
        ns.Worthwhile.Refresh()
        G.frameEnds(4)
        eq(ns.char.learn[1].chain, nil, "the next lesson score uses the new balance")
      end
    end
    return
  end
  eq(ns.Line(5) and ns.Line(5).left, 1, "the reward makes a resale worthwhile")
  if action == "craft forgotten" then
    G.login()
    ns = G.ns
    ready()
    local chain = assert(ns.Line(5).exchange.chain)
    local recipe = assert(chain.makes[3]).recipe
    ns.char.recipes[recipe] = nil
    local before = ns.Deliveries.List()
    eq(ns.Deliveries.Choose({ chain = chain }), nil, "a saved quote cannot start without its recipe after reload")
    eq(ns.Deliveries.List(), before, "a rejected quote leaves delivery state unchanged")
    return
  end
  if crafting then
    if action == "craft dearer" then G.goods[1].price = 20 end
    local gold = G.gold
    G.fire("MERCHANT_SHOW")
    if action == "craft dearer" then
      eq(C.NextStep().text, "20c each; limit 11c", "the craft resale's delivery explains its refusal")
      eq(ns.Bags(2), 0, "nothing was bought above the limit")
      eq(G.gold, gold, "no gold spent on the dearer reagent")
      G.goods[1].price = 10
      G.fire("MERCHANT_UPDATE")
      eq(C.NextStep().text, "20c each; limit 11c", "better vendor terms do not reopen the delivery before the scan")
      ns.Deliveries.Scanned()
      eq(ns.Deliveries.Next().refused, nil, "the scan clears the craft resale's supply refusal")
      G.has(C.NextStep().text, "Buy 1 Item2, 10c")
      return
    end
    G.has(C.NextStep().text, "Buy")
    C.Run()
    eq(ns.Bags(2), 1, "buys only the reagent needed for one craft")
    G.fire("MERCHANT_CLOSED")
    G.second()
    eq(C.NextStep().spell, "Leatherworking", "the button opens the known profession")
    G.profession = "Leatherworking"
    G.fire("TRADE_SKILL_LIST_UPDATE")
    G.has(C.NextStep().text, "Craft 1 Item3")
    local row = ns.Deliveries.Rows()[1]
    eq(row.name, "Craft Item3", "the delivery lists the planned craft")
    eq(row.qty, 1, "the delivery row shows the number of items to craft")
    if action == "craft shared" then
      local P = ns.Planner
      local line = P.NewLine({ key = "r7", output = 7, recipe = 7, yield = 1 },
        { { id = 2, qty = 2, unit = 30, source = "ah" } }, 60, { price = 100 })
      P.Grow(line, 1, { loss = 0, cost = 60, spend = 60, profit = 40 })
      table.insert(ns.Lines(), line)
      ns.char.deliveryBuys[2] = { qty = 1, unit = 10, source = "ah" }
      G.bag[2], G.scan["2"] = 0, 10
      local price = ns.Sources.Price
      ns.Sources.Price = function(id) if id == 2 then return { now = 10 } end return price(id) end
      local shortages = {}
      for _, s in ipairs(ns.Shortages()) do if s.id == 2 then shortages[#shortages + 1] = s end end
      eq(#shortages, 1, "one shared reagent has one auction shortage")
      eq(shortages[1].qty, 3, "the shortage sums the delivery and sale shares")
      eq(shortages[1].delivery, 1, "only one reagent is charged to the delivery allowance")
      eq(shortages[1].limit, 10 * P.SLIPPAGE, "the shared order uses the lower limit")
      G.bag[2] = 1
      eq(ns.Auction.Shortages(2).qty, 2, "a held reagent covers the delivery only once")
      eq(ns.Auction.Shortages(2).delivery, nil, "no more of the order is charged to the delivery")
      G.bag[2] = 0
      ns.Deliveries.Bought(2, 1, "ah")
      eq(ns.Auction.Shortages(2).delivery, nil, "a shared shortage cannot exceed the saved allowance")
      return
    end
    local parts = ns.Planner.Parts
    local sized = 0
    ns.Planner.Parts = function(...) sized = sized + 1 return parts(...) end
    ns.KeptAside(2)
    eq(sized, 0, "reading reservations does not resize the craft")
    ns.Planner.Parts = parts
    if action == "craft skip" or action == "craft retired" or action == "craft done" then
      G.questLog[10] = action ~= "craft done" or nil
      local offer = C.NextStep()
      if action == "craft skip" then C.SkipStep(offer)
      elseif action == "craft retired" then
        ns.Sources.Opportunities = function() return {}, {} end
        C.MakePlan()
        G.frameEnds(4)
      else
        G.fire("QUEST_TURNED_IN", 10, 0, 0)
      end
      C.Run(offer)
      eq(ns.Bags(3), 0, "an obsolete craft offer cannot run")
      eq(ns.KeptAside(2), 0, "ending the craft releases its reagent")
      eq(ns.KeptAside(3), action ~= "craft done" and 1 or 0, "only the accepted quest still reserves the result")
      return
    elseif action == "craft refused" then
      G.questLog[10] = true
      local requests = 0
      C_TradeSkillUI.CraftRecipe = function(id)
        requests = requests + 1
        G.fire("UNIT_SPELLCAST_FAILED", "player", "g", id)
      end
      C.Run()
      eq(requests, 1, "a failed cast does not retry by itself")
      C.Run()
      eq(requests, 2, "a new click retries a transient cast failure")
      eq(ns.KeptAside(3), 1, "a refusal still reserves the accepted quest's good")
      return
    end
    C.Run()
    eq(ns.Bags(3), 1, "the button crafts one copy")
    eq(ns.KeptAside(3), 1, "the result is kept aside for the delivery")
    local P = ns.Planner
    local saleLine = P.NewLine({ key = "i3", output = 3, yield = 1 }, {}, 100, { price = 200 })
    P.Retire(saleLine, 1)
    table.insert(ns.Lines(), saleLine)
    eq(ns.PostingStock(3), 0, "the result is not posted even if the sale plan asks to post it")
    eq(ns.Deliveries.Rows()[1].name == "Craft Item3", false, "the craft row leaves when the goods are made")
    G.second()
    C.Run()
    eq(ns.Bags(3), 1, "the craft is not offered again")
    G.profession = nil
    G.fire("TRADE_SKILL_CLOSE")
    C = G.login()
    ns = G.ns
    ready()
    eq(ns.KeptAside(3), 1, "the delivery keeps its item after reload")
    eq(ns.Shortages()[1], nil, "reload asks for no more reagents")
    G.bag[1], G.bag[2], G.bag[3], G.profession = 2, 1, 0, "Leatherworking"
    G.fire("TRADE_SKILL_LIST_UPDATE")
    eq(C.NextStep().phase == "craft", false, "reload does not restore a spent cast allowance")
    G.bag[3], G.profession = 1, nil
    G.fire("TRADE_SKILL_CLOSE")
    G.questLog[10], G.questItems = true, { { 3, 1 } }
    G.questWindow(10, "progress", 0)
    G.onTurn = function() G.bag[3], points = nil, points + 2 end
    C.Run()
    eq(G.turns, 1, "the button turns in the crafted good after reload")
    eq(ns.KeptAside(3), 0, "the completed step releases its good")
    return
  end
  local function listed(key) for _, p in ipairs(C.Phases()) do if p.key == key then return p.items end end return {} end
  local owner = ns.char.deliveryOwner ns.char.deliveryOwner = nil
  local bought for _, i in ipairs(listed("buy")) do if i.line == ns.Line(5) then bought = i end end
  eq(bought ~= nil, true, "goods that a balance pays for are bought") eq(bought.note, ns.Sources.CostText(ns.Line(5).exchange.cost, ns.Line(5).exchange.costs), "with their cost")
  eq(#listed("craft"), 0, "not a craft: they have no recipe") ns.char.deliveryOwner = owner
  eq(C.NextStep().phase, "delivery", "the chosen resale leads to its quest first")
  for _, i in ipairs(listed("delivery")) do eq(i.line, nil, "once chosen, its steps are listed instead") end
  eq(ns.Deliveries.Rows()[1].name, title .. " at " .. vendor.name, "the row names the source")
  eq(ns.Deliveries.Rows()[1].note, "1 " .. input, "the row shows the known cost")
  eq(ns.KeptAside(1), 1, "the turn-in is kept out of the posting stock")
  if action == "stale" or action == "stale begun" then -- showing its step chose the resale, but only work for it holds the plan
    if action == "stale begun" then G.fire("QUEST_ACCEPTED", 10) end
    local old = ns.char.plan
    eq(C.GoesOn(), action == "stale begun", "only a begun resale keeps the plan at the next visit")
    eq(C.Unbegun(), action == "stale", "and counts as begun work")
    C.Replan()
    G.frameEnds(4)
    eq(ns.char.plan == old, action == "stale begun", "one nobody worked on is priced again")
    return
  end
  if action == "replace" then
    G.questLog[10] = true
    ns.Sources.Opportunities = function() return {}, {} end
    C.MakePlan()
    G.frameEnds(4)
    eq(ns.Line(5), nil, "the replacement plan no longer has the resale")
    eq(ns.Deliveries.Active(), false, "adopting the plan retires the orphaned resale")
    eq(ns.KeptAside(1), 1, "the accepted quest still keeps its goods")
    return
  end
  if action == "useless" or action == "useless before" then
    ns.char.mode = "leveler"
    ns.Sources.ProfessionRanks = function() return { Tailoring = 1 } end
    ns.Sources.UnreadProfession = function() end
    if action == "useless before" then ns.Drop(ns.Line(5), "Gives no skill") end -- saved by an older version
    C.NextStep()
    eq(ns.Line(5).left, 0, "the profile has no use for the resale")
    eq(ns.Deliveries.Active(), false, "its delivery ends with it")
    eq(#listed("delivery"), 0, "and is no longer listed")
    eq(#listed("changes"), 1, "only the reason stays")
    eq(ns.KeptAside(1), 0, "its goods are free again")
    return
  end
  if action == "skip" then
    OneButtonGoldFrame:Show()
    local skip = OneButtonGoldFrame.skip
    eq(skip.enabled, true, "the delivery's owner can be skipped")
    G.click(skip)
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
    eq(ns.Deliveries.Begun(), true, "a payment without an answer is begun work")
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
      G.frameEnds(4)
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
round(2, "useless")
round(2, "useless before")
round(2, "replace")
round(2, "stale")
round(2, "stale begun")
round(2, "no payment")
round(2, "no answer")
round(2, "count", 2)
round(2, "count", 0, true)
round(2, "count", 2, true)
round(2, "count", 2, "lesson wins")
round(2, "craft")
round(2, "craft dearer")
round(2, "craft skip")
round(2, "craft retired")
round(2, "craft done")
round(2, "craft refused")
round(2, "craft shared")
round(2, "craft forgotten")

do
  local C = G.start()
  local ns = G.ns
  atVendor()
  ns.Exchanges.Ready, ns.Exchanges.Missing = function() return true end, function() end
  ns.Exchanges.Add({ id = "v5:27", by = { vendor = { 27 }, item = 5 }, place = { 27 },
    takes = { { { key = "i9", qty = 2 } } }, gives = { { key = "i5", qty = 1 } } })
  G.bank[9], G.items[5], G.scan["5"] = 2, true, 1000
  G.goods = { { id = 5, price = 0, stock = 1, extended = true, costs = { { 9, 2 } } } }
  C.MakePlan()
  G.frameEnds(4)
  eq(ns.Line(5) and ns.Line(5).left, 1, "bank stock can fund the resale's own merchant price")
  eq(C.NextStep().text, "Get 2 Item9 from your bank", "the resale asks for its payment before visiting the seller")
  local payment = ns.Deliveries.Fetch(ns.Bags, ns.Bank)[1]
  eq(payment and payment.id, 9, "the resale's own purchase is a delivery fetch")
  eq(ns.ToWithdraw()[1].use, "delivery", "and the list says it is for a delivery")
  eq(payment.qty, 2, "it fetches the whole price")
  for _, chosen in ipairs({ true, false }) do -- the same line before and after its step chose it
    local owner, steps = ns.char.deliveryOwner, ns.char.deliveries
    if not chosen then ns.char.deliveryOwner, ns.char.deliveries = nil, {} end
    local found = {}
    for _, p in ipairs(C.Phases()) do
      eq(p.key == "delivery", false, "what a vendor sells is no delivery")
      if p.key == "buy" then for _, i in ipairs(p.items) do if i.id == 5 then found[#found + 1] = i end end end
    end
    eq(#found, 1, "it is bought, once") eq(found[1].qty, 1, "how many") eq(found[1].note, "2 Item9", "what it costs")
    eq(found[1].line, ns.Line(5), "and it can be skipped")
    ns.char.deliveryOwner, ns.char.deliveries = owner, steps
  end
  G.fire("BANKFRAME_OPENED")
  eq(ns.Bags(9), 2, "the bank stop retrieves the payment")
  eq(ns.Bank(9), 0, "the payment left the bank")
  G.fire("BANKFRAME_CLOSED")
  G.fire("MERCHANT_SHOW")
  local step = C.NextStep()
  eq(step.text, "Buy Item5, 2 Item9", "the merchant opens checkout at the planned price")
  eq(step.phase, "vendor", "which opens the section Buy")
  eq(type(step.run), "function", "the purchase needs an explicit click")
end

do
  G.start()
  local ns = G.ns
  local near, tokens = {}, 3
  local lesson = { item = 50, recipe = 6, from = "vendor", cost = 100, worth = 100, stop = "v", place = near }
  ns.Worthwhile.All = function() return { lesson } end
  ns.AtStopNPC = function(place) return place == near end
  C_CurrencyInfo.GetCurrencyInfo = function() return { name = "Token", quantity = tokens } end
  G.goods = { { id = 50, price = 0, stock = 1, extended = true, costs = { { 9, 3, "Token" } } } }
  ns.at.merchant = true
  eq(ns.Lesson.Here(), nil, "a gold lesson cannot buy the live token offer before repricing")
  local step, listed = ns.Merchant.Lesson(50, 200)
  eq(step, nil, "no token offer through gold checkout")
  eq(listed, true, "the seller still lists the recipe")

  for _, event in ipairs({ "MERCHANT_SHOW", "MERCHANT_UPDATE" }) do
    local refreshed = false
    ns.Core.NextStep = function()
      local offered = ns.Lesson.Here() or {}
      if not refreshed then eq(offered.run, nil, event .. " cannot build a stale purchase before refresh") end
      return offered
    end
    local function draw() ns.Core.NextStep() end
    ns.UI = { Dock = draw, Refresh = draw }
    ns.Core.RefreshLessons = function()
      refreshed = true
      local seen = ns.Sources.SpecialOffer(50, UnitName("npc"))
      lesson.cost, lesson.costs = seen.price, seen.costs
    end
    if event == "MERCHANT_UPDATE" then
      G.goods = {}
      G.fire("MERCHANT_SHOW") -- unloaded on arrival; the first loaded offer comes on update
      refreshed = false
      G.goods = { { id = 50, price = 0, stock = 2, extended = true, costs = { { 9, 3, "Token" } } } }
    end
    G.fire(event)
    eq(lesson.costs[1].qty, 3, event .. " refreshes to the seller's recorded price")
    step = ns.Lesson.Here()
    eq(step.text, "Buy Item50, 3 Token", "the refreshed lesson offers exact checkout")
    eq(type(step.run), "function", "the token purchase takes a click")
    eq(step.buys, nil, "the refreshed lesson is not automatic")
    eq(ns.Bags(50), 0, "opening the offer did not buy it")
    G.goods[1].forbidden = true
    eq(ns.Lesson.Here().run, nil, "an extended offer in red cannot be bought")
    G.goods[1].forbidden = nil
    tokens = 2
    eq(ns.Lesson.Here().run, nil, "the refreshed lesson cannot spend tokens it does not have")
    tokens, lesson.cost, lesson.costs = 3, 100, nil
  end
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
eq(ns.Merchant.Lesson(50, 100), nil, "gold checkout never offers a mixed price even with sufficient balance")
do -- one more at a higher price also raises what those we have count for
  ns.char.limit, ns.char.paid[50], G.bag[50] = 250, 60, 2 -- 120 at work, room for 130
  eq(offer(lesson.costs).run, nil, "100 for this one and 40 each more for two: over the ceiling")
  ns.char.limit = 300
  eq(type(offer(lesson.costs).run), "function", "exactly within it")
  ns.char.limit, ns.char.paid[50], G.bag[50] = nil, nil, 0
end

local have = ns.Sources.Have
ns.Sources.Have = function(key, ...)
  if key == "c9" then eq(select("#", ...), 0, "checkout uses the current balance contract") return nil end
  return have(key, ...)
end
eq(offer(lesson.costs).run, nil, "an exchange cannot spend an unknown balance")
eq(ns.Merchant.Lesson(50, 100), nil, "a lesson cannot spend an unknown balance")
available.run()
eq(ns.char.merchantOrder, nil, "a balance lost before the click does not start a checkout")
eq(ns.Bags(50), 0, "no item was bought with an unknown balance")
ns.Sources.Have = have

ns.Exchanges.Add({ id = "q10", by = { quest = 10 }, takes = { { { key = "i1", qty = 1 } } } })
G.questLog[10], G.bag[1] = true, 1
G.goods[1].costs = { { 1, 1 } }
eq(offer({ { key = "i1", qty = 1 } }).run, nil, "checkout cannot spend an accepted quest's only copy")
eq(ns.Merchant.Lesson(50, 100), nil, "a live lesson price also excludes the accepted quest's copy")

G.fire("MERCHANT_CLOSED")
lesson.item, lesson.from, lesson.costs = 1, "bags", nil
eq(ns.KeptAside(1), 1, "the accepted quest holds the only recipe copy")
eq((ns.Lesson.Here() or {}).item, nil, "the secure learn action cannot use the quest's copy")
eq(ns.Worthwhile.Owned(lesson), false, "the reserved recipe does not count as owned for learning")
G.bank[1] = 1
eq(ns.Worthwhile.Owned(lesson), true, "a spare in the bank counts as owned")
eq((ns.Lesson.Here() or {}).item, nil, "a banked spare does not free the recipe in the bags")
G.bank[1] = nil
G.bag[1] = 2
eq(ns.Worthwhile.Owned(lesson), true, "a spare copy does count as owned")
eq(ns.Lesson.Here().item, 1, "the secure learn action can use the spare")

-- A craft in the same plan leaves what the resale's payment is earned with, also before its delivery starts.
do
  local C = G.start()
  local ns = G.ns
  GetSpellBaseCooldown = function() return 345600000 end
  G.learn()
  G.meetMerchant()
  ns.Exchanges.Ready, ns.Exchanges.Missing = function() return true end, function() end
  C_CurrencyInfo.GetCurrencyInfo = function() return { name = "Token", quantity = 0, maxQuantity = 0 } end
  ns.Nearest = function() return { name = "Seller", continent = 1, at = { x = 0, y = 0 }, map = 1, x = 0, y = 0 } end
  ns.Exchanges.Add({ id = "u1", by = { use = 1 }, takes = { { { key = "i1", qty = 2 } } }, gives = { { key = "c901", qty = 5 } } })
  ns.Exchanges.Add({ id = "v5:2", by = { vendor = { 2 }, item = 5 }, place = { 2 },
    takes = { { { key = "c901", qty = 5 } } }, gives = { { key = "i5", qty = 1 } } })
  G.items[5], G.scan["5"], G.bag[1], G.bag[2] = true, 5000, 2, 1
  C.MakePlan()
  G.frameEnds(8)
  local craft = ns.Line(3)
  eq(ns.Line(5) and ns.Line(5).exchange.claimed.i1, 2, "the resale claims both goods")
  eq(craft and craft.left, 1, "the craft is planned too")
  eq(ns.KeptAside(1), 2, "the claimed goods are kept aside before the delivery starts")
  eq(ns.Craft.Craftable(craft), 0, "the craft cannot take them")
  eq(ns.Shortages()[1] and ns.Shortages()[1].qty, 2, "it buys its own")
  C.MakePlan()
  G.frameEnds(8)
  eq(ns.Line(5) and ns.Line(5).exchange.claimed.i1, 2, "a new plan may use them again")
  assert(ns.Deliveries.Choose(ns.Line(5).exchange, ns.Line(5)))
  eq(ns.KeptAside(1), 2, "the active delivery does not hold them twice")
end
