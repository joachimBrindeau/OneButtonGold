-- Exercises quote changes during Auction House purchases.
local G, S = ...
local eq, has = G.eq, G.has
local text, line, said, visit = S.text, S.line, S.said, S.visit
local materials, quoted, confirmed, awaited = S.materials, S.quoted, S.confirmed, S.awaited
local C

---------------------------------------------------------------- answers that come late, twice or for something else
C = quoted() -- a second quote replaces the first, and is held to the same limit
G.fire("COMMODITY_PRICE_UPDATED", 105, 21000) has(text(), "Confirm 200 Item1, 21000c")
G.clock = G.clock + 60 has(text(), "Confirm 200 Item1, 21000c")
G.fire("COMMODITY_PRICE_UPDATED", 111, 22200) eq(G.cancelled, 1, "too expensive after all") C.Run() eq(G.confirmed, 0, "not bought")

C = quoted() -- the server no longer holds the price: a click on Confirm pays nothing, the listings are read again
G.held = 1 has(text(), "Confirm 200 Item1") G.held = 0 C.Run() eq(G.confirmed, 0, "not paid") eq(G.cancelled, 1, "dropped") has(S.checking(), "Checking Item1")
G.results(1) has(text(), "Buy 200 Item1, 20000c") C.Run() eq(G.started, 2, "asked again") has(text(), "Getting final price")
G.held = 30 G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) C.Run() eq(G.confirmed, 1, "then paid") G.held = 0 has(text(), "Buying 200 Item1") eq(G.cancelled, 1, "a paid purchase is never dropped")

C = materials() G.gold = 20500 C.Run()
G.fire("COMMODITY_PRICE_UPDATED", 105, 21000) -- Blizzard's Buy Now is disabled when the quote exceeds current gold.
C.Run() eq(G.confirmed, 0, "an unaffordable quote cannot be confirmed") awaited(nil, "nothing paid")
G.gold = 21000 C.Run() eq(G.confirmed, 1, "exact gold is enough on the second click")

C = quoted()
C.SetLimit(20000) G.fire("COMMODITY_PRICE_UPDATED", 105, 21000)
C.Run() eq(G.confirmed, 0, "the quote exceeds the current gold-at-work limit") awaited(nil, "nothing paid above the ceiling")
C.SetLimit(21000) C.Run() eq(G.confirmed, 1, "the exact ceiling allows the second click")

C = materials() C.SetLimit(1) -- no room for even one, at the Auction House too: skipping leaves out that item
has(text(), "No room under your gold-at-work limit") eq(C.NextStep().skip.goods, 1, "says which item") C.SkipStep(C.NextStep())
eq(text(), "Nothing to do now", "skipped") awaited(nil, "nothing bought")

C = materials() G.bag[1] = 10 G.ns.Pay(1, 90)
C.SetLimit(10800) -- 10 existing goods also rise to the new recorded cost of 100c
C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 9800) C.Run()
awaited(98, "only the quantity that fits after repricing holdings") eq(G.ns.AtWork(), 10800, "at the ceiling")

C = materials() G.market[1] = { { 100, 50 }, { 110, 150 } } visit(1)
C.SetLimit(10500) has(text(), "Buy 100 Item1, 10500c", "fill from both tiers up to the ceiling")
C.Run() G.fire("COMMODITY_PRICE_UPDATED", 110, 10500) C.Run()
awaited(100, "confirmed across tiers") eq(G.ns.AtWork(), 10500, "the combined price fits exactly")

C = materials() G.market[1] = { { 90, 150 }, { 110, 50 } } visit(1)
has(text(), "Buy 200 Item1, 19000c") C.Run()
G.fire("COMMODITY_PRICE_UPDATED", 111, 19050) -- the last 50 got dearer; the total is still below 200 x 110c
eq(G.cancelled, 1, "cheap units cannot hide a quoted unit price over the limit")
C.Run() eq(G.confirmed, 0, "nothing paid") awaited(nil, "nothing ordered")

