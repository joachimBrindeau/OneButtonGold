-- Exercises purchases at the Auction House.
local G, S = ...
local eq, has = G.eq, G.has
local phase, text, line, said, logged = S.phase, S.text, S.line, S.said, S.logged
local lookUp, arrive, visit, materials, quoted = S.lookUp, S.arrive, S.visit, S.materials, S.quoted
local confirmed, awaited = S.confirmed, S.awaited
local C

---------------------------------------------------------------- failed purchases
for _, event in ipairs({ "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_FAILED" }) do
  for _, confirmed in ipairs({ false, true }) do
    C = materials()
    C.Run() has(text(), "Getting final price")
    if confirmed then
      G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) C.Run()
      eq(C.NextStep().run, nil, "waits for the answer")
    end
    G.inbox = {} -- a failed purchase sends nothing
    G.fire(event)
    eq(said("did not go through"), true, "says it failed") eq(next(NextGoldCharDB.mail), nil, "nothing is awaited")
    has(text(), "Checking Item1") eq(#G.searches, 2, "looks the price up again")
    G.results(1) has(text(), "Buy 200 Item1, 20000c")
    G.fire("COMMODITY_PURCHASE_SUCCEEDED") eq(next(NextGoldCharDB.mail), nil, "an answer to nothing is ignored")
  end
end

C = materials() -- the first click only asks for the price, and 10% more is the limit
C.Run() C.Run() eq(G.started, 1, "asked once") eq(G.confirmed, 0, "not bought without a price")
G.fire("COMMODITY_PRICE_UPDATED", 110, 22000) has(text(), "Confirm 200 Item1, 22000c") eq(G.confirmed, 0, "a second click is needed")
C = materials()
C.Run() G.fire("COMMODITY_PRICE_UPDATED", 110, 22001) eq(G.cancelled, 1, "one copper above the limit is cancelled")
C = materials()
G.gold = 19999 has(text(), "Not enough gold for 200 Item1, 20000c") C.Run() eq(G.started, 0, "no purchase without the gold")
C = materials()
C.Run() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") has(text(), "Checking Item1") -- leaving forgets it

C = quoted() -- leaving before the answer to a confirmed purchase
C.Run()
G.fire("AUCTION_HOUSE_CLOSED") eq(NextGoldCharDB.mail[1], 200, "paid goods are awaited")
G.fire("AUCTION_HOUSE_SHOW") has(text(), "mailbox") eq(G.confirmed, 1, "never bought twice")

C = quoted() -- skipping a product drops its quote
C.Skip(line())
eq(G.cancelled, 1, "quote cancelled") has(text(), "Make a plan")

C = materials() -- a purchase made elsewhere is not ours
C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED") eq(next(NextGoldCharDB.mail), nil, "nothing is awaited")

C = materials() -- the price never comes
C.Run() G.clock = G.clock + 9 has(text(), "Getting final price")
G.clock = G.clock + 1 has(text(), "Checking Item1") eq(G.cancelled, 1, "asked again after 10 seconds")

C = materials() -- a material that is not sold in bulk
G.items[1] = true arrive(1) text()
eq(logged("changed", "Not sold in bulk"), true, "says why") C.MakePlan() eq(#C.Lines(), 0, "not planned again")

---------------------------------------------------------------- limits of a purchase

C = materials() -- the market has less than we want: two purchases, each with its own limit
G.market[1] = { { 90, 50 }, { 110, 100 }, { 111, 5000 } } visit(1)
has(text(), "Buy 150 Item1, 15500c") C.Run() eq(G.quote[2], 150, "asks for what is cheap enough")
G.fire("COMMODITY_PRICE_UPDATED", 111, 16501) eq(G.cancelled, 1, "the limit is for 150, not for 200") has(text(), "Checking Item1")
G.results(1) C.Run() G.fire("COMMODITY_PRICE_UPDATED", 110, 16500) C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED")
awaited(150, "first part") has(text(), "Checking Item1")
G.market[1] = { { 100, 5000 } } G.results(1) has(text(), "Buy 50 Item1, 5000c")
C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 5000) C.Run() awaited(200, "both parts")

materials() G.gold = 20000 has(text(), "Buy 200 Item1") -- exactly enough gold
materials() G.bag[1], G.bag[2] = 50, 0 -- the shopping list in Auctionator: only what is short and bought here, with our limit
eq(phase("ah")[1].shop, true, "offered at the Auction House") G.ns.Auction.Shop()
eq(#G.shopped, 1, "no vendor goods") eq(G.shopped[1].searchString, "Item1", "by name") eq(G.shopped[1].isExact, true, "exactly")
eq(G.shopped[1].quantity, 150, "what is missing") eq(G.shopped[1].maxPrice, 110.5, "never above our limit") eq(G.started or 0, 0, "buys nothing by itself")
C_AuctionHouse.StartCommoditiesPurchase(1, 150) C_AuctionHouse.ConfirmCommoditiesPurchase(1, 150) awaited(150, "bought in Auctionator: counted")
G.shopped = nil G.fire("AUCTION_HOUSE_CLOSED") G.ns.Auction.Shop() eq(G.shopped, nil, "not elsewhere") eq(phase("ah"), nil, "all bought")
materials() -- too expensive: what is in the bags or on its way is still crafted
G.bag[1], NextGoldCharDB.mail[1], G.market[1] = 61, 40, { { 500, 5000 } } visit(1) text() eq(line().left, 50, "shrunk to what we have")
materials() -- vendor goods are not bought at the Auction House
G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW")
has(text(), "Buy 100 Item2 from Trader Bob") eq(#G.searches, 1, "not looked up")

---------------------------------------------------------------- answers that come late, twice or for something else
C = quoted() -- a second quote replaces the first, and is held to the same limit
G.fire("COMMODITY_PRICE_UPDATED", 105, 21000) has(text(), "Confirm 200 Item1, 21000c")
G.clock = G.clock + 60 has(text(), "Confirm 200 Item1, 21000c")
G.fire("COMMODITY_PRICE_UPDATED", 111, 22200) eq(G.cancelled, 1, "too expensive after all") C.Run() eq(G.confirmed, 0, "not bought")

C = quoted() -- the server no longer holds the price: a click on Confirm pays nothing, the listings are read again
G.held = 1 has(text(), "Confirm 200 Item1") G.held = 0 C.Run() eq(G.confirmed, 0, "not paid") eq(G.cancelled, 1, "dropped") has(text(), "Checking Item1")
G.results(1) has(text(), "Buy 200 Item1, 20000c") C.Run() eq(G.started, 2, "asked again") has(text(), "Getting final price")
G.held = 30 G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) C.Run() eq(G.confirmed, 1, "then paid") G.held = 0 has(text(), "Buying 200 Item1") eq(G.cancelled, 1, "a paid purchase is never dropped")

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
NextGoldCharDB.mail[1] = 30 visit(1) has(text(), "Buy 170 Item1") C.Run() G.fire("COMMODITY_PRICE_UNAVAILABLE") awaited(30, "earlier purchase")
C = materials() C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED") has(text(), "Getting final price") -- somebody else's success

---------------------------------------------------------------- the plan changes during a purchase
C = quoted() C.MakePlan() eq(G.cancelled, 1, "a new plan drops the quote") has(text(), "Checking Item3") C.Run() eq(G.confirmed, 0, "nothing bought")
C = materials() C.MakePlan() has(text(), "Checking Item3") eq(#G.searches, 2, "a new plan looks again")
for _, change in ipairs({ function() C.MakePlan() end, function() C.Skip(line()) end }) do
  C = confirmed() change() eq(G.cancelled, 0, "a paid purchase is not cancelled") awaited(200, "still awaited")
  C.Run() eq(G.confirmed, 1, "nor bought twice") G.fire("COMMODITY_PURCHASE_FAILED") awaited(nil, "its failure still counts")
end

---------------------------------------------------------------- limits that follow the profit
C = materials() G.ns.Planner.MAX_SLIPPAGE = 2 -- costs 250, sells for 1000: a material may cost double
G.bag[1] = 0 G.ns.Auction.Shop() eq(G.shopped[1].maxPrice, 200.5, "dearer, and still a good profit") eq(said("above my limit"), false, "nothing to say")
line().price = 331 G.ns.Auction.Shop() eq(G.shopped[1].maxPrice, 114.5, "little profit, little room")
G.scan["1"] = 190 G.ns.Auction.Shop() eq(said("above my limit"), true, "says why Auctionator shows none") eq(said("at the top of the window"), true, "and where to click")
NextGoldCharDB.plan.bought = nil C_AuctionHouse.StartCommoditiesPurchase(4, 1) C_AuctionHouse.ConfirmCommoditiesPurchase(4, 1) eq(NextGoldCharDB.plan.bought, nil, "not for the plan")
C_AuctionHouse.StartCommoditiesPurchase(1, 1) C_AuctionHouse.ConfirmCommoditiesPurchase(1, 1) eq(NextGoldCharDB.plan.bought, true, "a purchase by hand starts the plan too")

---------------------------------------------------------------- a price above our limit, bought by hand
C = materials() G.bag[1] = 0 C_AuctionHouse.StartCommoditiesPurchase(1, 10) G.fire("COMMODITY_PRICE_UPDATED", 110, 1100) eq(said("above my limit"), false, "at the limit")
C_AuctionHouse.StartCommoditiesPurchase(1, 10) G.fire("COMMODITY_PRICE_UPDATED", 111, 1101) eq(said("above my limit"), true, "warned") eq(G.cancelled, 0, "the player decides")
C = materials() C_AuctionHouse.StartCommoditiesPurchase(4, 10) G.fire("COMMODITY_PRICE_UPDATED", 999, 9990) eq(said("above my limit"), false, "not in the plan")

---------------------------------------------------------------- answers that do not say which purchase they are for
do
  -- A craft that needs 10 Item1 (at most 110 each), and with two also 10 Item4 (at most 66 each).
  local function buying(two)
    C = G.start()
    local inputs = { { id = 1, qty = 2, unit = 100, source = "ah" }, two and { id = 4, qty = 2, unit = 60, source = "ah" } or nil }
    NextGoldCharDB.plan = { lines = { { key = "c", kind = "craft", output = 3, yield = 1, prof = "X", recipe = 77,
      inputs = inputs, left = 5, runs = 5, toPost = 0, unitCost = 200, price = 900, usual = 1000, profit = 0, spend = 0, share = 0 } } }
    NextGoldCharDB.plan.bought = true
    G.market[1], G.market[4] = { { 100, 5000 } }, { { 60, 5000 } }
    arrive(1) has(text(), "Buy 10 Item1")
  end
  local function byHand(id, n)
    C_AuctionHouse.StartCommoditiesPurchase(id, n) G.fire("COMMODITY_PRICE_UPDATED", 100, 100 * n)
    C_AuctionHouse.ConfirmCommoditiesPurchase(id, n)
  end
  local function noConfirm() eq(text():find("Confirm"), nil, "offers the wrong total: " .. text()) C.Run() eq(G.confirmed, 0, "nothing paid") end

  buying() C.Run() eq(G.started, 1, "asked") G.clock = G.clock + 10 lookUp(1)
  G.market[1] = { { 100, 4 } } G.clock = G.clock + 31 lookUp(1) C.Run() -- would now ask for 4
  G.fire("COMMODITY_PRICE_UPDATED", 30, 300) noConfirm() -- the late answer, for 10
  buying(true) C.Run() G.clock = G.clock + 10 G.add(1, 10) lookUp(4) C.Run() -- Item1 came from elsewhere, now Item4
  G.fire("COMMODITY_PRICE_UPDATED", 50, 500) noConfirm() -- the late answer, for Item1

  buying() C.Run() G.clock = G.clock + 10 lookUp(1) has(text(), "Reopen") C.Run() eq(G.started, 1, "not asked while one is unanswered")
  G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) has(text(), "Buy 10 Item1") C.Run() eq(G.started, 2, "asked again")
  G.clock = G.clock + 10 lookUp(1) has(text(), "Reopen") visit(1) has(text(), "Buy 10 Item1")
  buying() C.Run() G.fire("COMMODITY_PRICE_UPDATED", 111, 1101) eq(G.cancelled, 1, "too expensive") lookUp(1) has(text(), "Buy 10 Item1")
  buying() C.Run() C_AuctionHouse.StartCommoditiesPurchase(4, 3) -- by hand, it replaces ours
  G.fire("COMMODITY_PRICE_UPDATED", 60, 180) noConfirm() eq(G.cancelled, 0, "the player's own quote is not cancelled")

  buying() byHand(1, 10) awaited(10, "bought by hand")
  C = G.login() awaited(10, "after a reload") G.fire("AUCTION_HOUSE_SHOW") eq(C.NextStep().run, nil, "nothing left to buy")
  buying() C = G.login() G.fire("AUCTION_HOUSE_SHOW") byHand(1, 6) awaited(6, "a reload does not count it twice")
  buying() byHand(1, 4) C.Run() eq(G.confirmed, 1, "waits for the answer")
  G.fire("COMMODITY_PURCHASE_SUCCEEDED") awaited(4, "kept") G.fire("COMMODITY_PURCHASE_FAILED") awaited(4, "a later failure is not its own")
  lookUp(1) has(text(), "Buy 6 Item1")
  buying() NextGoldCharDB.mail[1] = 3 byHand(1, 4) awaited(7, "added")
  G.fire("COMMODITY_PURCHASE_FAILED") awaited(3, "taken back, the earlier purchase stays")
  buying() C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() C.Run() eq(G.confirmed, 1, "confirmed once") awaited(10, "counted once")
  G.fire("COMMODITY_PURCHASE_SUCCEEDED") awaited(10, "still once")

  buying() C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() C_AuctionHouse.StartCommoditiesPurchase(4, 3)
  has(text(), "Buying 10 Item1...") G.fire("COMMODITY_PURCHASE_FAILED") awaited(10, "it may be the other one that failed")
  buying() byHand(1, 4) byHand(1, 3) G.fire("COMMODITY_PURCHASE_FAILED") awaited(7, "either payment may have failed")
  buying() G.fire("COMMODITY_PURCHASE_SUCCEEDED") C.Run() G.clock = G.clock + 10 lookUp(1) has(text(), "Reopen") -- a stray answer is not credit for later
  buying(true) C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() G.clock = G.clock + 10 lookUp(4)
  has(text(), "Reopen") G.fire("COMMODITY_PURCHASE_SUCCEEDED") has(text(), "Buy 10 Item4") -- a payment needs its answer too

  G.new() G.load({}, function(f) return not G.window(f) end) -- before login: no errors
  C_AuctionHouse.StartCommoditiesPurchase(1, 2) C_AuctionHouse.ConfirmCommoditiesPurchase(1, 2) C_AuctionHouse.PlaceBid(9, 1)

  local function completed(auction, n, what) G.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", auction) eq(NextGoldCharDB.mail[8], n, what) end
  buying() C_AuctionHouse.PlaceBid(9, 500) eq(NextGoldCharDB.mail[8], nil, "a bid is not a purchase")
  completed(5, nil, "another auction") completed(9, 1, "bought") completed(9, 1, "once")
  C_AuctionHouse.PlaceBid(404, 500) completed(404, 1, "already sold")
end

---------------------------------------------------------------- a payment that fails late
for _, refreshed in ipairs({ true, false }) do
  C = confirmed() G.clock = G.clock + 10 if refreshed then text() end
  G.fire("COMMODITY_PURCHASE_FAILED") awaited(refreshed and 200 or nil, refreshed and "given up waiting, so it stays awaited" or "still ours, so released")
end
