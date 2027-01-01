-- Exercises buying at merchants.
local G, S = ...
local eq, has = G.eq, G.has
local phase, text, line, logged, arrive = S.phase, S.text, S.line, S.logged, S.arrive
local plan, flip, materials, find = S.plan, S.flip, S.materials, S.find
local C

---------------------------------------------------------------- shop dialogue on a buying route
do
  local merchant = "Creature-0-0-0-0-9-0"
  local function nearby()
    G.map, G.npc = 13, merchant -- a known location that cannot be marked
    G.gossip = { { icon = 132060, status = 0, orderIndex = 4 } }
    S.meet()
  end
  C = flip() G.fire("MERCHANT_CLOSED") nearby()
  eq(C.NextStep().near, nil, "the shortcut does not depend on a waypoint")
  eq(C.NextStep().phase, "vendor", "buying for resale")
  local option = G.gossip[1]
  local function talk(expected, why)
    G.selectedGossip = nil G.fire("GOSSIP_SHOW") eq(G.selectedGossip, expected, why)
  end
  G.npc = "Creature-0-0-0-0-8-0" talk(nil, "not the shop even with the same name") G.npc = merchant
  G.shift = true talk(nil, "Shift leaves the dialogue open") G.shift = nil
  G.combat = true talk(nil, "no dialogue shortcut in combat") G.combat = nil
  G.activeQuests = 1 talk(nil, "do not skip active quests") G.activeQuests = nil
  G.offeredQuests = 1 talk(nil, "do not skip offered quests") G.offeredQuests = nil
  G.gossip[2] = option talk(nil, "do not choose between services") G.gossip[2] = nil
  option.icon = 132058 talk(nil, "not a trainer option") option.icon = 132060
  option.status = 1 talk(nil, "not an unavailable option") option.status = 0
  option.selectOptionWhenOnlyOption = true talk(nil, "leave native auto-selection to Blizzard")
  G.forceGossip = true talk(4, "select the current shop's option by its native order index")
  eq(G.ns.at.merchant, true, "opens the shop") eq(G.gold, 995000, "which sells what the plan needs")
  talk(nil, "not again when the shop is already open")
  C = G.start() G.learn() nearby() C.MakePlan()
  eq(C.NextStep().phase, "vendor", "buying crafting supplies")
  talk(4, "opens the material vendor as well")
  G.fire("MERCHANT_CLOSED") G.bag[2] = 100
  talk(nil, "no shop shortcut once it is no longer the next stop")

  C = flip() G.fire("MERCHANT_CLOSED")
  GetLibQuestieDB = function() return {
    Item = { vendors = function() return { 9, 8 } end },
    Npc = { name = UnitName, friendlyToFaction = function() return "H" end,
      spawns = function(id) return { [10] = { { id == 9 and 5 or 90, 0 } } } end },
    Support = G.zones(),
  } end
  G.gossip = { { icon = 132060, status = 0, orderIndex = 4 } }
  G.npc = "Creature-0-0-0-0-8-0"
  G.reach = G.npc
  eq(G.ns.InReach(C.NextStep().shop), true, "both sellers share the interact group")
  G.reach = merchant
  talk(nil, "not the other same-name seller in the destination's vendor group")
  G.npc = merchant talk(4, "only the seller chosen by the current plan")
end

---------------------------------------------------------------- vendor flips
C = flip()
has(text(), "Buy 100 Item5, 5000c") C.Run() -- one click, five stacks
eq(line().left, 0, "left to buy") eq(line().toPost, 100, "bought goods are to be posted")
eq(G.gold, 995000, "paid the vendor price")
has(text(), "Auction House to post") G.fire("MERCHANT_CLOSED")
arrive(5)
has(text(), "Post 100 Item5 at 1000c") C.Run()
eq(G.posted[1].how, "commodity", "sold as a commodity") eq(line().toPost, 0, "all posted")
has(text(), "Nothing to do now")

do -- a plan from before the player chose to only level: nothing more to resell, but what was bought is still posted
  C = flip() G.fire("MERCHANT_CLOSED") line().toPost, G.bag[5], OneButtonGoldCharDB.mode = 3, 3, "leveler"
  local gold = G.gold G.fire("MERCHANT_SHOW") G.fire("MERCHANT_UPDATE") C.Run()
  eq(G.gold, gold, "buys nothing to resell") eq(line().left, 0, "off the plan") eq(line().toPost, 3, "still to post") eq(logged("changed", "Gives no skill"), true, "says why")
end

C = flip(7) -- limited stock
has(text(), "Buy 7 Item5") C.Run() eq(line().left, 0, "never plans more than the vendor has")

flip(30) -- someone else bought most of it since the plan
G.goods[1].stock = 3 G.fire("MERCHANT_UPDATE") has(text(), "Buy 3 Item5")

