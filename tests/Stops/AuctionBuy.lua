-- Exercises purchases at the Auction House.
local G, S = ...
local eq, has = G.eq, G.has
local phase, text, line, said, logged = S.phase, S.text, S.line, S.said, S.logged
local arrive, visit, materials, quoted = S.arrive, S.visit, S.materials, S.quoted
local awaited = S.awaited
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
    eq(said("did not go through"), true, "says it failed") eq(next(OneButtonGoldCharDB.mail), nil, "nothing is awaited")
    has(text(), "Checking Item1") eq(#G.searches, 2, "looks the price up again")
    G.results(1) has(text(), "Buy 200 Item1, 20000c")
    G.fire("COMMODITY_PURCHASE_SUCCEEDED") eq(next(OneButtonGoldCharDB.mail), nil, "an answer to nothing is ignored")
  end
end

C = materials() -- one click asks for the price and pays it, and 10% more is the limit
C.Run() C.Run() eq(G.started, 1, "asked once") eq(G.confirmed, 0, "not bought without a price")
G.fire("COMMODITY_PRICE_UPDATED", 110, 22000) eq(G.confirmed, 1, "pays by itself") awaited(200, "paid") has(text(), "Buying 200 Item1")
eq(OneButtonGoldCharDB.paid[1], 110, "at its real price") G.fire("COMMODITY_PRICE_UPDATED", 110, 22000) C.Run() eq(G.confirmed, 1, "once")
C = materials() -- the game wants a click for it: nothing counts as paid until then
G.refuses = true C.Run() G.fire("COMMODITY_PRICE_UPDATED", 110, 22000) eq(G.confirmed, 0, "refused") awaited(nil, "not paid")
eq(OneButtonGoldCharDB.paid[1], nil, "no cost noted") has(text(), "Confirm 200 Item1, 22000c") C.Run() eq(G.confirmed, 1, "paid by the click") awaited(200, "now it is")
C = materials() -- the game tells only after our call
C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) G.fire("ADDON_ACTION_BLOCKED", "Other", "ConfirmCommoditiesPurchase()") awaited(200, "another addon")
G.fire("ADDON_ACTION_BLOCKED", "OneButtonGold", "SetPoint()") awaited(200, "another action")
G.fire("ADDON_ACTION_BLOCKED", "OneButtonGold", "ConfirmCommoditiesPurchase()") awaited(nil, "taken back")
C = materials() C.Run() G.gold = 19999 G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) eq(G.confirmed, 0, "not without the gold")
C = materials()
C.Run() G.fire("COMMODITY_PRICE_UPDATED", 110, 22001) eq(G.cancelled, 1, "one copper above the limit is cancelled")
C = materials()
G.gold = 19999 has(text(), "Not enough gold for 200 Item1, 20000c") C.Run() eq(G.started, 0, "no purchase without the gold")
C = materials()
C.Run() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") has(text(), "Checking Item1") -- leaving forgets it

C = quoted() -- leaving before the answer to a confirmed purchase
C.Run()
G.fire("AUCTION_HOUSE_CLOSED") eq(OneButtonGoldCharDB.mail[1], 200, "paid goods are awaited")
G.fire("AUCTION_HOUSE_SHOW") has(text(), "mailbox") eq(G.confirmed, 1, "never bought twice")

C = quoted() -- skipping a product drops its quote
C.Skip(line())
eq(G.cancelled, 1, "quote cancelled") has(text(), "Make a plan")

C = materials() -- a purchase made elsewhere is not ours
C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED") eq(next(OneButtonGoldCharDB.mail), nil, "nothing is awaited")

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
G.bag[1], OneButtonGoldCharDB.mail[1], G.market[1] = 61, 40, { { 500, 5000 } } visit(1) text() eq(line().left, 50, "shrunk to what we have")
materials() -- vendor goods are not bought at the Auction House
G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW")
has(text(), "Buy 100 Item2 from Trader Bob") eq(#G.searches, 1, "not looked up")
