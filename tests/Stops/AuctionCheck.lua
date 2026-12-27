-- Exercises the checks that run before the first purchase.
local G, S = ...
local eq, has = G.eq, G.has
local phase, text, said, logged = S.phase, S.text, S.said, S.logged
local C

---------------------------------------------------------------- checks before the first purchase
do
  -- 5 crafts of Item3 from 2 Item1 (100c) and 2 Item4 (60c) each. They cost 320c and sell for about 900c.
  local function start()
    C = G.start()
    OneButtonGoldCharDB.plan = { lines = { { key = "c", kind = "craft", output = 3, yield = 1, prof = "X", recipe = 77,
      inputs = { { id = 1, qty = 2, unit = 100, source = "ah" }, { id = 4, qty = 2, unit = 60, source = "ah" } },
      left = 5, runs = 5, toPost = 0, unitCost = 320, price = 900, usual = 1000, profit = 0, spend = 1600, share = 0 } } }
    G.market[1], G.market[3], G.market[4] = { { 100, 5000 } }, { { 900, 500 } }, { { 60, 5000 } }
    G.fire("AUCTION_HOUSE_SHOW")
  end
  local function left() return C.Lines()[1].left end
  local function answer(id) has(text(), "Checking Item" .. id) G.results(id) end

  do -- product, then every material, then buy
    start() answer(3) answer(4) answer(1) has(text(), "Buy 10 Item1") eq(left(), 5, "whole plan")
  end
  do -- the product fell in price: nothing is bought
    start() G.market[3] = { { 340, 500 } } answer(3) text() eq(left(), 0, "dropped") eq(logged("changed", "Sells too low"), true, "logged") eq(G.started, 0, "started")
  end
  do -- just enough profit is kept, one copper less is not
    -- 320 * 1.1 / 0.95 = 370.5
    start() G.market[3] = { { 371, 500 } } answer(3) text() eq(left(), 5, "kept")
    start() G.market[3] = { { 370, 500 } } answer(3) text() eq(left(), 0, "dropped")
    start() C.Lines()[1].spend = 0 G.market[3] = { { 370, 500 } } answer(3) text() eq(left(), 5, "kept when its materials are paid")
  end
  do -- the last material is short: shrunk before the first is bought
    start() G.market[4] = { { 60, 4 } } answer(3) answer(4) answer(1)
    has(text(), "Make a new plan") eq(left(), 2, "two crafts") eq(G.started, 0, "nothing bought") eq(G.ns.Sources.live[4].supply, 4, "what a new plan can get")
    local c = phase("changes")[1] eq(c.why, "4 of 10 at 66c or less", "how many of how many, and our limit") eq(logged("changed", c.why), true, "logged")
    local old, make = OneButtonGoldCharDB.plan, C.MakePlan C.MakePlan = function() end C.Run() C.MakePlan = make -- it could not be made
    eq(OneButtonGoldCharDB.plan, old, "kept") has(text(), "Buy 4 Item1")
  end
  do -- a failed check plans again by itself, but never drops what is paid
    local made, make = 0, nil
    local function fail() start() make, made = C.MakePlan, 0 C.MakePlan = function() made = made + 1 end G.market[4] = { { 60, 4 } } answer(3) answer(4) answer(1) has(text(), "Make a new plan") end
    fail() G.second() eq(made, 1, "by itself") G.second() eq(made, 1, "once") C.MakePlan = make
    fail() OneButtonGoldCharDB.plan.bought = true G.second() eq(made, 0, "not after paying") C.MakePlan = make
  end
  do -- the last material is too expensive: nothing is bought
    start() G.market[4] = { { 67, 5000 } } answer(3) answer(4) text() eq(left(), 0, "dropped") eq(G.started, 0, "started")
  end
  do -- no check after the first purchase
    start() answer(3) answer(4) answer(1) C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED")
    G.fire("AUCTION_HOUSE_CLOSED") G.market[3] = { { 1, 500 } } G.fire("AUCTION_HOUSE_SHOW")
    has(text(), "Checking Item4") eq(left(), 5, "kept")
    C = G.login() eq(OneButtonGoldCharDB.plan.bought, true, "after a reload too")
  end
  do -- asking a price is not a purchase: checked again on the next visit
    start() answer(3) answer(4) answer(1) C.Run() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") has(text(), "Checking Item3")
  end
  do -- a product without an answer does not block
    start() text() G.clock = G.clock + 9 has(text(), "Checking Item3") G.clock = G.clock + 1 has(text(), "Checking Item4") eq(left(), 5, "kept") eq(said("could not check"), true, "said")
  end
  -- a new plan is checked
  start() answer(3) answer(4) answer(1) C.MakePlan() eq(OneButtonGoldCharDB.plan.bought, nil, "not started")
  -- One more line in the plan, before the others.
  local function add(line)
    line.kind, line.key, line.prof, line.recipe, line.toPost = "craft", "x", "X", 78, 0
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
  start() second(0) has(text(), "Checking Item3")
  do -- each product gets its own ten seconds
    start() second(5) text() G.clock = G.clock + 6 answer(6) text() G.clock = G.clock + 6
    has(text(), "Checking Item3") eq(said("could not check"), false, "still waiting")
  end
  do -- a craft that makes several counts them all
    start() C.Lines()[1].yield = 5 G.market[3] = { { 100, 1 }, { 900, 10 } } -- one cheap unit against 25 of ours
    answer(3) text() eq(left(), 5, "kept")
  end
  do -- a changed plan is checked from the start
    start() local plan = OneButtonGoldCharDB.plan answer(3) answer(4) answer(1)
    C.MakePlan() OneButtonGoldCharDB.plan = plan has(text(), "Checking Item3")
  end
  -- listings below our cost: no price to match at all
  start() G.market[3] = { { 300, 500 } } answer(3) text() eq(left(), 0, "dropped") eq(G.started, 0, "started")
  -- the material we buy first is short: the plan shrinks before it is bought
  start() G.market[1] = { { 100, 4 } } answer(3) answer(4) answer(1) has(text(), "Make a new plan") eq(left(), 2, "two crafts")
  -- both are short: the second is still checked after the first shrank the plan
  start() G.market[4], G.market[1] = { { 60, 4 } }, { { 100, 2 } } answer(3) answer(4) answer(1) has(text(), "Make a new plan") eq(left(), 1, "one craft") eq(G.started, 0, "nothing bought")
  -- prices for posting are not reused for buying: gear in the bags can have another key than the plain item
  start() G.items[3], G.market[3], C.Lines()[1].toPost = true, { { 900, 500 } }, 1 G.add(3, 1) answer(3) has(text(), "Post 1 Item3")
  G.bound[3] = true local asked = #G.searches has(text(), "Checking Item3") eq(#G.searches, asked + 1, "asked again")
  -- goods to resell are not checked: a vendor sells them, not the Auction House
  start() second(5) C.Lines()[1].kind = "vendor" has(text(), "Checking Item3")
end
