-- Exercises posting goods at the Auction House.
local G, S = ...
local eq, has = G.eq, G.has
local text, line, entry, arrive, logged = S.text, S.line, S.entry, S.arrive, S.logged
local ask, bought, materials, find = S.ask, S.bought, S.materials, S.find
local two = S.two
local C

---------------------------------------------------------------- posting
C = bought() -- not a commodity
G.items[5] = true G.market[5] = { { 900, 1 }, { 800, 1 }, { 950, 1 } }
G.fire("AUCTION_HOUSE_SHOW") has(S.checking(), "Checking Item5") G.results(5)
has(text(), "Post 100 Item5 at 799c") has(C.NextStep().about, "Cheapest now: 800c") C.Run()
eq(G.posted[1].how, "item", "posted as an item") eq(G.posted[1][3], 799, "just below the lowest buyout") eq(line().toPost, 0, "all posted")

for _, how in ipairs({ "commodity", "item" }) do -- Blizzard asks to confirm the post
  C = bought()
  G.items[5], G.asks = how == "item" or nil, true
  arrive(5) C.Run()
  eq(G.cached[how], 1, "handed to Blizzard's " .. how .. " frame") eq(line().toPost, 100, "not posted until it leaves the bags")
  G.warnPost()
  eq(text(), "Review the Auction House warning", "the player must act in the native popup")
  has(C.NextStep().about, "Accept or cancel the post in the popup.")
  G.clock = G.clock + G.ns.ANSWER + 1 G.acceptPost()
  S.lookUp(5) -- the warning closed, but the server has not changed the bags
  has(text(), "Posting 100 Item5")
  C.Run() eq(#G.posted, 1, "no second post after late acceptance")
  G.finishPost() eq(line().toPost, 0, "posted once confirmed")
  eq(OneButtonGoldCharDB.listed[5], 100, "the late post is counted once")
end

bought() ask() G.warnPost()
G.clock = G.clock + G.ns.ANSWER + 1
G.fire("AUCTION_HOUSE_SHOW_ERROR", 24) -- unrelated FavoritesMaxed, not a post refusal
eq(text(), "Review the Auction House warning", "the warning has no timeout")
G.ns.Core.Run() eq(#G.posted, 1, "cannot offer a second post over the native confirmation")
G.acceptPost() G.finishPost()
eq(line().toPost, 0, "late native confirmation still counts")

do -- the player confirms a post of goods that are not in the plan: nothing of ours to wait for
  bought() G.asks = true G.fire("AUCTION_HOUSE_SHOW") local loc = { id = 2 }
  C_AuctionHouse.PostCommodity(loc, 2, 1, 900) AuctionHouseFrame.CommoditiesSellFrame:CachePendingPost(loc, 2, 1, 900)
  G.warnPost() G.acceptPost() S.lookUp(5) has(text(), "Post 100 Item5")
end

for _, how in ipairs({ "commodity", "item", "bid" }) do -- goods of the plan, posted by hand in Blizzard's window: counted as ours
  bought() G.items[5], G.asks = how ~= "commodity" or nil, true arrive(5) OneButtonGoldDB.deposit[5] = nil
  if how == "commodity" then C_AuctionHouse.PostCommodity({ id = 5 }, 2, 60, 900)
  else C_AuctionHouse.PostItem({ id = 5 }, 2, 60, how == "bid" and 900 or nil, how == "item" and 900 or nil) end
  eq(OneButtonGoldDB.deposit[5], 1, "its deposit, lost when they expire")
  has(text(), "Posting 60 Item5", "not offered twice") eq(line().toPost, 100, "not before they leave the bags")
  G.add(5, -60) eq(line().toPost, 40, "the rest is still to post") eq(OneButtonGoldCharDB.listed[5], 60, "on sale")
  eq(select(2, G.ns.Ledger.Coming()), 51300, how .. " posted by hand is already valued after the cut")
  eq(OneButtonGoldCharDB.posted.Item5.cost, 3000, "at what they cost, for the profit")
  eq(entry("posted").unit, how ~= "bid" and 900 or nil, "the log only records the buyout")
end

bought() ask() G.warnPost()
G.clock = G.clock + G.ns.ANSWER + 1 G.postWarning = nil
S.lookUp(5) has(text(), "Post 100 Item5")

do -- Blizzard's Cancel or Escape dismisses the warning without confirming the post.
  bought() ask() G.warnPost() has(text(), "Review the Auction House warning")
  G.dismissPost()
  has(text(), "Post 100 Item5", "the player can retry without waiting for a bag change that won't happen")
  G.add(5, -1)
  eq(OneButtonGoldCharDB.listed[5], nil, "the dismissed post cannot claim later bag changes")
  eq(AuctionHouseFrame.CommoditiesSellFrame.pendingPost, nil, "nor be confirmed in place of a later one")
  -- Blizzard also keeps a post of the other kind that was dismissed in its own form.
  bought() AuctionHouseFrame.ItemSellFrame.pendingPost = { {} } ask() G.warnPost() G.dismissPost()
  has(text(), "Post 100 Item5", "an older post of the other kind does not hide the dismissed one")
  bought() ask() local last = AuctionHouseFrame.CommoditiesSellFrame.pendingPost
  AuctionHouseFrame.CommoditiesSellFrame.pendingPost, AuctionHouseFrame.ItemSellFrame.pendingPost = { {} }, last
  G.warnPost() G.dismissPost() has(text(), "Post 100 Item5", "whichever kind it is")
end

do -- goods we paid for that are not to post in the plan, posted by hand: they stay in the gold at work
  local function byHand(id, n)
    G.fire("AUCTION_HOUSE_SHOW")
    local before = G.ns.AtWork()
    G.asks = true C_AuctionHouse.PostCommodity({ id = id }, 2, n, 900) G.asks = nil G.add(id, -n)
    eq(OneButtonGoldCharDB.listed[id], n, "on sale") eq(G.ns.AtWork(), before, "as much gold at work")
  end
  bought() G.bag[1] = 40 G.ns.Pay(1, 100) byHand(1, 40)
  bought() G.ns.Core.Skip(line()) byHand(5, 60) eq(G.ns.ToPost(5), 40, "skipped goods: the rest still waits")
  bought() G.bag[4] = 10 G.fire("AUCTION_HOUSE_SHOW") C_AuctionHouse.PostCommodity({ id = 4 }, 2, 10, 900)
  eq(OneButtonGoldCharDB.posted.Item4, nil, "never paid for: the player's own")
end

do -- two posts by hand, of different goods, before the first ones leave the bags: both count
  bought() G.bag[1] = 40 G.ns.Pay(1, 100) G.fire("AUCTION_HOUSE_SHOW")
  local before = G.ns.AtWork()
  G.asks = true C_AuctionHouse.PostCommodity({ id = 5 }, 2, 60, 900) C_AuctionHouse.PostCommodity({ id = 1 }, 2, 40, 900) G.asks = nil
  G.add(5, -60) has(text(), "Posting 40 Item1", "still waits for the second") G.add(1, -40)
  eq(OneButtonGoldCharDB.listed[5], 60, "the first") eq(OneButtonGoldCharDB.listed[1], 40, "the second")
  eq(line().toPost, 40, "not to post again") eq(G.ns.AtWork(), before, "as much gold at work")
end

do -- two quick posts by hand of the same goods, and one the game never answers
  local function byHand(n) G.asks = true C_AuctionHouse.PostCommodity({ id = 5 }, 2, n, 900) G.asks = nil end
  bought() G.fire("AUCTION_HOUSE_SHOW") byHand(30) byHand(20) G.add(5, -30) G.add(5, -20)
  eq(OneButtonGoldCharDB.posted.Item5.qty, 50, "both count") eq(line().toPost, 50, "the rest is still to post")
  bought() G.fire("AUCTION_HOUSE_SHOW") byHand(30) G.fire("AUCTION_HOUSE_CLOSED") G.clock = G.clock + 3600 G.add(5, -10)
  eq(OneButtonGoldCharDB.listed[5], nil, "used much later: not posted")
end

for _, refused in ipairs({ 1, 5 }) do -- two posts by hand, and the game refuses one without saying which: the other counts
  bought() G.bag[1] = 40 G.ns.Pay(1, 100) G.fire("AUCTION_HOUSE_SHOW")
  local before, other = G.ns.AtWork(), refused == 1 and 5 or 1
  G.asks = true C_AuctionHouse.PostCommodity({ id = 5 }, 2, 40, 900) C_AuctionHouse.PostCommodity({ id = 1 }, 2, 40, 900) G.asks = nil
  G.fire("AUCTION_HOUSE_POST_ERROR") G.add(other, -40)
  eq(OneButtonGoldCharDB.listed[other], 40, "on sale") eq(OneButtonGoldCharDB.listed[refused], nil, "refused") eq(G.ns.AtWork(), before, "as much gold at work")
end

do -- two quick posts of the same goods, one refused: goods used after that are not taken for the refused ones
  bought() G.fire("AUCTION_HOUSE_SHOW")
  G.asks = true C_AuctionHouse.PostCommodity({ id = 5 }, 2, 30, 900) C_AuctionHouse.PostCommodity({ id = 5 }, 2, 20, 900) G.asks = nil
  G.fire("AUCTION_HOUSE_POST_ERROR") G.add(5, -20) G.add(5, -7)
  eq(OneButtonGoldCharDB.posted.Item5.qty, 20, "only what was posted") eq(line().toPost, 80, "the refused ones are still to post")
end

do -- a post that was never answered does not make a refusal on a later visit unclear
  bought() G.bag[1] = 40 G.ns.Pay(1, 100) G.fire("AUCTION_HOUSE_SHOW")
  G.asks = true C_AuctionHouse.PostCommodity({ id = 1 }, 2, 40, 900) G.fire("AUCTION_HOUSE_CLOSED") G.clock = G.clock + 3600
  G.fire("AUCTION_HOUSE_SHOW") C_AuctionHouse.PostCommodity({ id = 5 }, 2, 60, 900) G.asks = nil
  G.fire("AUCTION_HOUSE_POST_ERROR") G.add(5, -7)
  eq(OneButtonGoldCharDB.listed[5], nil, "used after the refusal: not posted")
end

do -- the refused one of two posts is given up first: the goods of the other still count when they leave after closing
  bought() G.bag[1] = 40 G.ns.Pay(1, 100) G.fire("AUCTION_HOUSE_SHOW")
  G.asks = true C_AuctionHouse.PostCommodity({ id = 1 }, 2, 40, 900) G.clock = G.clock + 8
  C_AuctionHouse.PostCommodity({ id = 5 }, 2, 60, 900) G.asks = nil G.fire("AUCTION_HOUSE_POST_ERROR")
  G.clock = G.clock + 3 G.fire("AUCTION_HOUSE_CLOSED") G.add(5, -60)
  eq(OneButtonGoldCharDB.listed[5], 60, "posted") eq(line().toPost, 40, "the rest") eq(OneButtonGoldCharDB.listed[1], nil, "refused")
end

do -- bought for less than planned: the profit counts what they really cost
  C = bought() line().unitCost, OneButtonGoldCharDB.paid[5] = 50, 41
  arrive(5) C.Run() eq(OneButtonGoldCharDB.posted.Item5.cost, 4100, "100 at 41")
end

bought() -- nobody else sells it, then one absurd listing, then one just below our floor
G.market[5] = {} arrive(5) has(text(), "at 1000c") G.fire("AUCTION_HOUSE_CLOSED")
G.market[5] = { { 99999, 1 } } arrive(5) has(text(), "at 1500c") G.fire("AUCTION_HOUSE_CLOSED")
G.market[5] = { { 53, 1 } } arrive(5) has(text(), "at 53c") G.fire("AUCTION_HOUSE_CLOSED")
G.market[5] = { { 52, 5 } } arrive(5) has(text(), "Nothing to do now")
-- The window shows the same loss.
eq(line().held ~= nil, true, "held below cost") has(entry("held").why, G.ns.Money(line().held))
eq(logged("held", "Would lose"), true, "says why") eq(#G.posted, 0, "nothing posted")
eq(S.phase("post"), nil, "nothing to post now") eq(S.phase("keep")[1].line, line(), "listed to keep") eq(S.phase("keep")[1].kept, "sale", "for a sale later")
for _, p in ipairs(G.ns.Core.Phases()) do if p.key == "keep" then eq(p.label, "Keep", "named like the other steps") end end
G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") eq(line().held, nil, "looks again on the next visit")
eq(S.phase("post")[1].line, line(), "to post again") eq(S.phase("post")[1].kept, nil, "what is posted is not kept") eq(S.phase("keep"), nil, "no longer kept")

bought() -- soulbound goods cannot be posted
G.bound[5] = true G.fire("AUCTION_HOUSE_SHOW") text() eq(#G.searches, 0, "no lookup for bound goods")
eq(line().toPost, 0, "no longer to post") eq(text():find("to post"), nil, "not sent here again") G.fire("AUCTION_HOUSE_CLOSED") eq(text():find("to post"), nil, "nor from elsewhere")

C = bought() G.bag[5], G.bank[5], G.bound[5] = 1, 100, true -- one was worn, the goods to post are in the bank
has(text(), "Get 100 Item5 from your bank") eq(C.GoesOn(), false, "nothing here to post")

C = bought() G.unknownPost = 5 arrive(5)
C.Run() eq(#G.posted, 0, "no post until item data tells whether it is a commodity")
eq(line().toPost, 100, "goods are still to post")
has(C.NextStep().about, "Waiting for item data")
G.unknownPost = nil S.lookUp(5) has(text(), "Post 100 Item5") C.Run()
eq(G.posted[1].how, "commodity", "posted in the right form once known")

for why, set in pairs({ -- goods the game does not let us post: the log says why, once
  ["The game has no item data"] = function() G.unknownPost = 5 end, ["The game says none can be posted"] = function() G.available = 0 end,
}) do
  bought() set() arrive(5) has(G.ns.Core.NextStep().about, "Waiting for item data")
  local function said() local n = 0 for _, e in ipairs(OneButtonGoldCharDB.log) do if e.kind == "held" and e.why == why then n = n + 1 end end return n end
  eq(said(), 0, "not while it may still come") G.clock = G.clock + G.ns.ANSWER G.second() text() eq(said(), 1, why)
  eq(text():find("Go to the Auction House"), nil, "we are there")
  local logged = G.ns.logged G.second() text() eq(G.ns.logged, logged, "once per visit")
  G.unknownPost, G.available = nil, nil S.lookUp(5) has(text(), "Post 100 Item5", "posted as soon as it can be")
end

C = two(true) G.fire("MERCHANT_CLOSED") G.scanner(false)
local first, second = C.Lines()[1], C.Lines()[2]
first.toPost, G.bag[first.output], second.toPost, G.bag[second.output] = 10, 10, 20, 20
G.unknownPost = first.output
local oldPlan = OneButtonGoldCharDB.plan
arrive(second.output) has(text(), "Post 20 Item" .. second.output) C.Run()
eq(G.posted[1][1], second.output, "the known product posts first")
has(C.NextStep().about, "Waiting for item data")
G.clock = G.clock + G.ns.ANSWER G.second()
eq(OneButtonGoldCharDB.plan == oldPlan, false, "the visit plans after the wait expires")
eq(#G.posted, 1, "never posted the unknown product")
G.unknownPost = nil G.second() G.results(first.output)
has(text(), "Post 10 Item" .. first.output)

bought() -- goods that arrive while a post is on its way do not hide part of it
ask()
G.add(5, 10) G.add(5, -100)
eq(line().toPost, 0, "all 100 were posted")

C = bought() -- a new plan while a post is on its way
ask()
C.MakePlan() G.add(5, -100)
for _, l in ipairs(C.Lines()) do eq(l.toPost, 0, "a new plan does not forget the post") end

C = bought() -- a second click while the first post is on its way
ask()
has(text(), "Posting ") C.Run() eq(#G.posted, 1, "posted once")
G.clock = G.clock + 10 has(S.checking(), "Checking Item5") -- no answer: offered again

do -- two bag updates can account for the same post
  C = bought() ask()
  G.add(5, -40)
  eq(line().toPost, 60, "the first bag update accounts for 40")
  C.Run() eq(#G.posted, 1, "do not post the other 60 while they are still leaving")
  G.add(5, -60)
  eq(line().toPost, 0, "all goods were posted")
  eq(OneButtonGoldCharDB.listed[5], 100, "counted once")
end

bought() ask() has(text(), "Posting ") G.fire("AUCTION_HOUSE_POST_ERROR") has(S.checking(), "Checking Item5") -- refused: offered again at once
G.add(5, -1) -- a refused post never removed stock, but the player still can
eq(OneButtonGoldCharDB.listed[5], nil, "a refused post cannot credit a later bag loss")

for _, earlyBags in ipairs({ true, false }) do -- Blizzard can refuse the rest of an item multisell
  bought() G.items[5] = true ask()
  G.fire("AUCTION_MULTISELL_START", 100)
  if earlyBags then G.add(5, -40) end
  G.fire("AUCTION_MULTISELL_UPDATE", 40, 100)
  G.fire("AUCTION_MULTISELL_FAILURE")
  if not earlyBags then G.add(5, -40) end
  G.add(5, -10)
  eq(OneButtonGoldCharDB.listed[5], 40, "an unrelated bag loss is not part of the refused remainder")
  eq(line().toPost, 60, "the failure keeps already-posted goods accounted for")
end

bought() ask() G.fire("AUCTION_HOUSE_SHOW_ERROR", 24) -- FavoritesMaxed, not a post refusal
G.add(5, -100)
eq(OneButtonGoldCharDB.listed[5], 100, "an unrelated auction error does not lose a successful post")
eq(OneButtonGoldCharDB.posted.Item5.qty, 100, "the posted cost is tracked too")
eq(line().toPost, 0, "nothing left to post")

for _, cheap in ipairs({ { 40, 1 }, { 40, 30, 30 } }) do -- one cheap unit, then our own cheap ones
  bought()
  G.market[5] = { cheap, { 1000, 50 } } arrive(5)
  has(text(), "Post 100 Item5 at 1000c")
end

---------------------------------------------------------------- posting limits

local function listed(market, item) C = bought() G.items[5] = item G.market[5] = market arrive(5) return text() end

has(listed({ { 40, 6 }, { 1000, 500 } }), "at 1000c") -- 6 of 506 are cheap
has(listed({ { 40, 4 }, { 1000, 10 } }), "at 1000c") -- 4 cheap ones against our 100
has(listed({ { false, 1 }, { 900, 1 } }, true), "at 899c") -- only a bid
has(listed({ { 900, 1, true }, { 950, 1 } }, true), "at 900c") -- never below our own
has(listed({ { 900, 1, true }, { 900, 1 } }, true), "at 899c") -- someone else asks the same as we do
has(listed({ { 53, 1 } }, true), "at 53c") -- never below cost
has(listed({ { 40, 30, true }, { 1000, 50 } }, true), "at 999c") -- our own
listed({ { 40, 30 }, { 1000, 50 } }, true) eq(line().held ~= nil, true, "not our own") text() text()
local holds = 0
for _, e in ipairs(OneButtonGoldCharDB.log) do if e.kind == "held" then holds = holds + 1 end end
eq(holds, 1, "says it once")
bought() line().unitCost, G.market[5] = 2000, {} arrive(5) text() -- the usual price is below our cost
eq(line().held ~= nil, true, "held") eq(#G.posted, 0, "never below cost")

bought() G.locked[5] = true G.fire("AUCTION_HOUSE_SHOW") text() eq(#G.searches, 0, "no lookup for locked goods") eq(line().toPost, 100, "but still to post")
C = bought() G.available = 40 arrive(5) has(text(), "Post 40 of 100 Item5") local asked = #G.searches C.Run() eq(line().toPost, 60, "the rest is still to post")
has(text(), "Post 40 of 60 Item5") eq(#G.searches, asked, "at the price we just looked up")
G.add(5, -1) -- the player destroys one of the remaining goods, not another auction
eq(OneButtonGoldCharDB.listed[5], 40, "a later bag loss is not a new auction")
C = bought() G.available = 0 arrive(5) eq(C.NextStep().run, nil, "nothing can be posted")
C = bought() G.bag[5] = 130 G.asks = true arrive(5) has(text(), "Post 100 Item5") -- 30 are the player's own
C.Run() G.add(5, -130) eq(line().toPost, 0, "never negative")
eq(OneButtonGoldCharDB.listed[5], 100, "a combined bag update never credits more than we posted")

C = two() G.fire("MERCHANT_CLOSED") -- one product at a time
find(3).toPost, G.bag[3], find(5).toPost, G.bag[5] = 10, 10, 20, 20 G.market[5] = { { 10, 500 } }
arrive(5) has(S.checking(), "Checking Item3")
G.results(3) has(text(), "Post 10 Item3") eq(find(5).held ~= nil, true, "Item5 is held") C.Run() eq(find(3).toPost, 0, "posted") eq(find(5).toPost, 20, "the other is untouched")
materials() line().toPost, G.bag[3] = 10, 10 has(S.checking(), "Checking Item3") -- posting comes before buying
C = materials() C.Run() line().toPost, G.bag[3] = 10, 10 has(text(), "Getting final price") -- but not before a pending purchase

bought() -- leaving without confirming the post
ask() G.fire("AUCTION_HOUSE_CLOSED")
arrive(5) has(text(), "Post 100 Item5") eq(line().toPost, 100, "still to post")

C = bought() -- the new plan has its own line for goods that are being posted
OneButtonGoldDB.sales["PvP Horde"].Item5 = { sold = 100, expired = 0, priced = 0, at = G.clock, since = G.clock } ask()
C.MakePlan() eq(#C.Lines(), 1, "one line") eq(line().left, 100, "more to buy") eq(line().toPost, 100, "goods kept")
G.add(5, -100) eq(line().toPost, 0, "posted") eq(line().left, 100, "still to buy")
