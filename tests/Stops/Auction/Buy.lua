-- Exercises purchases at the Auction House.
local G, S = ...
local eq, has = G.eq, G.has
local phase, text, line, said, logged = S.phase, S.text, S.line, S.said, S.logged
local arrive, visit, materials, quoted = S.arrive, S.visit, S.materials, S.quoted
local awaited = S.awaited
local C

---------------------------------------------------------------- failed purchases
for _, confirmed in ipairs({ false, true }) do
  C = materials()
  C.Run() has(text(), "Getting final price")
  if confirmed then
    G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) C.Run()
    eq(C.NextStep().run, nil, "waits for the answer")
  end
  G.inbox = {} -- a failed purchase sends nothing
  G.fire(confirmed and "COMMODITY_PURCHASE_FAILED" or "COMMODITY_PRICE_UNAVAILABLE")
  eq(said("did not go through"), true, "says it failed") eq(next(OneButtonGoldCharDB.mail), nil, "nothing is awaited")
  has(S.checking(), "Checking Item1") eq(#G.searches, 2, "looks the price up again")
  G.results(1) has(text(), "Buy 200 Item1, 20000c")
  G.fire("COMMODITY_PURCHASE_SUCCEEDED") eq(next(OneButtonGoldCharDB.mail), nil, "an answer to nothing is ignored")
end

C = materials() -- the first click only asks for the price, and 10% more is the limit
C.Run() C.Run() eq(G.started, 1, "asked once") eq(G.confirmed, 0, "not bought without a price")
G.fire("COMMODITY_PRICE_UPDATED", 110, 22000) has(text(), "Confirm 200 Item1, 22000c") eq(G.confirmed, 0, "a second click is needed")
C = materials()
C.Run() G.fire("COMMODITY_PRICE_UPDATED", 110, 22001) eq(G.cancelled, 1, "one copper above the limit is cancelled")
eq(said("Final price was over your limit. No gold spent. Checking prices again."), true, "say why the quote was cancelled")
C = materials()
G.gold = 99 has(text(), "Not enough gold for 200 Item1, 20000c")
eq(C.NextStep().about, "You have 99c. You need 19901c more.")
C.Run() eq(G.started, 0, "no purchase without the gold")
G.gold = 19999 has(text(), "Buy 199 Item1, 19900c") eq(line().left, 100, "what the gold allows, and the plan stays") C.Run() eq(G.started, 1, "asked")
C = materials()
C.Run() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") has(S.checking(), "Checking Item1") -- leaving forgets it

C = quoted() -- leaving before the answer to a confirmed purchase
C.Run()
G.fire("AUCTION_HOUSE_CLOSED") eq(OneButtonGoldCharDB.mail[1], 200, "paid goods are awaited")
G.fire("AUCTION_HOUSE_SHOW") has(text(), "mailbox") eq(G.confirmed, 1, "never bought twice")

C = quoted() -- skipping a product drops its quote
C.Skip(line())
eq(G.cancelled, 1, "quote cancelled") has(text(), "Nothing to do now")

C = materials() -- a purchase made elsewhere is not ours
C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED") eq(next(OneButtonGoldCharDB.mail), nil, "nothing is awaited")

C = materials() -- the price never comes
C.Run() G.clock = G.clock + 9 has(text(), "Getting final price")
G.clock = G.clock + 1 has(S.checking(), "Checking Item1") eq(G.cancelled, 1, "asked again after 10 seconds")
G.results(1) has(text(), "Reopen the Auction House to buy")
local blocked = C.NextStep()
has(blocked.about, "A late reply could be mistaken for the next order.")
has(blocked.about, "If it arrives, you can buy without reopening.")
eq(blocked.run, nil, "no new purchase while a reply is missing")

C = materials() -- a material that is not sold in bulk
G.items[1] = true arrive(1) text()
eq(logged("changed", "Not sold in bulk"), true, "says why") C.MakePlan() eq(#C.Lines(), 0, "not planned again")
eq(OneButtonGoldDB.single[1], true, "remembered, also after the next scan")

---------------------------------------------------------------- limits of a purchase

C = materials() -- the market has less than we want: two purchases, each with its own limit
G.market[1] = { { 90, 50 }, { 110, 100 }, { 111, 5000 } } visit(1)
has(text(), "Buy 150 Item1, 15500c") C.Run() eq(G.quote[2], 150, "asks for what is cheap enough")
G.fire("COMMODITY_PRICE_UPDATED", 111, 16501) eq(G.cancelled, 1, "the limit is for 150, not for 200") has(S.checking(), "Checking Item1")
G.results(1) C.Run() G.fire("COMMODITY_PRICE_UPDATED", 110, 16500) C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED")
awaited(150, "first part") has(S.checking(), "Checking Item1")
G.market[1] = { { 100, 5000 } } G.results(1) has(text(), "Buy 50 Item1, 5000c")
C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 5000) C.Run() awaited(200, "both parts")

materials() G.gold = 20000 has(text(), "Buy 200 Item1") -- exactly enough gold
materials() G.market[1] = { { 90, 50 }, { 100, 5000 } } visit(1) has(text(), "Buy 200 Item1, 19500c", "the rest from the next price, and no more")
materials() G.gold, G.market[1] = 10000, { { 90, 50 }, { 100, 5000 } } visit(1) has(text(), "Buy 105 Item1, 10000c", "what the gold still pays at the next price")
materials() G.bag[1], G.bag[2] = 50, 0 -- the materials in Blizzard's list: only what is short and bought here
eq(phase("ah")[1].shop, true, "offered at the Auction House") eq(phase("vendor")[1].shop, nil, "not for vendor goods") G.ns.Auction.Shop() eq(S.said("in the last scan"), false, "cheap enough: no warning")
eq(#G.wanted, 1, "no vendor goods") eq(G.wanted[1].itemID, 1, "the material") eq(G.shown, "buy", "where the list is") eq(G.started or 0, 0, "buys nothing by itself")
C_AuctionHouse.StartCommoditiesPurchase(1, 150) C_AuctionHouse.ConfirmCommoditiesPurchase(1, 150) awaited(150, "bought by hand: counted")
G.wanted = nil G.fire("AUCTION_HOUSE_CLOSED") G.ns.Auction.Shop() eq(G.wanted, nil, "not elsewhere") eq(phase("ah"), nil, "all bought")
for price, warned in pairs({ [110] = false, [111] = true }) do -- the list knows no limits, so we say which cost too much
  materials() G.bag[1] = 0 local seen = G.ns.Sources.Price G.ns.Sources.Price = function(id) local p = seen(id) if p and id == 1 then p.now = price end return p end
  G.ns.Auction.Shop() eq(S.said("in the last scan, above your limit"), warned, "a price of " .. price)
end
do -- the list is not opened during a scan, which it would disturb, and a material without a known price is no problem
  C = materials() G.bag[1], G.wanted = 0, nil local scanning = C.Scanning
  C.Scanning = function() return true end G.ns.Auction.Shop() eq(G.wanted, nil, "not during a scan") C.Scanning = scanning
  local seen = G.ns.Sources.Price G.ns.Sources.Price = function(id) if id ~= 1 then return seen(id) end end
  G.ns.Auction.Shop() eq(G.wanted and #G.wanted, 1, "listed without a known price") eq(S.said("in the last scan"), false, "nothing to warn about")
  G.wanted, G.items[1], G.levels[1] = nil, true, false
  G.ns.Auction.Shop() eq(G.wanted, nil, "gear whose level still loads is not searched for under another key") eq(S.said("still loading it"), true, "and it says so")
end
do -- a refused purchase leaves no trace in what our goods cost
  S.materials() G.bag[1] = 10 G.ns.Pay(1, 100)
  local before = G.ns.AtWork()
  local function refused(unit)
    C_AuctionHouse.StartCommoditiesPurchase(1, 5) G.fire("COMMODITY_PRICE_UPDATED", unit, unit * 5)
    C_AuctionHouse.ConfirmCommoditiesPurchase(1, 5) table.remove(G.inbox) G.fire("COMMODITY_PURCHASE_FAILED")
    G.eq(OneButtonGoldCharDB.paid[1], 100, "as before, refused at " .. unit) G.eq(G.ns.AtWork(), before, "nothing more at work")
  end
  refused(180) refused(60)
end

do -- gold at work has a purchase at once, also one made by hand: its mail may wait for long
  S.materials() local before = G.ns.AtWork()
  C_AuctionHouse.StartCommoditiesPurchase(1, 10) G.fire("COMMODITY_PRICE_UPDATED", 90, 900) C_AuctionHouse.ConfirmCommoditiesPurchase(1, 10)
  G.eq(G.ns.AtWork() - before, 900, "bought by hand, still in the mail")
end

materials() -- too expensive: what is in the bags or on its way is still crafted
G.bag[1], OneButtonGoldCharDB.mail[1], G.market[1] = 61, 40, { { 500, 5000 } } visit(1) text() eq(line().left, 50, "shrunk to what we have")
materials() -- vendor goods are not bought at the Auction House
G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW")
has(text(), "Buy 100 Item2 from Trader Bob") eq(#G.searches, 1, "not looked up")
