-- Exercises lookup requests for current Auction House listings.
local G, S = ...
local eq, has = G.eq, G.has
local text, materials = S.text, S.materials
local C

materials() -- results for another item, or when nothing was asked
G.market[2], G.items[4], G.market[4] = { { 1, 9999 } }, true, { { 1, 9999 } } G.fire("AUCTION_HOUSE_CLOSED")
G.results(1) G.results(2) G.results(4)
G.fire("AUCTION_HOUSE_SHOW") text() G.results(2) has(text(), "Checking Item1") G.results(4) has(text(), "Checking Item1")
G.results(1) has(text(), "Buy 200 Item1, 20000c")
G.clock = G.clock + 29 has(text(), "Buy 200 Item1") eq(#G.searches, 2, "listings are good for 30 seconds")
G.clock = G.clock + 1 has(text(), "Checking Item1") eq(#G.searches, 3, "then looked up again")

for _, busy in ipairs({ "throttled", "loading" }) do -- the server is not ready for a lookup
  materials() G.fire("AUCTION_HOUSE_CLOSED") G[busy] = true G.fire("AUCTION_HOUSE_SHOW")
  has(text(), "Checking Item1") eq(#G.searches, 1, "no lookup while " .. busy)
  G[busy] = false text() eq(#G.searches, 2, "looked up as soon as possible")
end

-- The game can count a search row before its data is available. Do not use only part of the list.
C = materials()
G.market[1] = { { 100, 100 }, false, { 105, 100 } }
G.results(1)
has(text(), "Checking Item1") eq(C.NextStep().run, nil, "missing commodity row: no quote from incomplete prices")
G.market[1][2] = { 101, 100 } G.results(1)
has(text(), "Buy 200 Item1, 20100c")

C = S.bought()
G.items[5] = true G.market[5] = { { 900, 1 }, false, { 950, 1 } }
G.fire("AUCTION_HOUSE_SHOW") text() G.results(5)
has(text(), "Checking Item5") eq(C.NextStep().run, nil, "missing item row: do not match an incomplete list")
G.market[5][2] = { 800, 1 } G.results(5)
has(text(), "Post 100 Item5 at 799c")

-- Every price check says what it is for and what it found.
do
  C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan() G.fire("AUCTION_HOUSE_SHOW")
  eq(C.NextStep().about, "Does it still sell for enough?", "the product") G.results(3) eq(C.NextStep().about, "Are enough on sale at a good price?", "the material")
  G.throttled = true C.MakePlan() text() local asked = #G.searches G.throttled = false G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") G.ns.Core.NextStep() eq(#G.searches, asked + 1, "asks when the game is ready")
  G.empty = true G.results(3) text() eq(#G.searches, asked + 2, "an empty answer is asked again") G.results(3) G.empty = nil eq(text():find("Item3"), nil, "once")
  C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan() G.bag[3], C.Lines()[1].toPost = 2, 2 G.items[3] = true
  G.fire("AUCTION_HOUSE_SHOW") eq(C.NextStep().about, "Looking up what others ask for it now", "before posting, gear too")
  local result = C_AuctionHouse.GetItemSearchResultInfo
  C_AuctionHouse.GetItemSearchResultInfo = function(key, i)
    if key.itemLevel ~= 0 then return { buyoutAmount = 5000, quantity = 50 } end
    return result(key, i)
  end
  G.fire("ITEM_SEARCH_RESULTS_UPDATED", C_AuctionHouse.MakeItemKey(3, 60)) -- the manual buy search is for one specific variant
  has(text(), "Checking Item3")
  G.results(3) has(C.NextStep().about, "Cheapest now: ")
  local l = C.Lines()[1] local each = G.ns.Planner.Net(999) - l.unitCost has(text(), "Post 2 Item3 at 999c")
  has(C.NextStep().about, ("Estimated profit: %s (%s each)"):format(G.ns.Signed(2 * each, G.ns.Rounded), G.ns.Signed(each, G.ns.Rounded)))
end
