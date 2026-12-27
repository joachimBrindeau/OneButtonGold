-- Exercises a complete plan against the simulated game.
local G = ...
local eq, has = G.eq, G.has

local C = G.start()
local function text() return C.NextStep().text end
eq(text(), "Make a plan", "starts with a plan")
G.learn()
G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED")
C.Run() eq(#C.Lines(), 0, "asks first") eq(G.popup.MoneyInputFrame.copper, 0, "no limit yet") G.invest() eq(OneButtonGoldCharDB.limit, nil, "empty is no limit")
eq(#C.Lines(), 1, "only the learned recipe is planned")
eq(C.Lines()[1].left, 100, "batch size")
has(text(), "Buy 100 Item2 from Trader Bob")

G.fire("MERCHANT_SHOW")
eq(G.bag[2], 100, "bought when the vendor opens")
G.fire("MERCHANT_CLOSED")
has(text(), "Auction House to buy")

G.fire("AUCTION_HOUSE_SHOW")
has(C.NextStep().about, "Item3: ") has(C.NextStep().about, "Item3: ") eq(#G.searches, 1, "one lookup, not one per refresh")
G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3) has(C.NextStep().about, "Item1: ")
G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1)
has(text(), "Buy 200 Item1, 20000c") C.Run()
has(text(), "Getting final price") G.fire("COMMODITY_PRICE_UPDATED", 200, 40000)
eq(G.cancelled, 1, "a price jump cancels the purchase") eq(#G.inbox, 0, "nothing was bought")
text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1) C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 20000)
has(text(), "Confirm 200 Item1") C.Run() C.Run() eq(#G.inbox, 1, "a double click confirms once")
G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("AUCTION_HOUSE_CLOSED")
has(text(), "mailbox")

G.fire("MAIL_SHOW") C.Run() G.deliver() eq(G.bag[1], 200, "materials collected") eq(next(OneButtonGoldCharDB.mail), nil, "nothing awaited")
G.fire("MAIL_CLOSED") has(text(), "Craft 100 Item3") eq(C.NextStep().spell, "Leatherworking", "the same click opens the profession")
G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") has(text(), "Craft 100 Item3")
G.casting = "x" has(text(), "Casting x...") G.casting = nil C.Run()
G.profession = nil G.fire("TRADE_SKILL_CLOSE") eq(G.bag[3], 100, "crafted") has(text(), "Auction House to post")

G.market[3] = { { 200, 5 } } G.fire("AUCTION_HOUSE_SHOW") text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3)
C.Run() eq(#G.posted, 0, "never posts below cost") G.fire("AUCTION_HOUSE_CLOSED")
G.market[3] = { { 990, 50 } } G.fire("AUCTION_HOUSE_SHOW") text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3)
has(text(), "Post 100 Item3 at 990c") C.Run()
eq(G.posted[1][2], 100, "posted in one click") eq(C.Lines()[1].toPost, 0, "nothing left to post") G.fire("AUCTION_HOUSE_CLOSED")

G.inbox = { { kind = "seller", id = 3, n = 60 }, { kind = "expired", id = 3, n = 40 } }
G.fire("MAIL_SHOW") C.Run() G.deliver() G.fire("MAIL_CLOSED")
eq(OneButtonGoldDB.sales["PvP Horde"].Item3.sold, 60, "sales learned") eq(OneButtonGoldDB.sales["PvP Horde"].Item3.expired, 40, "expiry learned")
eq(C.Lines()[1].toPost, 40, "expired goods are posted again")

G.fire("AUCTION_HOUSE_SHOW") G.second() G.fire("OWNED_AUCTIONS_UPDATED") G.second() G.fire("AUCTION_HOUSE_CLOSED")
eq(next(OneButtonGoldCharDB.listed), nil, "sold and expired goods are no longer on sale")

-- a material that became too expensive shrinks the plan instead of being bought
G.bag = {} C.Lines()[1].toPost = 0 C.MakePlan() G.bag[2] = 500 G.market[1] = { { 500, 5000 } }
G.fire("AUCTION_HOUSE_SHOW") text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3) text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1) text()
eq(C.Lines()[1].left, 0, "plan shrank") eq(#G.inbox, 0, "nothing bought at a bad price")
has(text(), "Make a new plan") C.Run() eq(#C.Lines(), 0, "the new plan knows that Item1 is too expensive")
G.ns.Sources.Scanned() -- a new scan replaces what the checks found
-- a recipe with a long cooldown is planned once, whatever the market could take
G.market[1] = { { 100, 5000 } } G.bag = {}
GetSpellBaseCooldown = function() return 345600000 end
G.learn()
C.SetLimit(80000) C.MakePlan() eq(C.Lines()[1].left, 1, "cooldown recipe planned once")
C.Skip(C.Lines()[1], true) C.MakePlan() eq(#C.Lines(), 0, "never suggest is respected")
