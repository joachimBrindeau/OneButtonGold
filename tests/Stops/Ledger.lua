-- Exercises realized profit accounting.
local G, S = ...
local eq, has = G.eq, G.has
local line, arrive = S.line, S.arrive
local C

---------------------------------------------------------------- profit really earned
do
  local function entries() local n = 0 for _, e in ipairs(OneButtonGoldCharDB.log) do if e.kind == "sold" then n = n + 1 end end return n end
  local function earned(copper, what) eq(OneButtonGoldCharDB.earned, copper, what) end
  -- Posts n Item3 that cost this much each. They leave the bags in one or more parts.
  local function post(n, cost, parts)
    if #C.Lines() == 0 then S.planCraft() end
    local l = line()
    G.bag[3], l.left, l.toPost, l.unitCost, G.asks = n, 0, n, cost, true
    local paid = OneButtonGoldCharDB.paid
    paid[3] = cost -- as buying or crafting them does
    arrive(3) C.Run()
    l.unitCost, paid[3] = 9999, 9999 -- crafting more can change it before the goods leave the bags
    for _ = 1, parts or 1 do G.add(3, -n / (parts or 1)) end
    paid[3] = cost
    G.asks = nil G.fire("AUCTION_HOUSE_CLOSED")
  end
  local function posted(n, cost, deposit, parts, window) C = G.start(window) post(n, cost, parts) OneButtonGoldDB.deposit[3] = deposit end
  local function mail(m)
    m.id = 3 G.inbox = { m } G.fire("MAIL_SHOW") C.Run()
    local before = OneButtonGoldCharDB.earned
    G.tick() earned(before, "still in the inbox: not counted")
    G.deliver() eq(#G.inbox, 0, "collected") G.closeMail()
  end
  local function sold(n, cash, deposit, nocount) mail({ kind = "seller", n = n, cash = cash, bid = cash, deposit = deposit, nocount = nocount }) end
  local function expired(n) mail({ kind = "expired", n = n }) end

  posted(10, 200) earned(nil, "nothing sold yet") sold(4, 2000) earned(1200, "four sold")
  C = G.login() sold(6, 3000, 300) earned(2700, "after a reload, and the deposit that comes back is not profit")
  sold(5, 5000) earned(2700, "goods we did not post")
  posted(10, 200, nil, 2) sold(10, 5000) earned(3000, "goods that left the bags in two steps") sold(5, 5000) earned(3000, "each recorded once")
  posted(10, 200) sold(20, 10000) earned(3000, "only the ten we know the cost of")
  posted(10, 200) sold(10, 5000, 0, true) earned(nil, "no count: the cost is unknown")
  posted(10, 200) sold(10, 1000) earned(-1000, "a loss counts")
  posted(10, 200) post(10, 400) sold(10, 5000) earned(2000, "posted twice: the average cost") sold(10, 5000) earned(4000, "and the rest of it")

  posted(10, 200, 1) expired(10) earned(-10, "expired: the deposit is lost")
  post(10, 300) sold(10, 5000) earned(1990, "posted again: the cost counts once")
  posted(10, 200, 1) OneButtonGoldCharDB.plan.lines = {} expired(10) eq(#C.Lines(), 1, "expired, no longer in the plan: a line of its own")
  eq(line().toPost, 10, "to post again") eq(line().unitCost, 200, "at the same cost") has(S.text(), "Go to the Auction House to post")
  C.MakePlan() eq(S.find(3).toPost, 10, "also after a new plan")
  posted(10, 200, 1) line().unitCost = 50 -- a later plan prices making more, not the auction stock.
  expired(10) eq(line().unitCost, 200, "returned stock raises the posting floor of an existing cheaper line")
  posted(10, 200, 5) expired(4) earned(-20, "a lost deposit before the first sale") sold(6, 3000) earned(1780, "that loss is kept")
  posted(10, 200, 5) sold(4, 2000) expired(6) earned(1170, "a lost deposit after a sale")
  posted(10, 200, 5) expired(25) earned(-50, "only for the units we posted")
  posted(10, 200, nil) expired(10) earned(nil, "unknown deposit: not guessed")
  C = G.start() OneButtonGoldDB.deposit[3] = 5 expired(10) earned(nil, "goods we did not post") sold(5, 5000) earned(nil, "nor when they sell")
  -- A cancelled auction: the goods come back, the deposit does not.
  posted(10, 200, 5) eq(line().toPost, 0, "all posted") mail({ kind = "cancelled", n = 10 })
  eq(line().toPost, 10, "cancelled goods can be posted again") earned(-50, "the deposit is lost") eq(next(OneButtonGoldCharDB.posted), nil, "no longer on sale")
  local sales = OneButtonGoldDB.sales["PvP Horde"].Item3 eq(sales and sales.sold or 0, 0, "nothing sold") eq(sales and sales.expired or 0, 0, "a cancel does not count as unsold")
  G.inbox = { { kind = "letter", id = 3, n = 1 } } G.fire("MAIL_SHOW") C.Run() eq(G.looted, nil, "a letter is left alone")
  G.new() AUCTION_REMOVED_MAIL_SUBJECT = nil C = G.login() G.inbox = { { kind = "expired", id = 3, n = 1 } }
  G.fire("MAIL_SHOW") C.Run() G.deliver() eq(OneButtonGoldDB.sales["PvP Horde"].Item3.expired, 1, "works without the text for cancelled auctions")

  -- The item name first: a cancelled mail and an expired one are still told apart.
  G.new() AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_REMOVED_MAIL_SUBJECT = "%s: expired", "%s: cancelled" C = G.login()
  mail({ kind = "cancelled", n = 2 }) eq(OneButtonGoldDB.sales["PvP Horde"].Item3, nil, "name first: a cancel is not unsold")
  mail({ kind = "expired", n = 3 }) eq(OneButtonGoldDB.sales["PvP Horde"].Item3.expired, 3, "name first: expired is")

  -- Sold auctions count at the Auction House, before their mail. That mail does not count them again.
  local function auctions(...) G.owned = {} G.fire("AUCTION_HOUSE_SHOW") G.second() G.owned = { ... } G.fire("OWNED_AUCTIONS_UPDATED") G.second() G.fire("AUCTION_HOUSE_CLOSED") end
  local function sale(n, total, wait, auction) return { 3, n, sold = true, total = total, wait = wait, auction = auction or 7 } end
  local function units() return OneButtonGoldDB.sales["PvP Horde"].Item3 and math.floor(OneButtonGoldDB.sales["PvP Horde"].Item3.sold + 0.5) or 0 end
  posted(10, 200) auctions(sale(4, 2000, 3000), { 3, 6 }) earned(1100, "2000 minus the cut and the cost") eq(units(), 4, "four sold")
  auctions(sale(4, 2000, 2990)) earned(1100, "seen again") C = G.login() auctions(sale(4, 2000, 2990)) earned(1100, "after a reload too")
  auctions(sale(4, 2000, 2980), sale(4, 2000, 3500)) earned(2200, "another one just like it") eq(units(), 8, "eight sold")
  G.clock = G.clock + 3550
  for _ = 1, 2 do mail({ kind = "seller", n = 4, bid = 2000, cash = 1900 }) end
  earned(2200, "both mails were counted") eq(units(), 8, "still eight")
  sold(2, 1000) earned(2800, "a sale only the mail told about") eq(units(), 10, "all ten")
  posted(10, 200) auctions(sale(4, 2000, 60)) G.clock = G.clock + 60
  mail({ kind = "seller", n = 10, bid = 5000, cash = 4750 })
  earned(1100 + 1650, "one mail for more: only the rest is new") eq(units(), 10, "each once")
  posted(10, 200) auctions(sale(4, 2000, 3000))
  mail({ kind = "seller", n = 4, bid = 3200, cash = 3040 })
  earned(3340, "an older sale mailing now does not consume the newer Auction House sale")
  G.clock = G.clock + 3000 mail({ kind = "seller", n = 4, bid = 2000, cash = 1900 })
  earned(3340, "the newer sale still reconciles with its own mail") eq(units(), 8, "both sales count once")
  posted(10, 200) auctions(sale(4, 2000, 120), sale(4, 2000, 60, 8))
  G.clock = G.clock + 45 mail({ kind = "seller", n = 4, bid = 2000, cash = 1900 })
  earned(2200, "payout just before the local countdown estimate is not a new sale")
  eq(OneButtonGoldCharDB.sold[2].left, 0, "the auction due first is reconciled first")
  posted(10, 200) auctions(sale(4, 2000, 60), sale(4, 3200, 65, 8))
  G.clock = G.clock + 58 -- the dearer payout arrived slightly ahead of its countdown
  G.inbox = { { id = 3, kind = "seller", n = 4, bid = 3200, cash = 3040 } }
  G.pending = true G.openMail()
  local cash, _, waiting = G.ns.Ledger.Coming()
  eq(cash, 3040, "the dearer payout is in the mailbox")
  eq(waiting.copper, 1900, "only the cheaper payout is still outstanding")
  G.pending = nil G.closeMail()
  C = G.login()
  eq(select(3, G.ns.Ledger.Coming()).copper, 1900, "the priced inbox snapshot survives reload")
  G.clock = G.clock + 7 -- both payouts are available; the player takes the dearer one first
  mail({ kind = "seller", n = 4, bid = 3200, cash = 3040 })
  earned(3340, "collecting the dearer payout does not revise the cheaper counted sale")
  eq(OneButtonGoldCharDB.sold[1].left, 4, "the cheaper payout is still outstanding")
  eq(OneButtonGoldCharDB.sold[2].left, 0, "the dearer payout matches its own sale")
  mail({ kind = "seller", n = 4, bid = 2000, cash = 1900 })
  earned(3340, "both payouts are reconciled exactly once") eq(units(), 8, "the same eight goods sold")
  posted(10, 200) auctions(sale(4, 2000, 60)) G.clock = G.clock + 3600 auctions(sale(4, 2000, 3000)) earned(2200, "the first is paid, so this is another")
  posted(10, 200) auctions(sale(3, 1000, 60)) G.clock = G.clock + 60
  mail({ kind = "seller", n = 3, bid = 1000, cash = 950 })
  earned(350, "a gross total not divisible by quantity still matches") eq(units(), 3, "the fractional unit price counts once")
  posted(10, 200) auctions(sale(1, 1001, 60)) G.clock = G.clock + 60
  local saleEntries = entries()
  mail({ kind = "seller", n = 1, bid = 1001, cash = 955, deposit = 4 })
  eq(entries(), saleEntries, "sub-copper rounding does not create another sale log entry")
  earned(751, "Earned uses the actual proceeds after the whole-copper cut and returned deposit")
  eq(units(), 1, "correcting an estimate does not recount the sale")
  posted(10, 200) auctions(sale(4, 2000, 60)) G.clock = G.clock + 70 auctions(sale(4, 2000, 5)) earned(1100, "still on show after its time: the same sale") eq(units(), 4, "not sold twice")
  posted(10, 200) auctions(sale(4, 2000, 60)) G.clock = G.clock + 70 auctions(sale(4, 2000, 3000, 8)) earned(2200, "another auction just like it, soon after") eq(units(), 8, "both sold")
  -- Money still to come: running auctions, then sales, then the mailbox, each once.
  do
    local function coming(mailbox, listed, what, sold)
      local m, a, s = G.ns.Ledger.Coming()
      eq(math.floor(m + 0.5), mailbox, what .. ": mailbox") eq(math.floor(a + 0.5), listed, what .. ": auctions") eq(math.floor(s.copper + 0.5), sold or 0, what .. ": sold")
      return s
    end
    posted(10, 200) auctions({ 3, 6, total = 500 }, sale(4, 2000, 60)) local s = coming(0, 2850, "on sale and sold, after the cut", 1900)
    eq(#s, 1, "one product") eq(s[1].name, "Item3", "which") eq(s[1].qty, 4, "how many")
    auctions({ 3, 4, total = 500 }, sale(4, 2000, 60), sale(2, 1000, 50, 8)) s = coming(0, 1900, "two sales", 2850) eq(#s, 1, "of one product: together") eq(s[1].qty, 6, "all of them")
    posted(10, 200) auctions({ 3, 6, total = 500 }, sale(4, 2000, 60))
    G.clock = G.clock + 61 coming(1900, 2850, "paid out")
    G.inbox = { { kind = "seller", id = 3, n = 4, bid = 2000, cash = 1900 } } G.openMail() coming(1900, 2850, "seen in the mailbox: counted once")
    C = G.login() coming(1900, 2850, "after a reload")
    G.fire("MAIL_SHOW") C.Run() G.deliver() G.fire("MAIL_INBOX_UPDATE") G.closeMail() coming(0, 2850, "collected")
    -- The money can come before our estimate, and stay in the mailbox.
    posted(10, 200) auctions(sale(4, 2000, 60), sale(2, 1000, 3000, 8)) G.clock = G.clock + 45
    G.inbox = { { kind = "seller", id = 3, n = 4, bid = 2000, cash = 1900 } } G.openMail()
    s = coming(1900, 0, "early", 950) eq(s[1].qty, 2, "only the other sale is not delivered")
    G.clock = G.clock + 20 coming(1900, 0, "at its time", 950)
    C = G.login() coming(1900, 0, "early, after a reload", 950)
    posted(10, 200) auctions(sale(4, 2000, 60), sale(2, 1000, 100, 8)) G.clock = G.clock + 45 G.inbox = { { kind = "seller", id = 3, n = 4, bid = 2000, cash = 1900 } }
    G.openMail() s = coming(1900, 0, "one mail, two sales due", 950) eq(s[1].qty, 2, "the mail is for one of them") eq(math.floor(s[1].copper + 0.5), 950, "and its gold")
    posted(10, 200) auctions(sale(4, 2000, 60)) G.inbox = { { kind = "buyer", id = 3, n = 4, bid = 2000 } }
    G.openMail() coming(0, 0, "goods we bought are no sale", 1900)
  end
  -- Two sales at different prices, and the mail of the one we did not see comes first.
  posted(10, 200) auctions(sale(4, 2000, 60)) G.clock = G.clock + 60
  mail({ kind = "seller", n = 4, bid = 1600, cash = 1520 }) earned(720, "the price of the mail counts") eq(units(), 4, "not a second sale")
  eq(S.entry("sold").copper, -380, "the log has the difference") eq(S.entry("sold").qty, nil, "and nothing more sold")
  mail({ kind = "seller", n = 4, bid = 2000, cash = 1900 }) earned(1820, "both at what they paid") eq(units(), 8, "each once")
  do -- the log has each sale once: nothing for a mail that was counted, one correction for another price
    posted(10, 200) auctions(sale(4, 2000, 60)) G.clock = G.clock + 60 local n = entries()
    mail({ kind = "seller", n = 4, bid = 2000, cash = 1900 }) eq(entries(), n, "already in the log")
    posted(10, 200) auctions(sale(4, 2000, 60), sale(4, 2000, 60, 8)) G.clock = G.clock + 60 n = entries()
    mail({ kind = "seller", n = 4, bid = 1600, cash = 1520 }) eq(entries(), n + 1, "one correction, for one of the two")
  end
  C = G.start() auctions(sale(4, 2000, 60)) G.clock = G.clock + 60
  mail({ kind = "seller", n = 4, bid = 1600, cash = 1520 }) earned(nil, "goods we did not post never count")
  posted(10, 200) local bid = sale(4, 2000, 60) bid.bid = 900 auctions(bid, sale(4, 2000, 0)) earned(nil, "a bid, or mailed already: left to the mail")
  posted(10, 200, 0.25, 1, true) OneButtonGoldFrame:Show() expired(1) OneButtonGoldFrame.log.scripts.OnClick() local note for _, r in ipairs(OneButtonGoldLogFrame.list.rows) do if r.phase == "logTotal" then note = r.note end end has(note, "Earned <red>-1c") -- whole copper
end

---------------------------------------------------------------- only our own work is profit
do
  local ledger, char
  local function buy(id, n, unit)
    G.fire("AUCTION_HOUSE_SHOW") C_AuctionHouse.StartCommoditiesPurchase(id, n)
    G.fire("COMMODITY_PRICE_UPDATED", unit, unit * n) C_AuctionHouse.ConfirmCommoditiesPurchase(id, n)
  end
  local function arrived(id, n) char.mail[id] = nil G.add(id, n) end
  local function post(id, n) G.asks = true C_AuctionHouse.PostCommodity({ id = id }, 2, n, 900) G.asks = nil G.add(id, -n) end
  local function sale(id, n) ledger.Paid({ kind = "seller", item = "Item" .. id, count = n, unit = 1000, cash = 950 * n, deposit = 0 }) end
  local function start() C = S.bought() ledger, char = G.ns.Ledger, OneButtonGoldCharDB end

  start() buy(4, 10, 100) eq(char.own[4], 10, "no plan asked for these")
  arrived(4, 10) post(4, 10) eq(char.posted.Item4.own, 10, "still his on sale") eq(char.own[4], nil, "no longer in the bags")
  sale(4, 4) eq(char.earned, nil, "his sale is no profit of ours") eq(char.totals[4], nil, "nor in Items")
  eq(S.entry("sold").why, "Bought by you", "the log says why") eq(S.entry("sold").profit, nil, "without a profit")
  OneButtonGoldDB.deposit[4] = 5 ledger.Returned({ kind = "expired", id = 4, item = "Item4" }, 6)
  eq(char.earned, nil, "nor is his deposit a loss of ours") eq(char.own[4], 6, "back, and still his")

  start() buy(4, 10, 100) G.fire("COMMODITY_PURCHASE_FAILED") eq(char.own[4], nil, "refused: never his")

  start() buy(5, 20, 50) eq(char.own[5], 20, "the same goods as ours") arrived(5, 20) post(5, 110) -- 100 ours, 20 his
  eq(char.posted.Item5.own, 10, "ours leave first") eq(char.own[5], 10, "the rest of his stays")
  sale(5, 110) eq(char.earned, 90000, "only our hundred") eq(char.totals[5].sold, 100, "in Items too")

  start() buy(4, 10, 100) arrived(4, 10) G.add(4, -10) ledger.Vendored(4, 10, 150, 100) eq(char.earned, nil, "nor at a vendor")

  start() buy(4, 10, 100) arrived(4, 10) post(4, 10)
  ledger.CountSold({ { itemKey = { itemID = 4 }, buyoutAmount = 9000, quantity = 10, timeLeftSeconds = 60, auctionID = 9 } })
  G.clock = G.clock + 60 ledger.Paid({ kind = "seller", item = "Item4", count = 10, unit = 900, cash = 8000, deposit = 0 })
  eq(char.earned, nil, "a correction by the mail is not ours either")

  S.materials() char = OneButtonGoldCharDB buy(1, 250, 90) eq(char.own[1], 50, "the plan needed 200 of them")
end

do -- a sale whose money all came counts for nothing, also one saved before its price was
  C = S.bought()
  OneButtonGoldCharDB.sold = { { key = "1:1:6", name = "Item5", left = 0, due = G.clock - 60 } }
  local ok, mailbox, _, waiting = pcall(G.ns.Ledger.Coming)
  eq(ok, true, "the gold tooltip still works") eq(mailbox, 0, "nothing in the mailbox") eq(ok and waiting.copper, 0, "nor on its way")
end