C = confirmed() -- a quote after the confirmation changes nothing
G.fire("COMMODITY_PRICE_UPDATED", 900, 180000) eq(G.cancelled, 0, "too late to cancel") eq(said("cancelled that purchase"), false, "and does not say so") C.Run() eq(G.confirmed, 1, "bought once") awaited(200, "paid")
G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("COMMODITY_PURCHASE_SUCCEEDED") awaited(200, "counted once")
G.fire("COMMODITY_PURCHASE_FAILED") awaited(200, "a failure after the success is not ours")
G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) C.Run() eq(G.confirmed, 1, "nothing left to confirm")

C = confirmed() -- the answer to a confirmed purchase never comes
G.clock = G.clock + 9 eq(C.NextStep().run, nil, "waits") G.clock = G.clock + 1 has(text(), "mailbox")
eq(G.cancelled, 0, "a paid purchase is not cancelled") awaited(200, "still awaited") C.Run() eq(G.confirmed, 1, "nor bought again")

C = quoted() -- the ten seconds start at the confirmation
G.clock = G.clock + 9 C.Run() G.clock = G.clock + 5 eq(C.NextStep().run, nil, "still waiting")
G.fire("COMMODITY_PURCHASE_FAILED") G.fire("COMMODITY_PURCHASE_FAILED") awaited(nil, "failed")

C = materials() -- a failed quote leaves earlier purchases alone
OneButtonGoldCharDB.mail[1] = 30 visit(1) has(text(), "Buy 170 Item1") C.Run() G.fire("COMMODITY_PRICE_UNAVAILABLE") awaited(30, "earlier purchase")
C = materials() -- somebody else's success does not answer our quote or add awaited mail
C.Run()
G.fire("COMMODITY_PURCHASE_SUCCEEDED")
has(text(), "Getting final price")
eq(next(OneButtonGoldCharDB.mail), nil, "nothing is awaited")

---------------------------------------------------------------- materials arrive while a quote is open
C = quoted() G.add(1, 150) -- already found most of it elsewhere, without another Auction House purchase
C.Run() eq(G.confirmed, 0, "the old quote would buy 150 more than needed") eq(G.cancelled, 1, "the old quote is cancelled")
G.results(1) has(text(), "Buy 50 Item1") C.Run() eq(G.started, 2, "ask for the smaller quantity")
G.fire("COMMODITY_PRICE_UPDATED", 110, 5500) C.Run() eq(G.confirmed, 1, "pay the new quote on its own click") awaited(50, "only the shortage")

---------------------------------------------------------------- the plan changes during a purchase
C = materials() G.ns.Planner.MAX_SLIPPAGE = 2
G.ns.Planner.Reprice(line(), 1000) C.Run()
G.fire("COMMODITY_PRICE_UPDATED", 120, 24000) has(text(), "Confirm 200 Item1")
G.ns.Planner.Reprice(line(), 331) C.Run()
eq(G.confirmed, 0, "the held quote exceeds the current plan limit") eq(G.cancelled, 1, "the old quote is cancelled")

