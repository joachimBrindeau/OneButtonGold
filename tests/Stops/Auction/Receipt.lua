-- Exercises attribution of Auction House purchase replies.
local G, S = ...
local eq, has = G.eq, G.has
local text, lookUp, arrive, visit = S.text, S.lookUp, S.arrive, S.visit
local confirmed, awaited = S.confirmed, S.awaited
local C

do -- The mail icon can report another letter before the purchase is delivered.
  local function buyRows()
    for _, phase in ipairs(C.Phases()) do if phase.key == "ah" then return #phase.items end end
    return 0
  end
  C = confirmed() G.inbox = {}
  G.fire("COMMODITY_PURCHASE_SUCCEEDED")
  eq(buyRows(), 0, "the buy row is gone")
  G.icon = true G.fire("UPDATE_PENDING_MAIL")
  G.icon = false G.fire("UPDATE_PENDING_MAIL")
  C.NextStep()
  eq(buyRows(), 0, "the buy row does not return while the purchase is in transit")
  C.Run() eq(G.started, 1, "no second order")
end

do -- A quote failure from before reopening is not a failure of the new payment.
  C = confirmed()
  G.fire("COMMODITY_PRICE_UNAVAILABLE")
  awaited(200, "a price reply cannot take back a payment")
  G.fire("COMMODITY_PURCHASE_SUCCEEDED")
  has(text(), "mailbox")
  C.Run() eq(G.started, 1, "no second order")
end

---------------------------------------------------------------- answers that do not say which purchase they are for
do
  -- A craft that needs 10 Item1 (at most 110 each), and with two also 10 Item4 (at most 66 each).
  local function buying(two)
    C = G.start()
    local inputs = { { id = 1, qty = 2, unit = 100, source = "ah" }, two and { id = 4, qty = 2, unit = 60, source = "ah" } or nil }
    OneButtonGoldCharDB.plan = { lines = { { key = "c", kind = "craft", output = 3, yield = 1, prof = "X", recipe = 77,
      inputs = inputs, left = 5, runs = 5, toPost = 0, unitCost = 200, price = 900, usual = 1000, profit = 0, spend = 0, share = 0 } } }
    OneButtonGoldCharDB.plan.bought = true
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
  buying() C.Run() G.fire("COMMODITY_PRICE_UPDATED", 111, 1101) eq(G.cancelled, 1, "too expensive")
  has(S.checking(), "Checking Item1") eq(table.concat(G.searches, " "), "1 1", "an over-limit quote forces a fresh lookup")
  G.results(1) has(text(), "Buy 10 Item1") eq(G.started, 1, "does not ask for a new quote by itself")
  buying() C.Run() C_AuctionHouse.StartCommoditiesPurchase(4, 3) -- by hand, it replaces ours
  G.fire("COMMODITY_PRICE_UPDATED", 60, 180) noConfirm() eq(G.cancelled, 0, "the player's own quote is not cancelled")

  buying() byHand(1, 10) awaited(10, "bought by hand")
  C = G.login() awaited(10, "after a reload") G.fire("AUCTION_HOUSE_SHOW") eq(C.NextStep().run, nil, "nothing left to buy")
  buying() C = G.login() G.fire("AUCTION_HOUSE_SHOW") byHand(1, 6) awaited(6, "a reload does not count it twice")
  buying() byHand(1, 4) C.Run() eq(G.confirmed, 1, "waits for the answer")
  G.fire("COMMODITY_PURCHASE_SUCCEEDED") awaited(4, "kept") G.fire("COMMODITY_PURCHASE_FAILED") awaited(4, "a later failure is not its own")
  has(S.checking(), "Checking Item1", "a purchase invalidates the current tiers")
  lookUp(1) has(text(), "Buy 6 Item1")
  buying() OneButtonGoldCharDB.mail[1] = 3 byHand(1, 4) awaited(7, "added")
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

  local function completed(auction, n, what) G.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", auction) eq(OneButtonGoldCharDB.mail[8], n, what) end
  buying() C_AuctionHouse.PlaceBid(9, 500) eq(OneButtonGoldCharDB.mail[8], nil, "a bid is not a purchase")
  completed(5, nil, "another auction") completed(9, 1, "bought") completed(9, 1, "once")
  C_AuctionHouse.PlaceBid(404, 500) completed(404, 1, "already sold")
end

---------------------------------------------------------------- a payment that fails late
for _, refreshed in ipairs({ true, false }) do
  C = confirmed() G.clock = G.clock + 10 if refreshed then text() end
  G.fire("COMMODITY_PURCHASE_FAILED") awaited(nil, "released, also when the button stopped waiting")
  eq(OneButtonGoldCharDB.paid[1], nil, "and not paid")
