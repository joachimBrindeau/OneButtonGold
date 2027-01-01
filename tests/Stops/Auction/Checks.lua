-- Exercises the checks that run before the first purchase.
local G, S = ...
local eq, has = G.eq, G.has
local phase, text, logged = S.phase, S.text, S.logged
local C

---------------------------------------------------------------- checks before the first purchase
do
  -- 5 crafts of Item3 from 2 Item1 (100c) and 2 Item4 (60c) each. They cost 320c and sell for about 900c.
  local function start()
    C = G.start()
    OneButtonGoldCharDB.plan = { lines = { { key = "c", output = 3, yield = 1, prof = "X", recipe = 77,
      inputs = { { id = 1, qty = 2, unit = 100, source = "ah" }, { id = 4, qty = 2, unit = 60, source = "ah" } },
      left = 5, runs = 5, toPost = 0, unitCost = 320, price = 900, usual = 1000, profit = 0, spend = 1600, share = 0 } } }
    G.market[1], G.market[3], G.market[4] = { { 100, 5000 } }, { { 900, 500 } }, { { 60, 5000 } }
    G.fire("AUCTION_HOUSE_SHOW")
  end
  local function left() return C.Lines()[1].left end
  local function answer(id) has(S.checking(), "Checking Item" .. id) G.results(id) end

  do -- product, then every material, then buy
    start() answer(3) answer(4) answer(1) has(text(), "Buy 10 Item1") eq(left(), 5, "whole plan")
  end
  do -- the product fell in price: nothing is bought
    start() G.market[3] = { { 340, 500 } } answer(3) text() eq(left(), 0, "dropped") eq(logged("changed", "Sells too low"), true, "logged") eq(G.started, 0, "started")
    eq(G.ns.Sources.live[3].price, 340, "the next plan knows the price we saw")
    start() G.market[3] = { { 300, 500 } } answer(3) text() eq(G.ns.Sources.live[3].price, 300, "also when it is below our cost")
  end
  do -- just enough profit is kept, one copper less is not
    -- 320 * 1.1 / 0.95 = 370.5
    start() G.market[3] = { { 371, 500 } } answer(3) text() eq(left(), 5, "kept")
    start() G.market[3] = { { 370, 500 } } answer(3) text() eq(left(), 0, "dropped")
    start() C.Lines()[1].spend = 0 G.market[3] = { { 370, 500 } } answer(3) text() eq(left(), 5, "kept when its materials are paid")
    start() G.market[3] = { { 800, 500 } } answer(3) text() eq(C.Lines()[1].price, 800, "counts on the lower price")
    start() G.market[3] = { { 950, 500 } } answer(3) text() eq(C.Lines()[1].price, 900, "but never on a higher one")
  end
  do -- the last material is short: shrunk before the first is bought
    start() G.market[4] = { { 60, 4 } } answer(3) answer(4) answer(1)
    has(text(), "Making a new plan") eq(left(), 2, "two crafts") eq(G.started, 0, "nothing bought") eq(G.ns.Sources.live[4].supply, 4, "what a new plan can get")
    local c = phase("changes")[1] eq(c.why, "4 of 10 at 66c or less", "how many of how many, and our limit") eq(logged("changed", c.why), true, "logged")
    local old, make = OneButtonGoldCharDB.plan, C.MakePlan C.MakePlan = function() end C.Run() C.MakePlan = make -- it could not be made
    eq(OneButtonGoldCharDB.plan, old, "kept") has(text(), "Buy 4 Item1")
  end
  do -- a failed check plans again by itself, but never drops what is paid
    local made, make = 0, nil
    local function fail() start() make, made = C.MakePlan, 0 C.MakePlan = function() made = made + 1 end G.market[4] = { { 60, 4 } } answer(3) answer(4) answer(1) has(text(), "Making a new plan") end
    fail() G.second() eq(made, 1, "by itself") G.second() eq(made, 1, "once") C.MakePlan = make
    fail() OneButtonGoldCharDB.plan.bought = true G.second() eq(made, 0, "not after paying") C.MakePlan = make
    fail() OneButtonGoldCharDB.plan.profit = OneButtonGoldCharDB.plan.expected local goesOn = C.GoesOn C.GoesOn = function() return true end
    has(text(), "Buy 4 Item1", "it goes on") C.GoesOn = goesOn G.second() eq(made, 0, "not once it went on") C.MakePlan = make
  end
  for profit, again in pairs({ [100] = true, [1000] = false }) do -- a small loss is no reason to plan again. Profit of the product that stays
    start() C.Lines()[1].profit = 100
    table.insert(C.Lines(), { key = "y", output = 6, yield = 1, prof = "X", recipe = 78, inputs = { { id = 1, qty = 2, unit = 100, source = "ah" } },
      left = 5, runs = 5, toPost = 0, unitCost = 320, price = 900, usual = 1000, profit = profit, spend = 0, share = 0 })
    G.market[6], G.market[3] = { { 900, 500 } }, { { 340, 500 } } answer(3) answer(6) answer(1)
    has(text(), again and "Making a new plan" or "Buy 10 Item1")
  end
  do -- the last material is too expensive: nothing is bought
    start() G.market[4] = { { 67, 5000 } } answer(3) answer(4) text() eq(left(), 0, "dropped") eq(G.started, 0, "started")
  end
  do -- no check after the first purchase
    start() answer(3) answer(4) answer(1) C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED")
    G.fire("AUCTION_HOUSE_CLOSED") G.market[3] = { { 1, 500 } } G.fire("AUCTION_HOUSE_SHOW")
    has(S.checking(), "Checking Item4") eq(left(), 5, "kept")
    C = G.login() eq(OneButtonGoldCharDB.plan.bought, true, "after a reload too")
  end
  do -- asking a price is not a purchase: checked again on the next visit
    start() answer(3) answer(4) answer(1) C.Run() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") has(S.checking(), "Checking Item3")
  end
  do -- a product without an answer waits: nothing is bought for it at an old price, and it is asked again
    start() text() G.clock = G.clock + 9 has(S.checking(), "Checking Item3") G.clock = G.clock + 1
    has(text(), "No complete prices for Item3") has(C.NextStep().about, "Nothing is bought for it") eq(C.NextStep().run, nil, "nothing to click") eq(left(), 5, "kept")
    G.clock = G.clock + 3 * G.ns.ANSWER G.second() has(text(), "No complete prices for Item3", "keeps asking") eq(G.started, 0, "nothing bought")
    G.results(3) answer(4) answer(1) has(text(), "Buy 10 Item1", "goes on in the same visit")
    start() text() G.clock = G.clock + 10 text() G.market[3] = { { 300, 500 } } G.results(3) text() eq(left(), 0, "a late answer is checked too") eq(G.started, 0, "nothing bought")
    start() text() G.clock = G.clock + 10 text() C.SkipStep(C.NextStep()) eq(#C.Lines(), 0, "it can be skipped")
  end
  -- a new plan is checked
  start() answer(3) answer(4) answer(1) C.MakePlan() eq(OneButtonGoldCharDB.plan.bought, nil, "not started")
  -- One more line in the plan, before the others.
  local function add(line)
    line.key, line.prof, line.recipe, line.toPost = "x", "X", 78, 0
    table.insert(C.Lines(), 1, line)
  end
  local function second(left)
    add({ output = 6, yield = 1, left = left, runs = 5, unitCost = 320, price = 900, usual = 1000, profit = 0, spend = 0, share = 0,
      inputs = { { id = 1, qty = 2, unit = 100, source = "ah" } } })
    G.market[6] = { { 900, 500 } }
  end
  do -- a material we make ourselves is not checked as a product
    start() add({ output = 4, yield = 1, left = 10, runs = 10, part = true, unitCost = 10, profit = 0, spend = 0, share = 0,
      inputs = { { id = 2, qty = 1, unit = 10, source = "vendor" } } })
    answer(3) answer(1) has(text(), "Buy 10 Item1")
  end
  -- a finished product is not checked
  start() second(0) has(S.checking(), "Checking Item3")
  do -- each product gets its own ten seconds
    start() second(5) text() G.clock = G.clock + 6 answer(6) text() G.clock = G.clock + 6
    has(S.checking(), "Checking Item3", "still waiting")
  end
  do -- a new plan puts another product first, while the old request can still answer
    start() has(S.checking(), "Checking Item3")
    G.clock = G.clock + 4 second(5) G.ns.Auction.Reset() has(S.checking(), "Checking Item6")
    G.clock = G.clock + 5 G.results(3) has(S.checking(), "Checking Item6", "the late answer only counts for Item3")
    G.clock = G.clock + 4 has(S.checking(), "Checking Item6", "its own nine seconds")
    G.clock = G.clock + 1 has(S.checking(), "Checking Item4", "its own ten seconds, then reuse the other answer")
    answer(4) answer(1) has(text(), "Buy 10 Item1", "only for Item3, as only the new request timed out")
  end
  do -- a craft that makes several counts them all
    start() C.Lines()[1].yield = 5 G.market[3] = { { 100, 1 }, { 900, 10 } } -- one cheap unit against 25 of ours
    answer(3) text() eq(left(), 5, "kept")
  end
  ---------------------------------------------------------------- a material whose prices never come
  local function silence(id) has(S.checking(), "Checking Item" .. id) G.clock = G.clock + G.ns.ANSWER G.second() end
  for _, response in ipairs({ "lost", "missing row" }) do
    start() answer(3) has(S.checking(), "Checking Item4")
    if response == "missing row" then G.market[4] = { { 60, 5000 }, false } G.results(4) end
    silence(4) has(text(), "No complete prices for Item4", response)
    has(C.NextStep().about, "Products that need this item wait for its prices.")
    C.Run() eq(G.started, 0, "no quote from an incomplete market") eq(left(), 5, "the product waits, it is not dropped")
    G.clock = G.clock + 3 * G.ns.ANSWER G.second() has(text(), "No complete prices for Item4", "keeps asking")
    G.market[4] = { { 60, 5000 } } G.results(4) answer(1) has(text(), "Buy 10 Item1", "goes on in the same visit")
  end
  do -- it names the one without prices, also when that is the first of the list
    start() answer(3) answer(4) silence(1) has(text(), "No complete prices for Item1")
  end
  do -- a new plan checks material prices that the previous plan gave up on
    start() second(5) answer(6) answer(3) silence(4) answer(1) has(text(), "Buy 10 Item1")
    G.ns.Auction.Reset()
    has(S.checking(), "Checking Item4", "the silent material no longer stays out of the plan checks")
  end
  do -- what the checks will need is asked ahead, the products first
    start() second(5) local soon = G.ns.Auction.ChecksSoon()
    eq(table.concat(soon, " "), "6 3 4 1", "both products, then their materials, in the order of the checks")
  end
  local function buy() -- the other product goes on, with only its own share of the material they both need
    start() second(5) answer(6) answer(3) silence(4) answer(1)
    has(text(), "Buy 10 Item1", "not the 20 for both") C.Run()
    G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(OneButtonGoldCharDB.mail[1], 10, "bought for one product")
    has(text(), "Collect your purchases", "what waits does not keep the player here") eq(S.find(3).left, 5, "still planned")
  end
  buy() G.results(4) answer(1) has(text(), "Buy 10 Item1", "the rest, once the prices came")
  do -- a different purchase does not commit the product that was still waiting
    buy() G.clock = G.clock + 31
    G.market[3], G.market[6] = { { 1, 500 } }, { { 1, 500 } }
    text() G.results(4) answer(3) text()
    eq(S.find(3).left, 0, "drop the unpaid product when its sale price collapses")
    eq(S.find(6).left, 5, "keep the product we paid for even at a lower sale price")
    eq(logged("changed", "Sells too low"), true, "record the sale check failure")
    has(text(), "Collect your purchases", "no purchase or replan for the rejected product")
  end
  for _, price in ipairs({ 60, 67 }) do -- after a reload too: its sale and materials are checked before its first purchase
    buy() G.fire("AUCTION_HOUSE_CLOSED") C = G.login() G.market[4] = { { price, 5000 } }
    G.market[6] = { { 1, 500 } }
    G.fire("AUCTION_HOUSE_SHOW") answer(3) answer(4)
    if price == 60 then answer(1) has(text(), "Buy 10 Item1", "still pays")
    else text() eq(S.find(3).left, 0, "too expensive: dropped") eq(S.find(6).left, 5, "the paid one stays") eq(G.started, 1, "nothing more is bought") has(text(), "Collect your purchases", "no new plan once materials are paid") end
  end
  do -- a price that was there for the check, but does not come back before the purchase
    start() second(5) C.Lines()[1].inputs[1].id = 2 G.market[2] = { { 100, 5000 } }
    answer(6) answer(3) answer(4) answer(1) answer(2) has(text(), "Buy 10 Item2")
    G.clock = G.clock + 31 silence(2) has(S.checking(), "Item1", "the other product goes on") eq(S.find(6).left, 5, "kept")
  end
  do -- a shortage of what both need only shrinks the product that goes on
    start() second(5) G.market[1] = { { 100, 4 } } answer(6) answer(3) silence(4) answer(1) text()
    eq(S.find(6).left, 2, "two crafts") eq(S.find(3).left, 5, "checked when its own prices come")
  end
  do -- a product without a sale price waits, while the other is bought for. Once paid, the other is never held up
    start() second(5) answer(6) silence(3) answer(1) has(text(), "Buy 10 Item1", "not the 20 for both") C.Run()
    G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(S.find(3).late, true, "nothing is paid for it") eq(S.find(6).late, nil, "paid")
    G.market[3] = { { 1, 500 } } text() G.results(3) text() eq(S.find(3).left, 0, "its late price is too low") eq(S.find(6).left, 5, "the paid one stays")
  end
  do -- its materials bought by hand: paid, so it is not dropped any more
    start() text() G.clock = G.clock + 10 text() C_AuctionHouse.StartCommoditiesPurchase(4, 10) G.fire("COMMODITY_PRICE_UPDATED", 60, 600) C_AuctionHouse.ConfirmCommoditiesPurchase(4, 10)
    G.fire("COMMODITY_PURCHASE_SUCCEEDED") eq(S.find(3).late, nil, "paid") answer(1) has(text(), "Buy 10 Item1", "the rest of its materials")
  end
  do -- the part of a product that waits for its sale price waits too
    start() second(5) add({ output = 4, yield = 1, left = 10, runs = 10, part = true, unitCost = 10, profit = 0, spend = 0, share = 0,
      inputs = { { id = 2, qty = 1, unit = 60, source = "ah" } } })
    C.Lines()[3].inputs[2].made = true G.market[2] = { { 60, 5000 } }
    answer(6) silence(3) answer(1) has(text(), "Buy 10 Item1") C.Run()
    G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED")
    eq(S.find(4).late, true, "nothing is paid for the part")
  end
  do -- a part that needs it makes its product wait
    start() second(5) add({ output = 4, yield = 1, left = 10, runs = 10, part = true, unitCost = 10, profit = 0, spend = 0, share = 0,
      inputs = { { id = 2, qty = 1, unit = 60, source = "ah" } } })
    C.Lines()[3].inputs[2].made = true
    answer(6) answer(3) answer(1) silence(2) has(text(), "Buy 10 Item1", "only for the other one, at the price just answered")
    C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED")
    G.market[2] = { { 60, 5000 } } text() G.results(2) has(text(), "Buy 10 Item2")
    C.Run() G.fire("COMMODITY_PRICE_UPDATED", 60, 600) C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED")
    G.fire("AUCTION_HOUSE_CLOSED") C = G.login() G.market[3] = { { 1, 500 } } G.fire("AUCTION_HOUSE_SHOW")
    answer(1) has(text(), "Buy 10 Item1", "no sale check after buying inputs for the product's part")
    eq(S.find(3).left, 5, "keep the product we paid for through its part")
  end
  do -- bought by hand meanwhile: paid, so its product is not dropped any more
    start() answer(3) silence(4) has(text(), "No complete prices") C_AuctionHouse.StartCommoditiesPurchase(4, 10) G.fire("COMMODITY_PRICE_UPDATED", 60, 600) C_AuctionHouse.ConfirmCommoditiesPurchase(4, 10)
    eq(OneButtonGoldCharDB.plan.bought, true, "counts as the first purchase")
    G.fire("COMMODITY_PURCHASE_SUCCEEDED") answer(1) has(text(), "Buy 10 Item1")
  end
  do -- a paid product is not made smaller when its other material is short on a later visit
    start() second(5) table.insert(C.Lines()[1].inputs, { id = 2, qty = 2, unit = 60, source = "ah" }) G.market[2] = { { 60, 5000 } }
    answer(6) answer(3) silence(4) answer(2) answer(1) has(text(), "Buy 10 Item1") C.Run()
    G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED")
    G.fire("AUCTION_HOUSE_CLOSED") C = G.login() G.market[2] = { { 60, 4 } } G.fire("AUCTION_HOUSE_SHOW")
    answer(3) answer(4) answer(1) text() eq(S.find(6).left, 5, "whole") eq(S.find(3).left, 5, "the other too")
  end
  do -- the wait for one item never shortens the wait for another
    start() answer(3) text() G.clock = G.clock + G.ns.ANSWER - 1 text()
    C.Lines()[1].toPost = 1 G.add(3, 1) has(S.checking(), "Checking Item3")
    G.clock = G.clock + 2 has(S.checking(), "Checking Item3", "not posted at an old price")
  end
  do -- a changed plan is checked from the start
    start() local plan = OneButtonGoldCharDB.plan answer(3) answer(4) answer(1)
    local asked = #G.searches
    C.MakePlan() OneButtonGoldCharDB.plan = plan C.Lines()[1].price = 1000
    has(text(), "Buy 10 Item1") eq(#G.searches, asked, "reuse all fresh answers")
    eq(C.Lines()[1].price, 900, "run the sale check again against those answers")
    C.MakePlan() OneButtonGoldCharDB.plan = plan G.clock = G.clock + 30 has(S.checking(), "Checking Item3")
  end
  -- listings below our cost: no price to match at all
  start() G.market[3] = { { 300, 500 } } answer(3) text() eq(left(), 0, "dropped") eq(G.started, 0, "started")
  -- the material we buy first is short: the plan shrinks before it is bought
  start() G.market[1] = { { 100, 4 } } answer(3) answer(4) answer(1) has(text(), "Making a new plan") eq(left(), 2, "two crafts")
  -- both are short: the second is still checked after the first shrank the plan
  start() G.market[4], G.market[1] = { { 60, 4 } }, { { 100, 2 } } answer(3) answer(4) answer(1) has(text(), "Making a new plan") eq(left(), 1, "one craft") eq(G.started, 0, "nothing bought")
  -- prices for posting are not reused for buying: gear in the bags can have another key than the plain item
  start() G.items[3], G.market[3], C.Lines()[1].toPost = true, { { 900, 500 } }, 1 G.add(3, 1) answer(3) has(text(), "Post 1 Item3")
  G.bound[3] = true local asked = #G.searches has(S.checking(), "Checking Item3") eq(#G.searches, asked + 1, "asked again")
  -- goods to resell are not checked: a vendor sells them, not the Auction House
  start() second(5) C.Lines()[1].recipe = nil has(S.checking(), "Checking Item3")
end