C = quoted() C.MakePlan() eq(G.cancelled, 1, "a new plan drops the quote") has(S.checking(), "Checking Item3") C.Run() eq(G.confirmed, 0, "nothing bought")
do -- a new plan checks the sale again but only asks for material listings if they are stale
  for _, age in ipairs({ 0, 30 }) do
    C = materials() G.clock = G.clock + age C.MakePlan() has(S.checking(), "Checking Item3") G.results(3)
    if age == 0 then
      has(text(), "Buy 200 Item1") eq(table.concat(G.searches, " "), "1 3", "the fresh material listings already answer the new plan")
    else
      has(S.checking(), "Checking Item1") eq(G.searches[#G.searches], 1, "expired material listings are asked again")
    end
  end
end
do -- fresh posting listings are not a buying lookup, even for the same item
  C = materials()
  G.ns.Auction.Lookup("post", 1) G.results(1)
  C.MakePlan() has(S.checking(), "Checking Item3") G.results(3)
  has(S.checking(), "Checking Item1") eq(table.concat(G.searches, " "), "1 1 3 1", "asks in the buying phase")
end
do -- a plan reset does not resend a pending check or restart its wait
  C = G.start() S.planCraft() G.bag[2] = 100
  G.fire("AUCTION_HOUSE_SHOW") has(S.checking(), "Checking Item3")
  for _ = 1, 2 do
    G.clock = G.clock + 2 C.MakePlan() has(S.checking(), "Checking Item3")
  end
  eq(G.searches[2] ~= 3, true, "still the first request")
  G.clock = G.clock + 5 C.MakePlan() has(S.checking(), "Checking Item3", "not before ten seconds")
  G.clock = G.clock + 1 has(text(), "No complete prices for Item3", "the original ten seconds elapse")
end
do -- a new visit forgets even fresh results
  C = materials() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW")
  has(S.checking(), "Checking Item1") eq(table.concat(G.searches, " "), "1 1", "once each visit")
end
for _, change in ipairs({ function() C.MakePlan() end, function() C.Skip(line()) end }) do
  C = confirmed() change() eq(G.cancelled, 0, "a paid purchase is not cancelled") awaited(200, "still awaited")
  C.Run() eq(G.confirmed, 1, "nor bought twice") G.fire("COMMODITY_PURCHASE_FAILED") awaited(nil, "its failure still counts")
end

---------------------------------------------------------------- limits that follow the profit
C = materials() G.ns.Planner.MAX_SLIPPAGE = 2 -- costs 250, sells for 1000: a material may cost double
G.bag[1] = 0 eq(S.phase("ah")[1].limit, 200, "dearer, and still a good profit")
line().price = 331 eq(S.phase("ah")[1].limit, 114, "little profit, little room")
OneButtonGoldCharDB.plan.bought = nil C_AuctionHouse.StartCommoditiesPurchase(4, 1) C_AuctionHouse.ConfirmCommoditiesPurchase(4, 1) eq(OneButtonGoldCharDB.plan.bought, nil, "not for the plan")
C_AuctionHouse.StartCommoditiesPurchase(1, 1) C_AuctionHouse.ConfirmCommoditiesPurchase(1, 1) eq(OneButtonGoldCharDB.plan.bought, true, "a purchase by hand starts the plan too")

---------------------------------------------------------------- a price above our limit, bought by hand
C = materials() G.bag[1] = 0 C_AuctionHouse.StartCommoditiesPurchase(1, 10) G.fire("COMMODITY_PRICE_UPDATED", 110, 1100) eq(said("above your limit"), false, "at the limit")
C_AuctionHouse.StartCommoditiesPurchase(1, 10) G.fire("COMMODITY_PRICE_UPDATED", 111, 1101) eq(said("above your limit"), true, "warned") eq(G.cancelled, 0, "the player decides")
C = materials() C_AuctionHouse.StartCommoditiesPurchase(4, 10) G.fire("COMMODITY_PRICE_UPDATED", 999, 9990) eq(said("above your limit"), false, "not in the plan")
C = materials() G.market[1] = { { 100, 150 } } visit(1) C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 15000) C.Run() awaited(150, "a part is paid")
G.fire("COMMODITY_PRICE_UPDATED", 900, 135000) eq(said("above your limit"), false, "a late quote for what we paid ourselves")

do -- neither the purse nor the ceiling allows all of it: what stops the first one is what counts
  C = materials() G.gold, OneButtonGoldCharDB.limit = 5000, G.ns.AtWork() + 99
  has(text(), "No room under your gold-at-work limit", "the ceiling blocks even one, the purse would allow 50")
  OneButtonGoldCharDB.limit = G.ns.AtWork() + 1000 has(text(), "Buy 10 Item1, 1000c", "as many as fit under it")
  G.gold = 500 has(text(), "Buy 5 Item1, 500c", "as many as the purse pays")
  G.gold = 99 has(G.ns.Auction.BuyStep().text, "Not enough gold", "not even one")
end