flip() -- the vendor is now more than 10% dearer than planned
G.goods[1].price = 56 G.fire("MERCHANT_UPDATE")
has(text(), "Nothing to do now") eq(line().left, 0, "a dearer vendor leaves the plan")
eq(phase("changes")[1].why, "56c each; limit 55c", "show both unit price and limit") eq(G.gold, 1000000, "nothing spent")
flip() G.goods[1].price = 55 G.fire("MERCHANT_UPDATE") has(text(), "Buy 100 Item5, 5500c")
line().inputs[1].unit, G.goods[1].price = 10, 11 G.fire("MERCHANT_UPDATE") has(text(), "Buy 100 Item5, 1100c") -- exactly 10%
flip() line().inputs[1].unit, G.goods[1].price = 49, 54 G.fire("MERCHANT_UPDATE") text()
eq(phase("changes")[1].why, "54c each; limit 53c", "a fractional limit must not round up to the rejected price")

flip() -- gold for three only
G.gold = 170 has(text(), "Buy 3 Item5, 150c")

C = flip() C.SetLimit(1125)
C.Run() eq(G.bag[5], 22, "the automatic stack chain stops at the gold-at-work ceiling")
eq(G.ns.AtWork(), 1100, "only whole units fit the budget")

C = flip() -- not even gold for one: no way back to the vendor, but the plan stays
for _, where in ipairs({ "at the vendor", "away" }) do
  G.gold = 49 eq(text(), "Not enough gold for 1 Item5", where) eq(C.NextStep().run, nil, where .. ": nothing to click") eq(line().left, 100, where .. ": still planned")
  G.gold = 50 has(text(), where == "away" and "from Trader Bob" or "Buy 1 Item5, 50c") G.fire("MERCHANT_CLOSED")
end
line().toPost, G.bag[5], G.gold = 3, 3, 49 has(text(), "Auction House to post") -- selling brings the gold

do -- no way to a vendor who is known not to sell it
  for why, block in pairs({ ["Sold out"] = function() OneButtonGoldDB.vendor[5].stock = 0 end, -- as another character saw it
    ["Needs level 20"] = function() OneButtonGoldCharDB.refused[5] = 20 end }) do
    flip() G.fire("MERCHANT_CLOSED") has(text(), "from Trader Bob") block()
    eq(text():find("Trader Bob"), nil, why .. ": not sent there") eq(line().left, 0, why .. ": off the plan") eq(logged("changed", why), true, why .. ": says so")
  end
end

C = flip() -- goods that leave the bags are not a purchase
for _, why in ipairs({ ERR_INV_FULL, ERR_BAG_FULL, ERR_NOT_ENOUGH_MONEY, ERR_ITEM_MAX_COUNT }) do -- the vendor would still sell it
  G.slow = true C.Run() has(text(), "Buying 0 of 100") G.fire("UI_ERROR_MESSAGE", 1, why)
  has(text(), "Buy 100 Item5", why) eq(next(OneButtonGoldCharDB.refused), nil, why .. ": not refused for good") C = flip()
end
C.Run() G.add(5, -4) eq(line().toPost, 100, "using some changes nothing") eq(line().left, 0, "nor what is left")
G.add(5, 4) eq(line().toPost, 100, "getting them back changes nothing")
G.add(5, 3) eq(line().toPost, 100, "later bag additions are not part of the finished merchant purchase")

