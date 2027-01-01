-- Exercises lookup requests for current Auction House listings.
local G, S = ...
local eq, has = G.eq, G.has
local text, materials = S.text, S.materials
local C

materials() -- results for another item, or when nothing was asked
G.market[2], G.items[4], G.market[4] = { { 1, 9999 } }, true, { { 1, 9999 } } G.fire("AUCTION_HOUSE_CLOSED")
G.results(1) G.results(2) G.results(4)
G.fire("AUCTION_HOUSE_SHOW") text() G.results(2) has(S.checking(), "Checking Item1") G.results(4) has(S.checking(), "Checking Item1")
G.results(1) has(text(), "Buy 200 Item1, 20000c")
G.clock = G.clock + 29 has(text(), "Buy 200 Item1") eq(#G.searches, 2, "listings are good for 30 seconds")
G.clock = G.clock + 1 has(S.checking(), "Checking Item1") eq(#G.searches, 3, "then looked up again")

for _, busy in ipairs({ "throttled", "loading" }) do -- the server is not ready for a lookup
  materials() G.fire("AUCTION_HOUSE_CLOSED") G[busy] = true G.fire("AUCTION_HOUSE_SHOW")
  has(S.checking(), "Checking Item1") eq(#G.searches, 1, "no lookup while " .. busy)
  G[busy] = false text() eq(#G.searches, 2, "looked up as soon as possible")
end

do -- item data that loads wakes the window only for the item we wait for, once, and never during a scan
  C = materials() G.fire("AUCTION_HOUSE_CLOSED") G.loading = true G.fire("AUCTION_HOUSE_SHOW") has(S.checking(), "Checking Item1")
  local looks, scanning = 0, C.Scanning
  G.ns.UI = { Refresh = function() looks = looks + 1 end }
  G.fire("ITEM_KEY_ITEM_INFO_RECEIVED", 2) eq(looks, 0, "data of another item")
  C.Scanning = function() return true end G.fire("ITEM_KEY_ITEM_INFO_RECEIVED", 1) eq(looks, 0, "not during a scan") C.Scanning = scanning
  G.fire("ITEM_KEY_ITEM_INFO_RECEIVED", 1) eq(looks, 1, "data of the item we wait for")
  G.fire("ITEM_KEY_ITEM_INFO_RECEIVED", 1) eq(looks, 1, "only once")
  G.ns.UI, G.loading = nil, false
end

-- The game can count a search row before its data is available. Do not use only part of the list.
C = materials()
G.market[1] = { { 100, 100 }, false, { 105, 100 } }
G.results(1)
has(S.checking(), "Checking Item1") eq(C.NextStep().run, nil, "missing commodity row: no quote from incomplete prices")
G.market[1][2] = { 101, 100 } G.results(1)
has(text(), "Buy 200 Item1, 20100c")

C = S.bought()
G.items[5] = true G.market[5] = { { 900, 1 }, false, { 950, 1 } }
G.fire("AUCTION_HOUSE_SHOW") text() G.results(5)
has(S.checking(), "Checking Item5") eq(C.NextStep().run, nil, "missing item row: do not match an incomplete list")
G.market[5][2] = { 800, 1 } G.results(5)
has(text(), "Post 100 Item5 at 799c")

-- Prices we need soon are asked while the first one is still awaited, and an answer is kept for its turn.
do
  local function two()
    S.two() G.fire("MERCHANT_CLOSED") G.market[5], G.market[3] = { { 1000, 50 } }, { { 1000, 50 } }
    for _, l in ipairs(G.ns.Core.Lines()) do l.left, l.toPost = 0, 5 G.bag[l.output] = 5 end
    return G.ns.Core.Lines()[1].output, G.ns.Core.Lines()[2].output
  end
  local first, second = two() G.fire("AUCTION_HOUSE_SHOW") text() eq(#G.searches, 1, "our auctions are counted before any price we need later") G.second() text()
  eq(#G.searches, 2, "both at once") eq(G.searches[1], first, "what we need now goes first") for _ = 1, 3 do text() end eq(#G.searches, 2, "once each")
  G.results(second) has(text(), "1 of 2: Post 5 Item" .. second, "what has a price does not wait for the rest")
  G.results(first) has(text(), "Post 5 Item" .. first, "each answer belongs to its own item")
  G.throttled = true eq(G.ns.Core.NextStep().run, nil, "no click while the game is busy") G.throttled = false eq(G.ns.Core.NextStep().run ~= nil, true, "then it can be clicked")
  G.ns.Core.Run() has(text(), "Post 5 Item" .. second, "no wait for the second") eq(#G.searches, 2, "nor another lookup")
  G.clock = G.clock + 30 has(S.checking(), "Checking Item" .. second, "an old answer does not count") eq(#G.searches, 3, "asked again")
  first = two() G.throttled = true G.fire("AUCTION_HOUSE_SHOW") text() eq(#G.searches, 0, "the game is busy")
  G.throttled = false G.second() text() eq(#G.searches, 2, "then both") G.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED") text() eq(G.searches[3], first, "a dropped one is asked again")
  eq(G.searches[4], second, "retry the discarded background request while the first price is still pending")
  G.results(second) eq(G.ns.Auction.Known("post", second) ~= nil, true, "the recovered background price is kept")
  G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") G.second() text() eq(#G.searches, 6, "a new visit starts over")
  first, second = two() G.fire("AUCTION_HOUSE_SHOW") text() G.second() text()
  eq(G.searches[1], first, "the focused request was sent first")
  G.throttled = true G.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED") G.results(second)
  eq(G.ns.Auction.Known("post", second) ~= nil, true, "a reply to an undropped request still counts")
  G.results(first) has(text(), "Post 5 Item" .. first) eq(G.ns.Core.NextStep().run, nil, "the post still waits until the game is ready")
  two() G.fire("AUCTION_HOUSE_SHOW") G.ns.Core.Lines()[2].held = 5 text() G.second() text() eq(#G.searches, 1, "goods on hold are not looked up ahead")
  -- no answers at all: both waits run at the same time
  first, second = two() G.fire("AUCTION_HOUSE_SHOW") text() G.second() text() eq(#G.searches, 2, "both asked")
  G.clock = G.clock + 5 text() eq(#G.searches, 4, "both once more") G.clock = G.clock + 4 has(S.checking(), "Checking Item" .. first)
  G.clock = G.clock + 1 has(text(), "Post 5 Item" .. first, "10 seconds in all") local asked = #G.searches
  G.ns.Core.Run() has(text(), "Post 5 Item" .. second, "not 10 more for the second") eq(#G.searches <= asked + 1, true, "still asks for it")
  -- the game was busy: the rest is asked as soon as it is ready, not at the next look
  two() G.fire("AUCTION_HOUSE_SHOW") text() local ready, counted = C_AuctionHouse.IsThrottledMessageSystemReady, G.asked
  C_AuctionHouse.IsThrottledMessageSystemReady = function() return G.asked == counted end -- busy once our auctions are asked for
  G.second() text() eq(#G.searches, 1, "one at a time")
  C_AuctionHouse.IsThrottledMessageSystemReady = ready G.ns.UI = { Refresh = text } -- the window looks again
  G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") G.ns.UI = nil eq(#G.searches, 2, "at once")
  -- The game knows the stock can post, but its first search key has not loaded.
  first, second = two()
  local info = C_AuctionHouse.GetItemKeyInfo
  C_AuctionHouse.GetItemKeyInfo = function(k) if k.itemID ~= first then return info(k) end end
  G.fire("AUCTION_HOUSE_SHOW") text() G.second() text()
  eq(#G.searches, 1, "a missing search key does not prevent asking for a different item")
  eq(G.searches[1], second, "asked for the item whose data loaded")
  G.results(second)
  has(text(), "Post 5 Item" .. second, "the first still waits, with no price borrowed from the second")
  C_AuctionHouse.GetItemKeyInfo = info
  -- Several requests wait at once, and the game takes one at a time: the click, what the next step needs, the count, then prices for later.
  first, second = two()
  local sent, taken = {}, false
  local function log(name, what)
    local send = C_AuctionHouse[name]
    C_AuctionHouse[name] = function(...) sent[#sent + 1], taken = what or "price " .. (...).itemID, true return send(...) end
  end
  log("SendSearchQuery") log("QueryOwnedAuctions", "count") log("PostCommodity", "click")
  C_AuctionHouse.IsThrottledMessageSystemReady = function() return not taken end
  local function free() taken = false G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") G.frameEnds() text() end
  G.fire("AUCTION_HOUSE_SHOW") text() for _ = 1, 3 do free() end
  eq(table.concat(sent, ", "), ("price %d, count, price %d"):format(first, second), "what is needed now, the count, then what is for later")
  G.results(first) text() G.ns.Auction.Recount() sent = {} free() -- the window looks after each answer
  has(text(), "Post 5 Item" .. first) eq(#sent, 0, "the count leaves the game free for the click")
  G.ns.Core.Run() eq(sent[1], "click", "which goes first")
  G.results(second) text() G.clock = G.clock + G.ns.ANSWER free() eq(sent[2], "count", "and the count is not forgotten")
  C_AuctionHouse.IsThrottledMessageSystemReady = ready
end

-- Every price check says what it is for and what it found.
do
  C = G.start() S.planCraft() G.fire("AUCTION_HOUSE_SHOW")
  has(C.NextStep().about, ": Does it still sell for enough?", "the product") G.results(3) has(C.NextStep().about, ": Are enough on sale at a good price?", "the material")
  G.clock = G.clock + 30 -- or the new plan would use the answers it has
  G.throttled = true C.MakePlan() text() local asked = #G.searches G.throttled = false G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") G.ns.Core.NextStep() eq(#G.searches, asked + 1, "asks when the game is ready")
  G.empty = true G.results(3) text() eq(#G.searches, asked + 2, "an empty answer is asked again") G.results(3) G.empty = nil eq(S.checking():find("Item3"), nil, "once")
  C = G.start() S.planCraft() G.bag[3], C.Lines()[1].toPost = 2, 2 G.items[3] = true
  G.fire("AUCTION_HOUSE_SHOW") has(C.NextStep().about, ": Looking up what others ask for it now", "before posting, gear too")
  local result = C_AuctionHouse.GetItemSearchResultInfo
  C_AuctionHouse.GetItemSearchResultInfo = function(key, i)
    if key.itemLevel ~= 0 then return { buyoutAmount = 5000, quantity = 50 } end
    return result(key, i)
  end
  G.fire("ITEM_SEARCH_RESULTS_UPDATED", C_AuctionHouse.MakeItemKey(3, 60)) -- the manual buy search is for one specific variant
  has(S.checking(), "Checking Item3")
  G.results(3) has(C.NextStep().about, "Cheapest now: ")
  local l = C.Lines()[1] local each = G.ns.Planner.Net(999) - l.unitCost has(text(), "Post 2 Item3 at 999c")
  has(C.NextStep().about, ("Profit if all sell: %s (%s each)"):format(G.ns.Signed(2 * each, G.ns.Rounded), G.ns.Signed(each, G.ns.Rounded)))
end

do -- an empty answer is asked again on each visit, also when the last one ended before the second answer
  materials() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") text()
  G.empty = true G.results(1) text() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") text()
  local asked = #G.searches G.results(1) text() eq(#G.searches, asked + 1, "asked again on the new visit") G.empty = nil
end