end
do -- a refusal that comes after the Auction House closed
  C = confirmed() G.fire("AUCTION_HOUSE_CLOSED") awaited(200, "no answer yet")
  G.fire("COMMODITY_PURCHASE_FAILED") awaited(nil, "taken back") eq(OneButtonGoldCharDB.paid[1], nil, "and not paid")
  eq(S.said("did not go through."), true, "says so") eq(S.said("Checking the price"), false, "but checks nothing from afar")
  C = confirmed() C_AuctionHouse.StartCommoditiesPurchase(4, 3) G.fire("AUCTION_HOUSE_CLOSED")
  G.fire("COMMODITY_PURCHASE_FAILED") awaited(nil, "a price that nobody waits for any more does not hold it up")
  C = confirmed() G.fire("AUCTION_HOUSE_CLOSED") G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("COMMODITY_PURCHASE_FAILED")
  awaited(200, "paid: a later failure is not its own")
  C = confirmed() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") G.fire("COMMODITY_PURCHASE_FAILED")
  awaited(200, "after reopening nobody can tell whose answer it is")
end
do -- A payment failure does not consume an outstanding price reply.
  local function both() C = confirmed() C_AuctionHouse.StartCommoditiesPurchase(4, 3) G.fire("COMMODITY_PURCHASE_FAILED") awaited(200, "not known yet") end
  both() G.fire("COMMODITY_PRICE_UPDATED", 60, 180) awaited(nil, "the quote came, so the payment failed")
  both() G.fire("COMMODITY_PRICE_UNAVAILABLE") awaited(nil, "both failed")
  C = confirmed() C_AuctionHouse.StartCommoditiesPurchase(4, 3)
  G.fire("COMMODITY_PRICE_UNAVAILABLE") awaited(200, "only the newer quote failed")
  has(text(), "Buying 200 Item1")
  G.fire("COMMODITY_PURCHASE_SUCCEEDED") awaited(200, "the payment went through")
end
do -- two payments, and one fails: the game names the one that went through, before or after its success
  local function pay(id, n, unit)
    C_AuctionHouse.StartCommoditiesPurchase(id, n) G.fire("COMMODITY_PRICE_UPDATED", unit, unit * n) C_AuctionHouse.ConfirmCommoditiesPurchase(id, n)
  end
  for _, named in ipairs({ "before", "after", "never" }) do
    for bought = 1, 2 do
      S.materials() pay(1, 4, 100) pay(1, 3, 90)
      local n = bought == 1 and 4 or 3
      G.fire("COMMODITY_PURCHASE_FAILED") awaited(7, "not known yet")
      if named == "before" then G.fire("COMMODITY_PURCHASED", 1, n) awaited(7, "nor before its success") end
      G.fire("COMMODITY_PURCHASE_SUCCEEDED")
      if named == "after" then awaited(7, "one of them") G.fire("COMMODITY_PURCHASED", 1, n) end
      awaited(named == "never" and 7 or n, "named " .. named)
      if named ~= "never" then eq(OneButtonGoldCharDB.paid[1], bought == 1 and 100 or 90, "what that one cost") end
    end
  end
  S.materials() pay(1, 4, 100) pay(1, 3, 150) G.fire("COMMODITY_PURCHASE_FAILED") G.fire("COMMODITY_PURCHASE_FAILED")
  awaited(nil, "both refused") eq(OneButtonGoldCharDB.paid[1], nil, "nothing paid")

  S.materials() pay(1, 4, 100) pay(1, 3, 150)
  G.fire("COMMODITY_PURCHASE_FAILED") G.fire("COMMODITY_PURCHASE_SUCCEEDED")
  C_AuctionHouse.StartCommoditiesPurchase(4, 2)
  G.fire("COMMODITY_PURCHASED", 1, 4)
  G.fire("COMMODITY_PRICE_UPDATED", 60, 120)
  awaited(4, "starting another quote does not lose the delayed answer")
  eq(OneButtonGoldCharDB.paid[1], 100, "only the successful payment sets the cost")

  S.materials() pay(1, 4, 100) pay(1, 3, 150)
  G.fire("COMMODITY_PURCHASE_FAILED") G.fire("COMMODITY_PURCHASE_SUCCEEDED")
  pay(4, 2, 60) G.fire("COMMODITY_PURCHASE_FAILED")
  eq(OneButtonGoldCharDB.mail[4], nil, "older mixed answers do not hide the new refusal")
  eq(OneButtonGoldCharDB.paid[4], nil, "the refused purchase did not set a cost")
end