C = G.start() -- one item both resold and used for crafting
G.scan["2"] = 1000 G.market[2] = { { 1000, 50 } }
G.learn()
plan() eq(#C.Lines(), 2, "a craft and a flip")
local need = 0
for _, l in ipairs(C.Lines()) do need = need + l.left end
for _ = 1, 50 do if C.NextStep().run and (C.NextStep().phase == "ah" or C.NextStep().phase == "vendor") then C.Run() end end
eq(G.bag[2], need, "enough for both")

---------------------------------------------------------------- merchant limits
local function deliverySupply(id, unit, source)
  local core = G.start()
  local ns = G.ns
  ns.Exchanges.Ready = function() return true end
  ns.Exchanges.Missing = function() end
  ns.Exchanges.Add({ id = "q10", by = { quest = 10 }, takes = { { { key = "i" .. id, qty = 1 } } } })
  ns.Deliveries.Set({ steps = { { id = "q10", alt = 1, runs = 1 } }, buys = { [id] = { qty = 1, unit = unit, source = source } } })
  return core, ns
end

do
  local core, ns = deliverySupply(2, 5, "ah")
  local P = ns.Planner
  local craft = P.NewLine({ key = "r7", output = 7, recipe = 7, yield = 1 },
    { { id = 2, qty = 1, unit = 20, source = "vendor" } }, 20, { price = 100 })
  P.Grow(craft, 1, { loss = 0, cost = 20, spend = 20, profit = 80 })
  table.insert(ns.Lines(), craft)
  G.scan["2"], G.goods = 5, { { id = 2, price = 20, stock = 10 } }
  core.NextStep = function()
    local step = ns.at.merchant and ns.Merchant.Step() or {}
    step.here = true
    return step
  end
  local gold = G.gold
  G.fire("MERCHANT_SHOW")
  eq(G.gold, gold, "the merchant cannot automatically fill a cheaper auction delivery approval")
  local shops, auctions = ns.ToBuy()
  eq(#shops, 0, "the craft does not send us to the wrong seller first")
  eq(auctions[1].id, 2, "the first copy still comes from the Auction House")
  eq(ns.Merchant.Step(), nil, "the craft limit also cannot offer the delivery reagent on a click")
  eq(ns.char.deliveryBuys[2].qty, 1, "the auction approval is still available")

  ns.char.deliveryBuys[2] = { qty = 1, unit = 20, source = "vendor" }
  eq(ns.Merchant.Step(true), nil, "an approved vendor delivery also waits for a click")
  local step = ns.Merchant.Step()
  has(step.text, "Buy 1 Item2, 20c")
  step.run()
  eq(G.gold, gold - 20, "the click buys just the delivery copy")
  eq(ns.char.deliveryBuys[2].qty, 0, "the receipt debits only the delivery approval")
  ns.Merchant.Step(true).run()
  eq(G.gold, gold - 40, "once the delivery is covered, the craft can buy its own copy")
end

for _, expensive in ipairs({ true, false }) do
  local core, ns = deliverySupply(1, 100, "vendor")
  local why = expensive and "120c each; limit 110c" or ERR_NOT_ENOUGH_MONEY
  G.goods = { { id = 1, price = expensive and 120 or 100, stock = 3, refused = not expensive and why } }
  local gold = G.gold
  G.fire("MERCHANT_SHOW")
  if not expensive then
    has(core.NextStep().text, "Buy 1 Item1")
    core.Run()
    G.clock = G.clock + ns.ANSWER + 1
  end
  eq(core.NextStep().text, why, "the button explains why the delivery is closed")
  eq(ns.Deliveries.Next().refused, why, "the failure stays with the delivery")
  eq(G.gold, gold, "no gold was spent")
  G.goods[1].price, G.goods[1].refused = 100, nil
  G.fire("MERCHANT_UPDATE")
  eq(core.NextStep().text, why, "new vendor terms alone do not reopen the delivery")
  ns.Deliveries.Scanned()
  has(core.NextStep().text, "Buy 1 Item1")
end

do
  local core, ns = deliverySupply(1, 100, "vendor")
  G.goods = { { id = 1, price = 120, stock = 3 }, { id = 1, price = 100, stock = 3, forbidden = true } }
  G.fire("MERCHANT_SHOW")
  has(core.NextStep().text, "Buy 1 Item1, 100c")
  G.slow = true
  core.Run()
  G.fire("UI_ERROR_MESSAGE", 1, "Unrelated error")
  eq(ns.Deliveries.Next().refused, nil, "an ambiguous error does not close the delivery")
end

C = flip() G.slow = true C.Run() -- goods arrive in two parts
eq(line().toPost, 0, "nothing yet") G.add(5, 12) eq(line().left, 88, "part") eq(line().toPost, 12, "part") G.add(5, 8) eq(line().left, 80, "all") eq(line().toPost, 20, "all")
C = flip(7) C.Run() G.add(5, 3) eq(line().left, 0, "never negative")
C = flip() G.goods = { { id = 9, price = 1, stock = -1 }, { id = 5, price = 50, stock = -1 }, { id = 5, price = 54, stock = -1 } } -- only what is planned, first offer
has(text(), "Buy 100 Item5, 5000c") C.Run() eq(G.bag[5], 100, "the right goods") eq(G.bag[9], nil, "nothing else")

materials() G.fire("AUCTION_HOUSE_CLOSED") G.bag[2] = 0 -- materials have the same 10% limit
G.goods = { { id = 3, price = 50, stock = -1 }, { id = 2, price = 56, stock = -1 } } G.fire("MERCHANT_SHOW") text()
eq(phase("changes")[1].why, "56c each; limit 55c", "too dear") eq(phase("vendor"), nil, "not asked for again")
materials() G.fire("AUCTION_HOUSE_CLOSED") G.bag[2] = 0
G.goods = { { id = 2, price = 55, stock = -1 } } G.fire("MERCHANT_UPDATE") G.slow = true eq(OneButtonGoldCharDB.rounds, nil, "the first round")
G.bag[2] = 30 G.fire("MERCHANT_SHOW") has(text(), "Buying 30 of 100 Item2", "existing materials count, even when buying automatically")
G.add(2, 20) has(text(), "Buying 50 of 100 Item2", "the next stack keeps the same material target")

C = G.start() -- small amounts of one item for a craft and for a flip
G.scan["2"] = 1000 G.market[2] = { { 1000, 50 } } G.learn() plan()
find(3).left, find(2).left = 5, 5
for _ = 1, 9 do if C.NextStep().run and (C.NextStep().phase == "ah" or C.NextStep().phase == "vendor") then C.Run() end end
eq(G.bag[2], 10, "five for each") eq(find(2).toPost, 5, "five to post")

G.start() -- what a merchant really sells for gold
G.goods = { { id = 5, price = 50, stock = -1, extended = true }, { id = 6, price = 50, stock = -1, extended = true }, { id = 7, price = 0, stock = -1 }, { id = 8, price = 50, stock = -1, stack = 5 } }
G.fire("MERCHANT_SHOW") for id = 5, 7 do eq(OneButtonGoldDB.vendor[id], nil, "not for gold: " .. id) end eq(OneButtonGoldDB.vendor[8].price, 50, "price of one")
do
  local special = OneButtonGoldDB.special
  eq(special[5].price, 50, "its gold") eq(special[5].costs[1].key, "c3402", "and its currency") eq(special[5].who, "Trader Bob", "from him")
  G.goods[2].costs = { { 77, 4 }, { 3402, 10, "Token" } } G.fire("MERCHANT_UPDATE")
  eq(special[6].costs[1].key, "i77", "an item as a cost") eq(special[6].costs[1].qty, 4, "how many") eq(special[6].costs[2].qty, 10, "all that it costs")
  G.goods[2].costs, G.goods[2].unloaded = { { 78, 9 } }, true G.fire("MERCHANT_UPDATE") eq(special[6].costs[1].key, "i77", "still loading: what we knew stays")
  local gone = table.remove(G.goods, 2) G.fire("MERCHANT_UPDATE") eq(special[6].stock, 0, "no longer listed") eq(special[5].stock, nil, "still there")
  table.insert(G.goods, 2, gone) gone.unloaded = nil
  local offer = G.ns.Sources.SpecialOffer
  local trader = UnitName
  UnitName = function() return "Other Vendor" end
  local goods = G.goods
  local refresh, scored = G.ns.Core.RefreshLessons, 0
  G.ns.Core.RefreshLessons = function() scored = scored + 1 end
  G.goods = { { id = 5, price = 90, stock = 0, extended = true } }
  G.fire("MERCHANT_UPDATE")
  G.goods[1].price = 91
  scored = 0
  G.fire("MERCHANT_UPDATE")
  eq(scored, 1, "a changed extended price refreshes lessons")
  G.fire("MERCHANT_UPDATE")
  eq(scored, 1, "unchanged extended terms do not refresh lessons")
  eq(offer(5, "Other Vendor").price, 91, "the second seller has its own price")
  eq(offer(5, "Other Vendor").stock, 0, "the second seller is sold out")
  eq(offer(5, "Trader Bob").price, 50, "the first seller keeps its price")
  eq(offer(5, "Trader Bob").stock, nil, "the first seller keeps its stock")
  UnitName, G.goods = trader, goods
  G.ns.Core.RefreshLessons = refresh
end
G.goods[4].price = 60 G.fire("MERCHANT_UPDATE") eq(OneButtonGoldDB.vendor[8].price, 60, "a new price")
G.fire("MERCHANT_CLOSED") G.goods[4].price = 1 G.fire("MERCHANT_UPDATE") eq(OneButtonGoldDB.vendor[8].price, 60, "not after closing")
do -- Item costs must be in the bags for Blizzard to accept them at the counter.
  G.start() G.goods = { { id = 50, price = 0, stock = -1, extended = true, costs = { { 9, 2 } } } }
  G.bank[9] = 2 G.fire("MERCHANT_SHOW")
  local ns, near = G.ns, {}
  ns.AtStopNPC = function(place) return place == near end
  local function quote()
    return ns.Merchant.Exchange("learn", 50, 0, { { key = "i9", qty = 2 } }, near, nil, function(why) error(why) end)
  end
  eq(quote().run, nil, "payment in the bank cannot be spent here")
  G.bank[9], G.bag[9] = nil, 2
  eq(quote().text, "Buy Item50, 2 Item9", "the same payment in the bags is spendable")
end
flip() G.goods[1].stock = 0 G.fire("MERCHANT_UPDATE") eq(S.planned(), 0, "sold out")
do -- vendors restock: asked again after a day, but not for what he no longer lists
  local S, db = G.ns.Sources, OneButtonGoldDB
  db.vendor[5] = { price = 50, stock = 0, who = "Trader Bob", at = G.clock }
  eq(S.VendorBlocked(5), "Sold out", "today") eq(S.VendorPrice(5), nil, "no price either")
  db.vendor[5].at = G.clock - 24 * 3600
  eq(S.VendorBlocked(5), nil, "a day later he may have more") eq(select(2, S.VendorPrice(5)), 1, "one, as nobody knows how many")
  db.vendor[5].gone = true eq(S.VendorBlocked(5), "Sold out", "not what he stopped listing")
  db.vendor[5] = { price = 50, stock = 0 } eq(S.VendorBlocked(5), "Sold out", "saved without a time") eq(db.vendor[5].at, G.clock, "counts from now")
end
-- Someone else bought the last one since the plan: it leaves the plan at the vendor, with the reason.
C = flip(1) G.fire("MERCHANT_CLOSED") has(text(), "Buy 1 Item5 from Trader Bob") eq(C.NextStep().about, "1 in stock when you last looked", "what we know from afar")
G.goods[1].stock = 0 UnitName = function() return "Other Vendor" end G.goods, G.kept = {}, G.goods G.fire("MERCHANT_SHOW") text() eq(line().left, 1, "another vendor says nothing about it") G.fire("MERCHANT_CLOSED")
UnitName = function() return "Trader Bob" end G.goods = G.kept G.fire("MERCHANT_SHOW") has(text(), "Nothing to do now") eq(line().left, 0, "off the plan")
eq(phase("changes")[1].why, "Sold out", "listed with the reason") eq(logged("changed", "Sold out"), true, "and logged") text() eq(#phase("changes"), 1, "once")
C = materials() G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED") G.goods = { { id = 2, price = 50, stock = 0 } } G.fire("MERCHANT_SHOW") text()
eq(phase("vendor"), nil, "a material that is sold out is not asked for") eq(line().left, 0, "nor what needs it") eq(#phase("changes"), 1, "with one reason")

-- What he no longer lists, or sells for something else than gold, would send us back for ever.
for name, goods in pairs({ ["not listed"] = { id = 9, price = 5, stock = -1 }, ["another currency"] = { id = 5, price = 50, stock = -1, extended = true } }) do
  for _, stock in ipairs({ 1, -1 }) do
    flip(stock) G.fire("MERCHANT_CLOSED") G.goods = { goods } G.fire("MERCHANT_SHOW")
    has(text(), "Nothing to do now") eq(line().left, 0, name .. ": off the plan") eq(phase("changes")[1].why, "Sold out", name .. ": says why")
    G.fire("MERCHANT_CLOSED") has(text(), "Nothing to do now") eq(S.planned(), 0, name .. ": nor in the next plan")
  end
end
flip() G.fire("MERCHANT_CLOSED") G.goods = {} G.fire("MERCHANT_SHOW") text() eq(line().left, 100, "an empty list tells nothing")
SetMerchantFilter(1) G.goods = { { id = 9, price = 5, stock = -1 } } G.fire("MERCHANT_UPDATE") text() eq(line().left, 100, "nor does a filtered one")

---------------------------------------------------------------- a vendor opens
do
  local function visit(before)
    C = flip() G.fire("MERCHANT_CLOSED") if before then before() end
    G.fire("MERCHANT_SHOW") return line()
  end
  eq(visit().left, 0, "bought without a click") eq(G.gold, 995000, "all of it, once")
  eq(visit(function() G.goods[1].price = 56 end).left, 0, "above the limit: off the plan") eq(G.gold, 1000000, "nothing paid")
  eq(visit(function() G.gold = 1000 end).left, 80, "what the gold allows") G.gold = 1000000 G.fire("MERCHANT_UPDATE") eq(line().left, 80, "once per visit") C.Run() eq(line().left, 0, "the button buys the rest")
  visit(function() G.slow = true end) eq(G.gold, 999000, "one stack asked") G.fire("MERCHANT_UPDATE") eq(G.gold, 999000, "never twice")
  G.fire("MERCHANT_CLOSED") G.add(5, 20) eq(line().left, 80, "counted") eq(G.gold, 999000, "leaving stops it")
  visit(function() G.goods[1].refused = ERR_INV_FULL end) G.goods[1].refused = nil G.fire("MERCHANT_UPDATE") eq(line().left, 100, "not again by itself after full bags") C.Run() eq(line().left, 0, "but by a click")
  local id = GetMerchantItemID
  visit(function() GetMerchantItemID = function() end end) eq(line().left, 100, "waits for the goods to load") GetMerchantItemID = id G.fire("MERCHANT_UPDATE") eq(line().left, 0, "then buys")
  flip() eq(line().left, 100, "a plan made at the vendor waits for a click") eq(G.ns.Core.NextStep().about, nil, "all of it fits: nothing to say about the bags") G.fire("MERCHANT_UPDATE") eq(line().left, 100, "still")
  C = S.bench() local ran = 0 C.Run = function() ran = ran + 1 end
  G.fire("MERCHANT_SHOW") eq(ran, 0, "nothing to buy here: no click by itself")
  G.fire("MERCHANT_CLOSED") C.NextStep = function() return { phase = "vendor", text = "Buy from another vendor", run = function() end } end
  G.fire("MERCHANT_SHOW") eq(ran, 0, "nor when the goods are at another vendor")
end

---------------------------------------------------------------- vendor goods that arrive late
C = flip() G.slow = true C.Run() C.Run() eq(G.gold, 999000, "paid once") has(text(), "Buying 0 of 100 Item5...") eq(C.NextStep().run, nil, "no click")
G.add(5, 12) eq(text(), "Buying 12 of 100 Item5...", "partial receipt uses plan progress") eq(line().toPost, 12, "a part")
G.add(5, 8) eq(line().left, 80, "all of it") has(text(), "Buying 20 of 100 Item5...") eq(G.gold, 998000, "the next stack, by itself")
local row = phase("vendor")[1]
eq(text(), ("Buying %d of %d Item5..."):format(row.bags, row.bags + row.qty), "button and list show the same count")
C = flip() G.slow = true C.Run() G.clock = G.clock + 9 has(text(), "Buying 0 of 100 Item5...") G.clock = G.clock + 1 has(text(), "Buy 100 Item5") -- refused
C = flip() G.slow = true C.Run() G.fire("UI_ERROR_MESSAGE", 1, "You are too far away.") has(text(), "Buying 0 of 100") G.fire("UI_ERROR_MESSAGE", 1, ERR_INV_FULL) has(text(), "Buy 100 Item5") -- the game says no
C = flip() G.slow = true C.Run() C.MakePlan() G.add(5, 20) eq(#C.Lines(), 1, "one line") eq(line().left, 80, "counted in the new plan") eq(line().toPost, 20, "to post")
C = flip() G.slow = true C.Run() G.scan = {} C.MakePlan() eq(#C.Lines(), 0, "no longer planned")
G.add(5, 20) eq(#C.Lines(), 1, "the paid goods return") eq(line().left, 0, "none to buy") eq(line().toPost, 20, "still to post") eq(line().profit, 0, "no profit promised")
C = flip() G.slow = true C.Run() G.add(5, 20) C.Skip(line()) eq(#C.Lines(), 0, "skipped") G.add(5, 20) eq(line().toPost, 20, "only what arrived after the skip")
C = flip() G.slow = true C.Run() G.add(5, 20) eq(phase("vendor")[1].bags, 20, "the row tells what is already bought")
G.start(true) G.goods = { { id = 5, price = 50, stock = -1 } } G.scan = { ["5"] = 1000 } G.market[5] = { { 1000, 50 } } -- the window offers a refused purchase again by itself
plan() G.fire("MERCHANT_CLOSED") G.slow = true G.fire("MERCHANT_SHOW") eq(OneButtonGoldFrame.go.text, "Buying 0 of 100 Item5...", "waits")
G.clock = G.clock + 10 G.second() has(OneButtonGoldFrame.go.text, "Buy 100 Item5")

do -- reopening before paid goods arrive must not retry the unanswered stack
  C = flip() G.fire("MERCHANT_CLOSED") G.slow = true G.fire("MERCHANT_SHOW")
  eq(G.gold, 999000, "the first visit paid for a stack")
  G.fire("MERCHANT_CLOSED") G.clock = G.clock + G.ns.ANSWER G.fire("MERCHANT_SHOW")
  eq(G.gold, 999000, "reopening does not pay for the same goods again")
  has(text(), "Buy 100 Item5", "the player can still recover manually")
  G.add(5, 20) eq(line().toPost, 20, "the original bag watch counts the late goods")
  has(text(), "Buy 80 Item5")
  G.fire("MERCHANT_UPDATE") eq(G.gold, 999000, "no automatic retry during this visit")
  G.slow = false C.Run() eq(line().left, 0, "a click buys the rest") eq(G.gold, 995000, "paid only for the plan")
end

do -- The bank can report a bag error before a stack paid for at the merchant arrives.
  C = flip() G.slow = true C.Run() G.fire("MERCHANT_CLOSED")
  G.fire("BANKFRAME_OPENED") G.fire("UI_ERROR_MESSAGE", 1, ERR_INV_FULL)
  G.add(5, 20)
  eq(line().toPost, 20, "an error away from the vendor cannot erase the purchase")
  eq(OneButtonGoldCharDB.paid[5], 50, "its cost stays with the goods")
end

do -- an unanswered stack should not stop other goods, even at the same merchant
  C = S.two() G.slow = true C.Run() has(text(), "Buying 0 of 100 Item2")
  G.fire("MERCHANT_CLOSED") G.clock = G.clock + G.ns.ANSWER G.slow = false G.fire("MERCHANT_SHOW")
  eq(G.bag[5], 100, "unrelated goods are still bought by themselves")
  eq(G.gold, 994000, "their stack chain did not retry Item2")
  G.add(2, 20) G.fire("MERCHANT_CLOSED") G.fire("MERCHANT_SHOW")
  eq(G.bag[2], 100, "the next visit can buy the rest once the late stack arrives")
end

C = G.start() -- materials that arrive are not goods to resell
G.scan["2"] = 1000 G.market[2] = { { 1000, 50 } } G.learn() plan() find(2).left, G.slow = 0, true
C.Run() G.add(2, 20) eq(find(2).toPost, 0, "materials stay materials")

-- One click at a vendor buys every stack, and stops as soon as something no longer fits.
do
  C = flip() G.slow = true C.Run() G.goods[1].price = 56 G.add(5, 20) eq(G.gold, 999000, "dearer: no second stack") eq(C.NextStep().run, nil, "not offered")
  C = flip() G.slow = true C.Run() G.fire("MERCHANT_CLOSED") G.add(5, 20) eq(G.gold, 999000, "gone: no second stack")
  C = flip() G.slow = true C.Run() C.MakePlan() G.add(5, 20) eq(G.gold, 999000, "another plan needs another click") has(text(), "Buy 80 Item5")
end

do -- goods of the plan bought by hand in Blizzard's window: counted, not bought again
  flip() G.slow = true BuyMerchantItem(1, 20) BuyMerchantItem(1, 20) has(text(), "Buying 0 of 100 Item5", "two clicks")
  G.add(5, 20) G.add(5, 20) eq(line().left, 60, "the rest is still to buy") eq(line().toPost, 40, "to post")
  eq(OneButtonGoldCharDB.paid[5], 50, "at what they cost") eq(G.gold, 998000, "no more stacks by themselves")
  flip() G.slow, G.goods[1].stack = true, 5 BuyMerchantItem(1) has(text(), "Buying 0 of 100 Item5", "one pack")
  flip() G.slow = true BuyMerchantItem(1, 150) G.add(5, 150) eq(line().toPost, 100, "more than planned is the player's own")
  flip() G.slow = true BuyMerchantItem(1, 20) G.fire("MERCHANT_CLOSED") G.clock = G.clock + 3600 G.add(5, 7)
  eq(line().toPost, 0, "found much later: not what was bought") eq(line().left, 100, "still to buy")
  flip() G.slow = true BuyMerchantItem(1, 20) G.fire("UI_ERROR_MESSAGE", 1, ERR_INV_FULL) G.add(5, 7)
  eq(line().toPost, 0, "refused: what comes from elsewhere is not what was bought") eq(line().left, 100, "all still to buy")
  flip() G.slow = true BuyMerchantItem(1, 20) BuyMerchantItem(1, 20) G.fire("UI_ERROR_MESSAGE", 1, ERR_INV_FULL) G.add(5, 20)
  eq(line().toPost, 20, "one of two refused: the other was paid")
  materials() G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED") G.goods = { { id = 2, price = 50, stock = -1 }, { id = 9, price = 10, stock = -1 } }
  G.slow = true G.ns.at.merchant = true BuyMerchantItem(2, 5) G.add(9, 5) eq(OneButtonGoldCharDB.paid[9], nil, "not in the plan")
  BuyMerchantItem(1, 20) G.add(2, 20) eq(OneButtonGoldCharDB.paid[2], 50, "a material too") eq(line().toPost, 0, "which is not posted")
end

for _, order in ipairs({ { 5, 2 }, { 2, 5 } }) do -- two quick purchases by hand of different goods. refused: which one the vendor refuses, 0 for none
  for refused = 0, 2 do
    S.two() G.slow = true
    local slots, spent = {}, 0
    for i, g in ipairs(G.goods) do slots[g.id] = i end
    for _, id in ipairs(order) do BuyMerchantItem(slots[id], 10) end
    if refused > 0 then
      G.gold = G.gold + 500 -- one order was refused, but the other has been paid
      G.fire("UI_ERROR_MESSAGE", 1, ERR_INV_FULL)
      eq(G.ns.Merchant.Step().run, nil, "the error cannot release another order whose goods have not arrived")
    end
    for n, id in ipairs(order) do
      if n ~= refused then
        G.add(id, 10) spent = spent + 500
        if n == 1 and refused == 0 then has(text(), "Buying 0 of 100 Item" .. order[2], "still waits for the second") end
      end
    end
    eq(G.ns.AtWork(), spent, ("Item%d first, refused %d: all that arrived counts"):format(order[1], refused))
  end
end

-- Goods shown in red are tried. Only what the game refuses leaves the plan, or we would be sent back for ever.
do
  local LEVEL = "You must reach level 40 to purchase that item."
  local function red(refused)
    C = flip() G.goods[1].forbidden, G.goods[1].refused = true, refused
    has(text(), "Buy 100 Item5") C.Run()
  end
  red() eq(G.bag[5] > 0, true, "bought although red") eq(next(OneButtonGoldCharDB.refused), nil, "not refused")
  red(LEVEL) eq(G.gold, 1000000, "nothing paid") has(text(), "Nothing to do now") eq(line().left, 0, "off the plan")
  eq(logged("changed", "Needs level 40"), true, "says why")
  eq(S.planned(), 0, "nor in the next plan") C = G.login() eq(S.planned(), 0, "remembered")
  G.fire("PLAYER_LEVEL_UP") G.goods[1].refused = nil eq(S.planned() > 0, true, "tried again after a level")
  red("Another reason") text() eq(line().left, 0, "refused without a level") eq(logged("changed", "Vendor refused"), true, "says so")
  C = flip() G.goods[1].forbidden, G.slow = true, true C.Run()
  G.fire("UI_ERROR_MESSAGE", 1, "You are too far away.") -- not necessarily about buying
  G.add(5, 20) eq(line().toPost, 20, "paid red goods can arrive after an unrelated error")
  eq(OneButtonGoldCharDB.paid[5], 50, "their cost still counts") eq(G.gold, 999000, "no automatic retry after an error")
  C = flip() G.goods[1].forbidden, G.slow = true, true C.Run()
  G.fire("UI_ERROR_MESSAGE", 1, "You are too far away.")
  G.fire("PLAYER_LEVEL_UP") G.fire("MERCHANT_CLOSED") G.fire("MERCHANT_SHOW")
  eq(G.gold, 999000, "a level clears the refusal, not the unanswered payment")
  G.add(5, 20) eq(line().toPost, 20, "the first order still counts when it arrives")
  C = flip() G.goods[1].forbidden, G.slow = true, true C.Run() G.fire("MERCHANT_CLOSED") G.clock = G.clock + 3600
  G.fire("UI_ERROR_MESSAGE", 1, "You are too far away.") text()
  eq(next(OneButtonGoldCharDB.refused), nil, "an error long after is about something else") eq(line().left, 100, "still planned")
  C = S.two() G.goods[1].forbidden, G.slow = true, true
  has(text(), "Buy 100 Item2") C.Run() G.fire("UI_ERROR_MESSAGE", 1, "You are too far away.")
  has(text(), "Buy 100 Item5") C.Run() G.add(2, 20)
  has(text(), "Buying 0 of 100 Item5") eq(G.gold, 998000, "the older order cannot start a second stack of the newer one")
  red(ERR_INV_FULL) text() eq(line().left, 100, "full bags are no refusal")
  C = flip() G.goods[1].refused = "Another reason" C.Run() text() eq(line().left, 100, "not red: any other error says nothing")
  C = materials() G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED")
  G.goods = { { id = 2, price = 50, stock = -1, forbidden = true, refused = LEVEL } } G.fire("MERCHANT_SHOW") text()
  eq(line().left, 0, "a material too")
end

do -- skipped while the next stack is on its way: the goods we already have are not forgotten
  local C = S.flip() G.slow = true
  C.Run() G.add(5, 20) G.add(5, 20) G.eq(S.line().toPost, 40, "two stacks")
  C.Skip(S.line()) G.add(5, 20)
  G.eq(S.line().toPost, 20, "the stack that came after") G.eq(OneButtonGoldCharDB.plan.skipped[1].toPost, 40, "the skipped goods stay")
  C.MakePlan() G.eq(S.line().toPost, 60, "the next plan posts all")
  G.slow = false
end

do -- goods posted just before the Auction House closed leave the bags while more of them are bought
  C = S.bought() S.arrive(5) local db, add = OneButtonGoldCharDB, G.add
  G.add = function() end C.Run() G.add, db.log = add, {} -- the game tells of the bags a little later
  S.line().left, S.line().runs = 20, 120 G.fire("AUCTION_HOUSE_CLOSED")
  G.slow = true G.fire("MERCHANT_SHOW") G.slow = false
  G.add(5, -100) eq(db.listed[5], 100, "the post still counts") eq(G.ns.ToPost(5), 0, "nothing left to post")
  G.add(5, 20) eq(G.ns.ToPost(5), 20, "and so do the goods that were bought") eq(S.entry("bought").qty, 20, "all of them")
end

for _, seller in ipairs({ "Trader Bob", "Another seller" }) do
  G.start()
  local ns = G.ns
  local lesson = { item = 50, recipe = 6, from = "vendor", cost = 100, worth = 100, stop = "v", title = "Trader Bob" }
  ns.Worthwhile.All = function() return { lesson } end
  ns.at.merchant = true
  SetMerchantFilter(LE_LOOT_FILTER_ALL)
  ns.db.vendor[50] = { price = 100, stock = 0, who = seller }
  G.goods = { { id = 51, price = 100, stock = -1 } }
  eq(ns.Lesson.Here(), nil, "a sold-out gold-only lesson cannot be bought")
  if seller == "Trader Bob" then
    eq(ns.Sources.Closed(lesson), nil, "a known offer from this seller can restock without closing the way")
    G.goods[2] = { id = 50, price = 100, stock = 1 }
    ns.Merchant.ScanOffers()
    eq((ns.Lesson.Here() or {}).buys, 50, "restock reopens the lesson without a new planning scan")
  else
    eq(ns.Sources.Closed(lesson), "Not for sale there", "another seller's record does not keep this way open")
  end
end

do -- the mailbox was opened before the goods reached the bags
  C = flip() G.slow = true C.Run() G.fire("MERCHANT_CLOSED") G.fire("MAIL_SHOW") G.add(5, 20)
  eq(line().toPost, 20, "late vendor goods count at the mailbox") eq(OneButtonGoldCharDB.paid[5], 50, "with what they cost")
  for _, take in ipairs({ "AutoLootMailItem", "TakeInboxItem" }) do
    C = flip() G.slow = true C.Run() G.fire("MERCHANT_CLOSED")
    G.inbox, G.slots = { { kind = "letter", id = 5, n = 20 } }, 0 G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE")
    _G[take](1, 1) G.deliver()
    eq(OneButtonGoldCharDB.paid[5], nil, take .. ": goods from a letter are no purchase") eq(line().left, 100, take .. ": still to buy")
  end
  S.bought() S.ask() G.fire("AUCTION_HOUSE_CLOSED") G.fire("MAIL_SHOW") G.add(5, -100)
  eq(OneButtonGoldCharDB.listed[5], 100, "a late post counts at the mailbox") eq(line().toPost, 0, "nothing left to post")
  S.bought() G.bag[5], G.bank[5] = 40, 60 S.ask() G.add(5, -10)
  eq(OneButtonGoldCharDB.listed[5], 10, "a finished purchase leaves no old count to a later post")
end
