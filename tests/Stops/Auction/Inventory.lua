-- Exercises which auctions the Auction House tracks.
local G, S = ...
local eq = G.eq
local line, said, arrive, flip, bought = S.line, S.said, S.arrive, S.flip, S.bought
local C

---------------------------------------------------------------- our running auctions
do
  local function listed(n, what) eq(OneButtonGoldCharDB.listed[5], n, what) end
  local function own(...) G.owned = { ... } G.fire("OWNED_AUCTIONS_UPDATED") G.second() end -- the answer to our request
  local function selling(...) C = flip() G.fire("AUCTION_HOUSE_SHOW") G.second() own(...) end
  local function posted() C = bought() arrive(5) end
  local function notice(id) G.fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", Enum.AuctionHouseNotification.AuctionExpired, "Auction expired: Item5", id) end

  selling({ 5, 40 }, { 5, 10 }, { 5, 30, sold = true }) listed(50, "active only, summed") C.MakePlan() eq(line().left, 50, "a new plan leaves them out")
  selling({ 5, 100 }) C.MakePlan() eq(#C.Lines(), 0, "enough on sale")
  selling({ 5, 40 }) G.partial = true own() listed(40, "an incomplete answer keeps the old count") G.partial = false G.second() listed(nil, "read once complete")
  selling({ 5, 40 }) G.partial = true own() local first = G.asked G.clock = G.clock + G.ns.ANSWER G.second() eq(G.asked, first + 1, "asked again when the rest never comes") G.partial = false
  do -- a complete answer that comes late is read, not asked for again
    C = flip() G.unanswered = true G.fire("AUCTION_HOUSE_SHOW") G.second() local asked = G.asked
    G.clock, G.unanswered = G.clock + G.ns.ANSWER, false own({ 5, 40 }) listed(40, "a late answer counts") eq(G.asked, asked, "without asking again")
  end
  selling({ 5, 40 }) own() listed(nil, "a complete empty list clears the count")

  G.start() G.throttled = true G.fire("AUCTION_HOUSE_SHOW") G.second() eq(G.asked, 0, "throttled")
  G.throttled = false G.second() G.second() eq(G.asked, 1, "asked once")
  G.fire("AUCTION_HOUSE_AUCTION_CREATED", 1) G.second() G.second() eq(G.asked, 2, "again after a post")
  G.start() G.fire("AUCTION_HOUSE_SHOW") G.fire("AUCTION_HOUSE_CLOSED") G.second() eq(G.asked, 0, "not with the Auction House closed")

  G.start() G.unanswered = true G.fire("AUCTION_HOUSE_SHOW") G.second()
  G.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
  G.owned, G.unanswered = { { 5, 40 } }, false -- a new query can now retrieve the list
  G.clock = G.clock + G.ns.ANSWER - 1 G.second() eq(G.asked, 1, "still allows time for the first answer")
  G.clock = G.clock + 1 G.second()
  listed(40, "recounts after a lost owned-auctions answer without reopening")
  eq(G.asked, 2, "one retry recovered the count")

  selling({ 5, 40 }) G.unanswered = true G.ns.Auction.Recount() G.second()
  local inFlight = G.asked
  for _ = 1, 3 do G.fire("AUCTION_HOUSE_AUCTION_CREATED", 1) G.second() end
  eq(G.asked, inFlight, "dirty events do not send overlapping owned requests")
  eq(G.ns.Auction.MustCount(), true, "another count still has priority over background prices")
  eq(G.ns.Auction.Counted(), false, "the dirty count does not release planning early")
  own({ 5, 20 }) listed(40, "an invalidated answer does not replace the old count")
  eq(G.asked, inFlight + 1, "one fresh query after the stale answer")
  own({ 5, 15 }) listed(15, "the clean answer counts")
  eq(G.asked, inFlight + 1, "no more queries needed")

  local function value(copper, what) eq(select(2, G.ns.Ledger.Coming()), copper, what) end
  posted() C.Run() eq(#G.posted, 1, "posted") listed(100, "counts at once")
  value(95000, "the new post is valued after the cut even before a recount")
  G.fire("AUCTION_HOUSE_CLOSED") G.login() value(95000, "leaving before the recount keeps that value")
  selling({ 5, 40, total = 1000 }, { 5, 60, total = 800 })
  value(83600, "active asks are counted after exactly one cut, weighted by quantity")

  posted() C.Run() G.second() own({ 5, 100 }) listed(100, "not twice")
  G.fire("AUCTION_HOUSE_CLOSED") G.login() listed(100, "after a reload")
  posted() G.second() local before = G.asked C.Run() G.second() eq(G.asked, before + 1, "asked after the goods left the bags") own({ 5, 100 }) listed(100, "once")

  selling({ 5, 40 }) G.throttled = true G.fire("AUCTION_HOUSE_AUCTION_CREATED", 1) own({ 5, 40 })
  before = G.asked G.throttled = false G.second() eq(G.asked, before + 1, "an answer does not replace a request that still waits")
  selling({ 5, 40 }) before = G.asked G.fire("AUCTION_CANCELED", 1) G.second() eq(G.asked, before + 1, "asked after a cancelled auction") own() listed(nil, "gone")
  posted() C.Run() own({ 5, 100 })
  G.inbox = { { kind = "expired", id = 5, n = 100 } }
  G.fire("AUCTION_HOUSE_AUCTIONS_EXPIRED", 1)
  notice(1) G.second() -- even if the answer still contains the expired row
  local stale = OneButtonGoldCharDB.listed[5]
  C_AuctionHouse.CancelAuction(1) -- the native list still allows clicking the stale row
  G.fire("AUCTION_HOUSE_AUCTIONS_EXPIRED", 1)
  own()
  C.MakePlan()
  eq(line() and line().left or 0, 0, "new plan does not buy goods already waiting in expired mail")
  eq(stale, nil, "a stale answer cannot add expired stock back to listings")
  eq(OneButtonGoldCharDB.expired[5], 100, "both notifications and a stale row do not count twice")
  eq(G.ns.AtWork(), 5000, "their cost still counts before collection")
  G.fire("AUCTION_HOUSE_CLOSED") C = G.login()
  eq(OneButtonGoldCharDB.returning[5], nil, "the already expired row does not also count as cancelled")
  G.has(S.text(), "Collect your returned goods", "the expired mail trip survives reload")
  eq(G.ns.AtWork(), 5000, "their saved cost still counts")
  G.slots = 0 G.openMail() G.closeMail()
  eq(OneButtonGoldCharDB.expired[5], 100, "a full inbox scan retains mail left there")
  G.inbox, G.hidden = {}, 1 G.openMail() G.closeMail()
  eq(OneButtonGoldCharDB.expired[5], 100, "an incomplete inbox cannot disprove the return")
  G.hidden = 0 G.openMail() G.closeMail()
  eq(OneButtonGoldCharDB.expired[5], nil, "a full empty inbox clears uncollected returns")

  for _, first in ipairs({ "cancelled", "expired", "unseen" }) do
    posted() C.Run() own({ 5, 30, auction = 1 }, { 5, 30, auction = 2 }, { 5, 40, auction = 3 })
    C_AuctionHouse.CancelAuction(1) G.fire("AUCTION_CANCELED", 1)
    if first ~= "unseen" then notice(2) end
    own({ 5, 40, auction = 3 }) listed(40, "one auction is still listed")
    G.fire("AUCTION_HOUSE_CLOSED")
    local char = OneButtonGoldCharDB
    local cancelled, expired = { kind = "cancelled", id = 5, n = 30 }, { kind = "expired", id = 5, n = 30 }
    G.inbox = first == "cancelled" and { cancelled, expired } or { expired, cancelled }
    eq(G.ns.ToCollect()[1].qty, first == "unseen" and 30 or 60, "mail trip groups both return kinds by item")
    eq(G.ns.ToCollect()[1].use, "back", "as goods that came back")
    G.slots = 0 G.openMail() -- track them without automatic loot
    G.slots, G.looted = 10, 1 G.deliver() G.fire("MAIL_INBOX_UPDATE")
    eq(char.returning[5], first ~= "cancelled" and 30 or nil, "expiry does not consume cancelled stock")
    eq(char.expired[5], first == "cancelled" and 30 or nil, "cancellation does not consume expired stock")
    listed(40, "collecting one return leaves the active auction alone")
    G.looted = 1 G.deliver() G.fire("MAIL_INBOX_UPDATE") G.closeMail()
    eq(G.ns.Returning(5), 0, "both returns are now in the bags")
    eq(G.ns.AtWork(), 5000, "bags and remaining auction count once")
  end

  for _, kind in ipairs({ "expired", "seller" }) do -- the mail tells of auctions that ended since the last count
    posted() C.Run() G.fire("AUCTION_HOUSE_CLOSED") listed(100, "on sale")
    G.inbox = { { kind = kind, id = 5, n = 30, cash = 28500, bid = 30000 } } G.fire("MAIL_SHOW") C.Run() G.deliver() listed(70, kind .. ": no longer on sale")
  end

  -- The plan of a visit waits for the count of our auctions, but not for ever.
  for _, mode in ipairs({ "answered", "unanswered", "throttled", "repeated" }) do
    local answer = mode == "answered"
    bought() line().toPost, G.bag[5] = 0, 0 G.scanner(false) OneButtonGoldCharDB.listed = { [5] = 77 }
    G.unanswered, G.throttled = true, mode == "throttled" local plan = OneButtonGoldCharDB.plan
    G.fire("AUCTION_HOUSE_SHOW") G.second() eq(OneButtonGoldCharDB.plan, plan, "not with the old count")
    if answer then own()
    else
      for _ = 1, 5 do
        G.clock = G.clock + 2
        if mode == "repeated" then G.fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION") end
        G.second()
      end
    end
    eq(OneButtonGoldCharDB.plan ~= plan, true, "planned after a count that was " .. mode) listed(not answer and 77 or nil, "the count it used") G.unanswered = nil
    if G.throttled then
      eq(G.asked, 0, "no request sent while throttled")
      G.throttled = false G.second() eq(G.asked, 1, "still asks when the game is ready")
    end
    if mode == "repeated" then
      eq(G.asked, 2, "the notifications coalesce into one retry at the existing deadline")
      own({ 5, 15 }) listed(15, "an answer after the deadline still counts")
    elseif mode == "unanswered" then
      G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW")
      plan = OneButtonGoldCharDB.plan G.unanswered = true G.second()
      eq(OneButtonGoldCharDB.plan, plan, "the next visit waits even when the previous count timed out")
      own({ 5, 15 }) listed(15, "uses the new answer")
      eq(OneButtonGoldCharDB.plan ~= plan, true, "planned again with the new count")
    end
  end
end

-- The neutral Auction House has a bigger cut and other prices: nothing is scanned, looked up, bought or posted there.
for _, side in ipairs({ "Alliance", false }) do
  C = G.start() S.planCraft() C.Lines()[1].toPost, G.bag[3] = 5, 5
  G.scanner(true) local before = OneButtonGoldCharDB.scanned G.side = side or nil G.fire("AUCTION_HOUSE_SHOW") G.second()
  eq(said("The neutral Auction House has different prices. Use your faction's Auction House for this plan."), true, "where to go instead")
  C.Scan() eq(G.scans, 0, "not scanned")
  eq(#G.searches, 0, "nothing looked up") C.Run() eq(#G.posted + G.started, 0, "nothing posted or bought")
  eq(OneButtonGoldCharDB.scanned, before, "nor noted")
  eq(OneButtonGoldCharDB.spots.Auctioneer, nil, "its place is not learned")
  G.fire("AUCTION_HOUSE_CLOSED") C.Lines()[1].toPost, G.side = 0, "Horde"
  G.fire("AUCTION_HOUSE_SHOW") G.second() eq(G.scans, 1, "our own is scanned again after it")
  G.finish() eq(OneButtonGoldCharDB.scanned, G.clock, "and noted")
end
