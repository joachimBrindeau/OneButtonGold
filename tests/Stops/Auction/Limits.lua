-- Answers just before, just after and long after we stop waiting: each still counts, once, and nothing is paid twice.
local G, S = ...
local eq, has = G.eq, G.has
local text = S.text

for _, late in ipairs({ -1, 0, 600 }) do
  local waits = late < 0
  local function pass() G.clock = G.clock + G.ns.ANSWER + late end
  local function what(s) return ("%s, answered %d s after the limit"):format(s, late) end

  do -- a price: only the next step waits for it
    local C = S.bought() G.fire("AUCTION_HOUSE_SHOW") text() pass() text()
    eq(text():find("^Checking") ~= nil, waits, what("a price holds up the post only until then"))
    G.market[5] = { { 800, 50 } } G.results(5) has(text(), "Post 100 Item5 at 800c") has(C.NextStep().about, "Cheapest now")
  end

  do -- a final price
    local C = S.materials() C.Run() pass() text()
    eq(text():find("^Getting final price") ~= nil, waits, what("a quote"))
    G.results(1) C.Run() C.Run() eq(G.started, 1, what("no second quote while the first is out")) eq(G.confirmed, 0, what("nothing paid"))
    G.fire("COMMODITY_PRICE_UPDATED", 100, 20000)
    has(text(), waits and "Confirm 200 Item1" or "Buy 200 Item1", what("a late quote frees the next order"))
  end

  for _, answer in ipairs({ "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED" }) do -- a payment
    local C = S.confirmed() local paid = answer == "COMMODITY_PURCHASE_SUCCEEDED"
    pass() text() eq(text():find("^Buying") ~= nil, waits, what("a payment"))
    G.results(1) C.Run() C.Run() eq(G.started, 1, what("not asked for again")) eq(G.confirmed, 1, what("paid once"))
    S.awaited(200, what("counted as ours meanwhile"))
    G.fire(answer) S.awaited(paid and 200 or nil, what(answer)) text() G.results(1) text()
    eq(text():find("^Buy ") ~= nil, not paid, what("bought again only when refused"))
  end

  do -- a post
    local C = S.bought() G.asks = true S.arrive(5) C.Run()
    pass() text() eq(text():find("^Posting") ~= nil, waits, what("a post"))
    eq(S.line().toPost, 100, what("not posted yet")) eq(OneButtonGoldCharDB.listed[5], nil, what("nor on sale"))
    G.add(5, -100) eq(S.line().toPost, 0, what("posted")) eq(OneButtonGoldCharDB.listed[5], 100, what("on sale, once"))
    eq(#G.posted, 1, what("one post"))
  end

  do -- a cancel
    local C = S.bought() S.arrive(5) C.Run() G.fire("AUCTION_HOUSE_CLOSED")
    G.market[5], G.scan["5"] = { { 800, 50 } }, 800
    G.owned = { { 5, 100, total = 1000, auction = 70 } } OneButtonGoldCharDB.plan.lines = {}
    G.fire("AUCTION_HOUSE_SHOW") C.arrived = nil G.second() G.fire("OWNED_AUCTIONS_UPDATED") G.second() text() G.results(5)
    has(text(), "Cancel 100 Item5") C.Run() eq(G.withdrawn, 70, "asked") G.withdrawn = nil
    pass() text() eq(text():find("^Cancelling") ~= nil, waits, what("a cancel"))
    C.Run() eq(G.withdrawn, nil, what("not asked twice"))
    G.fire("AUCTION_CANCELED", 70) eq(OneButtonGoldCharDB.returning[5], 100, what("followed until its answer"))
    eq(OneButtonGoldCharDB.listed[5], nil, what("no longer on sale"))
    G.fire("AUCTION_CANCELED", 70) eq(OneButtonGoldCharDB.returning[5], 100, what("counted once"))
  end

  do -- a count
    G.start() G.unanswered = true G.fire("AUCTION_HOUSE_SHOW") G.second() eq(G.asked, 1, "asked")
    pass() eq(G.ns.Auction.Counted(), not waits, what("a count holds up the plan only until then"))
    G.owned = { { 5, 40 } } G.fire("OWNED_AUCTIONS_UPDATED") G.second() eq(OneButtonGoldCharDB.listed[5], 40, what("counted"))
  end

  do -- goods from a vendor
    local C = S.flip() G.slow = true C.Run() local gold = G.gold
    pass() eq(text():find("^Buying") ~= nil, waits, what("vendor goods"))
    G.fire("MERCHANT_UPDATE") eq(G.gold, gold, what("not bought again by itself"))
    G.add(5, 20) eq(S.line().toPost, 20, what("they count when they come"))
  end
end
