-- Exercises taking back undercut auctions and posting them again.
local G, S = ...
local eq, has = G.eq, G.has
local text, line, arrive, bought = S.text, S.line, S.arrive, S.bought
local C

-- We sell 100 Item5 that cost 50c each at 1000c, deposit 1c each. Then we come back to this market.
local function undercut(market, change, window, deposit)
  C = bought()
  if deposit then C_AuctionHouse.CalculateCommodityDeposit = function(_, _, qty) return deposit * qty end end
  arrive(5) C.Run() eq(#G.posted, 1, "posted") G.fire("AUCTION_HOUSE_CLOSED")
  if window then C = G.login(true) end
  G.withdrawn = nil
  G.market[5], G.scan["5"] = market, market[1][1]
  G.owned = { { 5, 100, total = 1000, auction = 70 }, { 3, 1, total = 100, auction = 71 } }
  if change then change() end
  OneButtonGoldCharDB.plan.lines, G.searches = {}, {}
  G.fire("AUCTION_HOUSE_SHOW") C.arrived = nil G.second() G.fire("OWNED_AUCTIONS_UPDATED") G.second()
  text() G.results(5)
  return text()
end
-- The same goods in two auctions, 40 and 60. others: with one of the player's own goods beside them.
local function split(market, others)
  return undercut(market, function()
    G.owned = { { 5, 40, total = 1000, auction = 70 }, { 5, 60, total = 1000, auction = 72 }, others and { 3, 1, total = 100, auction = 71 } or nil }
  end)
end
local function kept(what, ...) eq(undercut(...):find("Cancel", 1, true), nil, what) eq(G.withdrawn, nil, what) end

has(undercut({ { 800, 50 }, { 1000, 100, 100 } }), "Cancel 100 Item5 to repost at 800c")
has(C.NextStep().about, "you ask 1000c") has(C.NextStep().about, "earns 709c each", "800c after the cut, minus the cost and the deposit") eq(G.withdrawn, nil, "only on a click")
C.Run() eq(G.withdrawn, 70, "our auction") has(text(), "Cancelling 100 Item5")
G.withdrawn = nil C.Run() eq(G.withdrawn, nil, "one click, one cancel")
G.fire("AUCTION_CANCELED", 71) eq(OneButtonGoldCharDB.returning[5], nil, "a different auction does not answer our cancel")
has(text(), "Cancelling 100 Item5")
G.fire("AUCTION_CANCELED", 70) eq(OneButtonGoldCharDB.returning[5], 100, "on its way back") eq(OneButtonGoldCharDB.listed[5], nil, "no longer on sale: counted once")
G.owned = {} G.second() G.fire("OWNED_AUCTIONS_UPDATED") G.second() G.fire("AUCTION_HOUSE_CLOSED")
C.MakePlan() eq(#C.Lines(), 0, "a new plan does not make them again")
has(text(), "Collect your returned goods") C = G.login() has(text(), "Collect your returned goods") -- after a reload too
G.fire("MAIL_SHOW") G.closeMail() -- CheckInbox has not answered yet.
eq(OneButtonGoldCharDB.returning[5], 100, "closed before the inbox loaded: still awaited")
G.inbox = { { kind = "letter", id = 4, n = 1 } } G.hidden = 1
G.openMail() G.closeMail() G.hidden = 0
eq(OneButtonGoldCharDB.returning[5], 100, "a return may be in the hidden mail")
local name = C_Item.GetItemNameByID
C_Item.GetItemNameByID = function(id) if id ~= 5 then return name(id) end end
G.inbox = { { kind = "cancelled", id = 5, n = 100 } }
G.openMail() G.closeMail()
eq(OneButtonGoldCharDB.returning[5], 100, "cancelled mail with a name still loading is not missing")
C_Item.GetItemNameByID = name
G.inbox = { { kind = "cancelled", id = 5, n = 100 } } G.openMail() G.looted = nil G.closeMail() G.tick()
eq(OneButtonGoldCharDB.returning[5], 100, "left in the mailbox: not forgotten") has(text(), "Collect your returned goods")
G.inbox = { { kind = "cancelled", id = 5, n = 100 } } G.fire("MAIL_SHOW") C.Run() G.deliver() eq(OneButtonGoldCharDB.returning[5], nil, "in the bags: counted once") G.closeMail()
eq(next(OneButtonGoldCharDB.returning), nil, "collected") eq(line().toPost, 100, "to post again, without a line in the plan")
eq(line().unitCost, 50, "at the same cost") arrive(5) has(text(), "Post 100 Item5 at 800c")

-- Selling 100 at 800c brings 76000c: worth 18 seconds of work at 4000c each, not at 5000c.
local function pace(each) return function() OneButtonGoldCharDB.plan.lessonTerms = { pace = each } end end
has(undercut({ { 800, 50 } }, pace(4000)), "Cancel 100 Item5") kept("not worth the time", { { 800, 50 } }, pace(5000))
eq(S.phase("cancel"), nil, "nor listed")

kept("nobody is cheaper", { { 1000, 50 } }) eq(#G.searches, 0, "the scan already tells: no lookup")
for _, seen in ipairs({ true, false }) do -- goods that come back without a line in the plan can be hovered, also without a known price
  bought() arrive(5) G.ns.Core.Run() G.fire("AUCTION_HOUSE_CLOSED") C = G.login(true)
  OneButtonGoldCharDB.plan.lines, OneButtonGoldCharDB.returning = {}, { [5] = 100 }
  if not seen then G.ns.Sources.Price = function() end end
  G.ns.Ledger.Returned({ kind = "cancelled", id = 5, item = "Item5" }, 100)
  local row = G.frame()
  OneButtonGoldFrame.list.view.fill(row, G.ns.UI.Item({ id = 5, item = { id = 5, qty = 100, line = line() } }))
  GameTooltip.lines = {} G.ns.UI.RowTooltip(row)
  local tip = table.concat(GameTooltip.lines, "\n") has(tip, "Costs you") eq(tip:find("days of listings", 1, true) ~= nil, seen, "days only when known")
  has(tip, seen and "Usual asking price" or "Lowest price without a loss") eq(tip:find("Usual", 1, true) ~= nil, seen, "nothing is usual without a price")
end
kept("someone bid on it", { { 800, 50 } }, function() G.owned[1].bidder = "Someone" end)
undercut({ { 800, 50 } })
-- A bid came in after the last owned-auction snapshot, and Blizzard now quotes a cancellation fee.
C_AuctionHouse.GetCancelCost = function(id) return id == 70 and 5000 or 0 end
C.Run() eq(G.withdrawn, nil, "a stale bidder snapshot does not let us pay a cancellation fee")
kept("the same price: bulk goods sell newest first", { { 1000, 50 }, { 1000, 100, 100 } })
kept("a few cheap ones sell out soon", { { 800, 4 }, { 1000, 500 } })
kept("below our cost", { { 40, 50 } })
kept("the lost deposit eats the profit even after a cheaper quote", { { 60, 50 } }, function() OneButtonGoldDB.deposit[5] = 1 end, nil, 10)
kept("it would only break even", { { 60, 50 } }, nil, nil, 7)
kept("unknown deposit", { { 800, 50 } }, function()
  local p = OneButtonGoldCharDB.posted.Item5
  p.deposit, p.maxDeposit = nil, nil -- posted before the ledger saved deposits
end)
kept("not posted by us", { { 800, 50 } }, function() OneButtonGoldCharDB.posted = {} end)
kept("our own cheaper auction", { { 800, 50, 50 }, { 1000, 100, 100 } })

do -- cancelled goods are only forgotten once the whole inbox was seen without them
  local function left(hidden, loaded)
    S.bought() OneButtonGoldCharDB.returning = { [5] = 100 } G.inbox, G.hidden = {}, hidden
    G.fire("MAIL_SHOW") if loaded then G.fire("MAIL_INBOX_UPDATE") end G.closeMail()
    return OneButtonGoldCharDB.returning[5]
  end
  eq(left(0, false), 100, "closed before the mail was there") eq(left(3, true), 100, "hidden by other mail") eq(left(0, true), nil, "not in the mailbox")
  -- As soon as the inbox is read: the game may never tell that the mailbox closed.
  for _, where in ipairs({ "returning", "expired" }) do
    local kind = where == "returning" and "cancelled" or where
    S.bought() OneButtonGoldCharDB[where] = { [5] = 100, [7] = 4 } G.hidden = 0
    G.inbox = { { kind = kind, id = 7, n = 4, loading = true } } G.openMail()
    eq(OneButtonGoldCharDB[where][5], nil, where .. ": forgotten while the mailbox is open")
    eq(OneButtonGoldCharDB[where][7], 4, where .. ": its own mail still loads")
  end
end
do -- every cancel of our goods counts, whoever asked for it
  local function returning(id) return OneButtonGoldCharDB.returning[id] end
  undercut({ { 800, 50 } }) C.Run() G.fire("AUCTION_HOUSE_CLOSED")
  eq(returning(5), 100, "closed before the answer") eq(OneButtonGoldCharDB.listed[5], nil, "no longer on sale") has(text(), "Collect your returned goods")
  G.fire("AUCTION_CANCELED", 70) eq(returning(5), 100, "a late answer does not count twice")
  undercut({ { 1000, 50 } }) C_AuctionHouse.CancelAuction(70) G.fire("AUCTION_CANCELED", 70) eq(returning(5), 100, "cancelled by hand")
  -- Why a cancel reads the live list: our own copy has nothing before the first complete count of a visit.
  undercut({ { 1000, 50 } }, function() G.partial = true end) eq(#G.ns.Auction.OwnedAuctions(), 0, "not counted yet")
  C_AuctionHouse.CancelAuction(70) G.fire("AUCTION_CANCELED", 70) eq(returning(5), 100, "cancelled by hand before the count") G.partial = nil
  undercut({ { 1000, 50 } }) C_AuctionHouse.CancelAuction(71) G.fire("AUCTION_CANCELED", 71) eq(returning(3), nil, "the player's own goods")
  undercut({ { 800, 50 } }) C.Run() G.fire("AUCTION_HOUSE_SHOW_ERROR", 4) G.fire("AUCTION_HOUSE_CLOSED") -- ItemNotFound
  eq(returning(5), nil, "refused: still on sale") eq(OneButtonGoldCharDB.listed[5], 100, "still counted there")
  -- Two auctions of the same goods, and one is cancelled.
  local function pair()
    undercut({ { 1000, 50 } }, function()
      G.owned = { { 5, 100, total = 1000, auction = 70 }, { 5, 100, total = 1000, auction = 72 } }
      OneButtonGoldCharDB.posted.Item5 = { id = 5, qty = 200, cost = 10000, most = 50 }
    end)
    eq(OneButtonGoldCharDB.listed[5], 200, "both on sale")
    C_AuctionHouse.CancelAuction(70)
  end
  pair() G.fire("AUCTION_HOUSE_SHOW_ERROR", 23) -- DoubleBid is unrelated to the pending cancel
  table.remove(G.owned, 1) G.ns.Auction.Recount() G.second() G.fire("OWNED_AUCTIONS_UPDATED") G.second()
  eq(OneButtonGoldCharDB.listed[5], 100, "counted again before the answer")
  G.fire("AUCTION_CANCELED", 70) eq(OneButtonGoldCharDB.listed[5], 100, "the other one is still on sale") eq(returning(5), 100, "one comes back")
  pair() G.fire("AUCTION_CANCELED", 70) G.second() G.fire("OWNED_AUCTIONS_UPDATED") G.second()
  eq(OneButtonGoldCharDB.listed[5], 100, "a stale snapshot does not bring back the cancelled auction")
  G.fire("AUCTION_HOUSE_AUCTIONS_EXPIRED", 70)
  eq(OneButtonGoldCharDB.expired[5], nil, "the cancelled auction cannot expire too")
  pair() G.fire("AUCTION_CANCELED", 70) G.fire("AUCTION_HOUSE_CLOSED")
  G.ns.Ledger.Paid({ kind = "seller", item = "Item5", count = 100, unit = 1000, cash = 95000, deposit = 0 })
  eq(OneButtonGoldCharDB.listed[5], nil, "the other one sold: none left on sale")
  pair() G.fire("AUCTION_CANCELED", 70) G.fire("AUCTION_HOUSE_CLOSED")
  G.ns.Ledger.Returned({ kind = "cancelled", id = 5, item = "Item5" }, 100)
  eq(OneButtonGoldCharDB.listed[5], 100, "collected: the other one is still on sale") eq(returning(5), nil, "none left in the mail")
  undercut({ { 800, 50 } }) C.Run()
  G.ns.Ledger.Returned({ kind = "cancelled", id = 5, item = "Item5" }, 100)
  G.fire("AUCTION_CANCELED", 70) eq(returning(5), 100, "an older mail does not answer a cancel of an auction still on show")
  for _, close in ipairs({ true, false }) do
    undercut({ { 800, 50 } }) C.Run() G.fire("AUCTION_HOUSE_SHOW_ERROR", 23) -- DoubleBid, not an answer to a cancel
    if close then G.clock = G.clock + G.ns.ANSWER G.fire("AUCTION_HOUSE_CLOSED") end
    G.fire("AUCTION_CANCELED", 70) eq(returning(5), 100, "late cancel after an unrelated auction error")
    eq(OneButtonGoldCharDB.listed[5], nil, "the late cancel is no longer listed")
    G.fire("AUCTION_CANCELED", 70) eq(returning(5), 100, "the late cancel counts once")
  end
end
do -- the game answers our own cancel with 0 instead of the auction
  undercut({ { 800, 50 } }) C.Run() has(text(), "Cancelling 100 Item5") G.fire("AUCTION_CANCELED", 0)
  eq(text():find("Cancelling", 1, true), nil, "goes on at once") eq(OneButtonGoldCharDB.returning[5], 100, "on its way back") eq(OneButtonGoldCharDB.listed[5], nil, "no longer on sale")
  G.fire("AUCTION_CANCELED", 0) eq(OneButtonGoldCharDB.returning[5], 100, "counted once")
  split({ { 1000, 50 } })
  C_AuctionHouse.CancelAuction(72) G.fire("AUCTION_HOUSE_SHOW_ERROR", 4) G.clock = G.clock + 1 C_AuctionHouse.CancelAuction(70)
  G.fire("AUCTION_CANCELED", 0) eq(OneButtonGoldCharDB.returning[5], 40, "the one that waits, not the one refused before")
end
do -- only an answer to a cancel ends its wait, and each answer is for one cancel
  local db
  local function two()
    split({ { 1000, 50 } }, true)
    db = OneButtonGoldCharDB
  end
  two() C_AuctionHouse.CancelAuction(70) G.fire("AUCTION_HOUSE_SHOW_ERROR", 23) has(text(), "Cancelling 40 Item5") -- DoubleBid
  G.fire("AUCTION_HOUSE_CLOSED") eq(db.returning[5], 40, "an unrelated error does not refuse the cancel")
  two() C_AuctionHouse.CancelAuction(70) G.clock = G.clock + 1 C_AuctionHouse.CancelAuction(72)
  local asked = G.asked
  G.fire("AUCTION_HOUSE_SHOW_ERROR", 4) has(text(), "Cancelling 60 Item5") -- ItemNotFound
  G.second() eq(G.asked, asked + 1, "a refused auction may have sold: counted again")
  G.fire("AUCTION_HOUSE_CLOSED") eq(db.returning[5], 60, "one refusal is for one cancel")
  two() C_AuctionHouse.CancelAuction(70) G.fire("AUCTION_HOUSE_SHOW_ERROR", 4) G.fire("AUCTION_CANCELED", 0)
  eq(db.returning[5], 40, "answered after all: that error was about something else")
  G.fire("AUCTION_CANCELED", 70) eq(db.returning[5], 40, "counted once")
  two() C_AuctionHouse.CancelAuction(70) G.clock = G.clock + G.ns.ANSWER C_AuctionHouse.CancelAuction(71) G.fire("AUCTION_CANCELED", 0)
  eq(db.returning[5], nil, "the answer was for the player's own goods") eq(db.returning[3], nil, "which are not counted")
  eq(db.listed[5], 100, "ours are still on sale")
end
do -- a new scan during the visit finds what was undercut since
  kept("only a few are cheaper yet", { { 800, 4 }, { 1000, 500 } })
  G.scanner(false) G.market[5], G.scan["5"] = { { 800, 50 } }, 800
  G.clock = G.clock + 60 G.ns.Core.Scan() G.finish() text() G.results(5)
  has(text(), "Cancel 100 Item5 to repost at 800c")
end
do -- the prices of all auctions that may be undercut are asked together
  undercut({ { 800, 50 } }, function()
    OneButtonGoldCharDB.posted.Item3 = { id = 3, qty = 1, cost = 10, most = 10, deposit = 1, maxDeposit = 1 }
    G.market[3], G.scan["3"] = { { 80, 5 } }, 80
  end)
  local asked = {}
  for _, id in ipairs(G.searches) do asked[id] = (asked[id] or 0) + 1 end
  eq(asked[5], 1, "the first") eq(asked[3], 1, "and the next one, ahead")
end
do -- missing prices hold up only their own auctions, and are waited for once
  undercut({ { 800, 50 } }, function()
    OneButtonGoldCharDB.posted.Item3 = { id = 3, qty = 2, cost = 20, most = 10, deposit = 2, maxDeposit = 1 }
    G.market[3], G.scan["3"] = { { 80, 5 } }, 80
    G.owned[#G.owned + 1] = { 3, 1, total = 100, auction = 72 }
  end)
  has(text(), "1 of 3: Cancel 100 Item5", "the confirmed auction can go at once")
  G.clock = G.clock + G.ns.ANSWER
  has(text(), "Cancel 100 Item5", "and still when the others got no answer")
  C.Run() eq(G.withdrawn, 70, "only the auction with a live price")
  G.fire("AUCTION_CANCELED", 0)
  eq(C.NextStep().phase == "cancel", false, "both auctions with no price stay listed")
end
do -- unnamed success and refusal cannot race each other through our button
  for _, firstSucceeds in ipairs({ true, false }) do
    split({ { 800, 50 } })
    local db, asked, searches, offered = OneButtonGoldCharDB, G.asked, #G.searches
    has(text(), "Cancel 40 Item5") C.Run() eq(G.withdrawn, 70, "the first")
    C.Run() eq(G.withdrawn, 70, "the second click cannot send another cancel before the first answer")
    local ui = G.ns.UI
    G.ns.UI = { Refresh = function() offered = text() end }
    if firstSucceeds then G.fire("AUCTION_CANCELED", 0) else G.fire("AUCTION_HOUSE_SHOW_ERROR", 4) end
    G.ns.UI = ui
    has(offered, "Cancel 60 Item5", "the answer itself wakes the next action")
    eq(G.asked, asked, "no recount before the second can be clicked") eq(#G.searches, searches, "one lookup for both")
    if firstSucceeds then G.second() eq(G.asked, asked, "only the refusal needs a recount") end
    C.Run() eq(G.withdrawn, 72, "the second")
    if firstSucceeds then G.fire("AUCTION_HOUSE_SHOW_ERROR", 4) else G.fire("AUCTION_CANCELED", 0) end
    eq(db.returning[5], firstSucceeds and 40 or 60, "only the successful auction is returning")
    eq(db.listed[5], firstSucceeds and 60 or 40, "only the refused auction is still listed")
  end
end
do -- the window lists them in a section of their own, which the button opens
  local function listed()
    local out = {}
    for i, item in ipairs(S.phase("cancel") or {}) do out[i] = item.qty .. " " .. item.why end
    return table.concat(out, ", ")
  end
  split({ { 800, 50 } }, true)
  eq(C.NextStep().phase, "cancel", "the section of the button") eq(listed(), "40 Repost at 800c, 60 Repost at 800c", "each auction, not the player's own goods")
  for _, p in ipairs(C.Phases()) do if p.key == "cancel" then eq(p.label, "Cancel auctions", "named by what is cancelled") end end
  C.Run() eq(C.NextStep().phase, "cancel", "still there") eq(listed(), "40 Cancelling, 60 Repost at 800c", "the first is on its way")
  G.fire("AUCTION_CANCELED", 0) eq(listed(), "60 Repost at 800c", "gone once answered")
  G.clock = G.clock + 31 eq(listed(), "60 Repost at 800c", "stays while the price is asked again")
  G.fire("AUCTION_HOUSE_CLOSED") eq(listed(), "60 Repost at 800c", "listed anywhere") has(text(), "Collect your returned goods", "the first comes back before the next trip")
  C = G.login() eq(listed(), "60 Repost at 800c", "after a reload too")
  local known = OneButtonGoldCharDB.undercut[72]
  G.fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", 0, "", 72) eq(listed(), "", "sold: the game told")
  OneButtonGoldCharDB.undercut[72] = known eq(listed(), "60 Repost at 800c")
  G.ns.Ledger.Paid({ kind = "seller", item = "Item5", count = 60, unit = 1000, cash = 57000, deposit = 0 }) eq(listed(), "", "sold: the mail told")
  OneButtonGoldCharDB.undercut[72] = known known.ends = G.clock eq(listed(), "", "ended")
  known.ends = nil eq(listed(), "60 Repost at 800c") G.clock = G.clock + 3 * 86400 eq(listed(), "", "prices too old to know")
  local results
  undercut({ { 800, 50 } }, function() results, G.results = G.results, function() end end) G.results = results
  has(text(), "Checking price: ") eq(listed(), "", "a scan alone is not enough") G.results(5) has(text(), "Cancel 100 Item5") eq(listed(), "100 Repost at 800c", "the listings confirm it")
  undercut({ { 40, 50 } }) eq(S.phase("cancel"), nil, "not below our cost")
  undercut({ { 800, 50 } }) local none = OneButtonGoldCharDB.undercut G.fire("AUCTION_HOUSE_CLOSED")
  eq(text(), "Go to the Auction House to cancel", "leads there, as every section does") eq(C.NextStep().phase, "cancel")
  local time = G.ns.Time.Left() OneButtonGoldCharDB.undercut = {} eq(time > G.ns.Time.Left(), true, "and counts in the time left") OneButtonGoldCharDB.undercut = none
end
do -- the switch in the settings
  local function switch(on) G.askSettings() G.settings().options.cancel.checked = on G.invest() end
  has(undercut({ { 800, 50 } }), "Cancel 100 Item5") G.askSettings() eq(G.settings().options.cancel.checked, true, "on by default") G.settings():Hide()
  switch(false) eq(text():find("Cancel", 1, true), nil, "off: no cancel") eq(S.phase("cancel"), nil, "nor listed")
  kept("off on a later visit too", { { 800, 50 } }, function() OneButtonGoldDB.keepUndercut = true end) eq(#G.searches, 0, "and no lookup")
  G.askSettings() eq(G.settings().options.cancel.checked, false, "says so") G.settings():Hide()
  switch(true) text() G.results(5) has(text(), "Cancel 100 Item5", "on again")
  G.fire("AUCTION_HOUSE_CLOSED") eq(C.NextStep().phase, "cancel", "leads there") switch(false) eq(C.NextStep().phase == "cancel", false, "off: no trip")
  switch(true)
end
do -- the chat line of the game answers a cancel too, before or after the event, or without it
  local notice = Enum.AuctionHouseNotification.AuctionRemoved
  local function event() G.fire("AUCTION_CANCELED", 0) end
  local function chat() G.fire("AUCTION_HOUSE_SHOW_NOTIFICATION", notice) end
  for name, answers in pairs({ ["chat only"] = { chat }, ["event only"] = { event }, ["chat first"] = { chat, event }, ["event first"] = { event, chat } }) do
    split({ { 800, 50 } })
    local db = OneButtonGoldCharDB
    C.Run() has(text(), "Cancelling 40 Item5") answers[1]() has(text(), "Cancel 60 Item5", name .. ": the next at once")
    C.Run() eq(G.withdrawn, 72, name)
    if answers[2] then answers[2]() has(text(), "Cancelling 60 Item5", name .. ": the second word on the first cancel") end
    eq(db.returning[5], 40, name .. ": counted once") answers[1]() eq(db.returning[5], 100, name .. ": both") eq(db.listed[5], nil, name)
  end
end
do -- the game names another auction: a count that no longer shows ours answers, also between two clicks of a run
  split({ { 800, 50 } })
  local db, asked = OneButtonGoldCharDB, G.asked
  C.Run() eq(G.withdrawn, 70) G.fire("AUCTION_CANCELED", 999) has(text(), "Cancelling 40 Item5", "not known yet")
  G.second() eq(G.asked, asked + 1, "counted at once") has(text(), "Cancelling 40 Item5", "a count from before the cancel settles nothing")
  for _ = 1, 5 do G.frameEnds() end eq(G.asked, asked + 1, "not again at every answer")
  table.remove(G.owned, 1) G.second() G.second() eq(G.asked, asked + 2, "but a second later")
  has(text(), "Cancel 60 Item5", "the next, without the full wait") eq(db.returning[5], 40, "on its way back") eq(db.listed[5], 60, "the other is on sale")
  C.Run() eq(G.withdrawn, 72) G.fire("AUCTION_CANCELED", 70) has(text(), "Cancelling 60 Item5", "a late answer to the first is not for the second")
  eq(db.returning[5], 40, "nor counted twice") G.fire("AUCTION_CANCELED", 72) eq(db.returning[5], 100, "both")
  -- A count that still shows it settles nothing.
  split({ { 800, 50 } }) C.Run() G.fire("AUCTION_CANCELED", 999) G.second() G.second()
  has(text(), "Cancelling 40 Item5", "still on sale: waits") eq(OneButtonGoldCharDB.returning[5], nil, "nothing comes back")
end
do -- an answer without a name after one settled by a count can be a late one to that: a count tells at once, also during the run
  undercut({ { 800, 50 } }, function()
    G.owned = {}
    for i, qty in ipairs({ 30, 30, 40 }) do G.owned[i] = { 5, qty, total = 1000, auction = 68 + 2 * i } end
  end)
  C.Run() G.fire("AUCTION_CANCELED", 999) table.remove(G.owned, 1) G.second() G.second() has(text(), "2 of 3: Cancel 30 Item5")
  C.Run() table.remove(G.owned, 1) G.fire("AUCTION_CANCELED", 0) G.second() G.second()
  has(text(), "3 of 3: Cancel 40 Item5", "without the full wait") eq(OneButtonGoldCharDB.returning[5], 60, "two come back")
end
do -- a count shows that the auction sold, so its cancel can only be refused
  local function count() text() G.ns.Auction.Recount() G.second() G.second() end -- drawn first: a click on offer would go before the count
  local function sold(o) o.sold, o.total, o.wait = true, o.total * o[2], 3600 end
  undercut({ { 800, 50 } }) C.Run() sold(G.owned[1]) count() G.fire("AUCTION_HOUSE_CLOSED")
  eq(OneButtonGoldCharDB.returning[5], nil, "closed before the refusal: nothing comes back")
  split({ { 800, 50 } }) C_AuctionHouse.CancelAuction(70) C_AuctionHouse.CancelAuction(72) sold(G.owned[1]) count()
  G.fire("AUCTION_CANCELED", 0) eq(OneButtonGoldCharDB.returning[5], 60, "an answer without a name is for the other one")
end
do -- what was unclear when the game refused it, or when we left, can be gone at the next visit because it sold
  for _, refused in ipairs({ true, false }) do
    undercut({ { 800, 50 } }) C.Run() G.fire("AUCTION_CANCELED", 999)
    if refused then G.fire("AUCTION_HOUSE_SHOW_ERROR", 4) else G.clock = G.clock + G.ns.ANSWER end
    G.fire("AUCTION_HOUSE_CLOSED") G.owned = {} G.fire("AUCTION_HOUSE_SHOW") G.second() G.second()
    eq(OneButtonGoldCharDB.returning[5], nil, "nothing comes back")
  end
end
do -- the second of two quick cancels is refused, as it sold meanwhile
  split({ { 800, 50 } })
  local asked = G.asked
  C.Run() G.fire("AUCTION_CANCELED", 0) C.Run() G.fire("AUCTION_HOUSE_SHOW_ERROR", 4)
  eq(OneButtonGoldCharDB.returning[5], 40, "only the first comes back") eq(OneButtonGoldCharDB.listed[5], 60, "the other is not on its way")
  G.second() eq(G.asked, asked + 1, "our auctions are read again after a refusal")
end
do -- a run: one click each, with nothing asked in between
  undercut({ { 800, 50 } }, function()
    OneButtonGoldCharDB.posted.Item3 = { id = 3, qty = 1, cost = 10, most = 10, deposit = 1, maxDeposit = 1 }
    G.market[3], G.scan["3"] = { { 80, 5 } }, 80
    G.owned = { { 3, 1, total = 100, auction = 71 }, { 5, 100, total = 1000, auction = 70 } }
    pace(0)() -- so that one cheap item is worth a click
  end)
  has(text(), "1 of 2: Cancel 100 Item5", "does not wait for the other price") G.results(3) has(text(), "1 of 2: Cancel 1 Item3")
  local searches, asked = #G.searches, G.asked
  C.Run() has(text(), "Cancelling", "then waits for its answer") G.fire("AUCTION_HOUSE_AUCTION_CREATED", 1) G.second()
  G.fire("AUCTION_CANCELED", 71) has(text(), "2 of 2: Cancel 100 Item5", "the next at once")
  eq(#G.searches, searches, "no lookup in between") eq(G.asked, asked, "nor a count")
  G.clock = G.clock + 30 has(text(), "Checking price: ") eq(#G.searches, searches + 1, "an old price is asked again")
  G.results(5) has(text(), "2 of 2: Cancel 100 Item5", "the run goes on") C.Run() eq(G.withdrawn, 70, "one click each")
  G.fire("AUCTION_CANCELED", 70) G.second() eq(G.asked, asked + 1, "counted after the last")
end
undercut({ { 800, 50 } }) C.Run() G.fire("PLAYER_LOGOUT") C = G.login() -- a /reload before the game answers
eq(OneButtonGoldCharDB.returning[5], 100, "the cancel survives a reload") eq(OneButtonGoldCharDB.listed[5], nil, "no longer on sale")
undercut({ { 800, 50 } }, nil, true) OneButtonGoldFrame:Show()
local button = OneButtonGoldFrame.go
button.scripts.OnClick() eq(button.enabled, false, "waits for the cancellation")
G.clock = G.clock + G.ns.ANSWER G.second()
eq(button.enabled, true, "the window moves on when a cancellation gets no answer")

-- A complete snapshot can omit a cancelled auction before its event arrives.
for _, order in ipairs({ "after closing mail", "while mail is open", "before mail arrives", "no mailbox visit", "two pending", "partial collection" }) do
  undercut({ { 1000, 50 } }, function()
    G.owned = { { 5, 40, total = 1000, auction = 70 }, { 5, 60, total = 1000, auction = 72 } }
  end)
  local db = OneButtonGoldCharDB
  db.posted.Item5 = { id = 5, qty = 100, cost = 5000, most = 50 }
  G.unanswered = true G.ns.Auction.Recount() G.second()
  local asked = G.asked
  G.clock = G.clock + G.ns.ANSWER - 1
  C_AuctionHouse.CancelAuction(70)
  if order == "two pending" then C_AuctionHouse.CancelAuction(72) end
  G.clock = G.clock + 1 G.second() eq(G.asked, asked + 1, "retried with the cancel in flight")
  G.unanswered = nil
  table.remove(G.owned, 1) G.fire("OWNED_AUCTIONS_UPDATED") G.second()
  G.clock = G.clock + G.ns.ANSWER G.fire("AUCTION_HOUSE_CLOSED")
  local collected = order == "after closing mail" or order == "while mail is open"
  if order ~= "no mailbox visit" then
    local delivered = collected or order == "two pending" or order == "partial collection"
    G.inbox = delivered and { { kind = "cancelled", id = 5, n = 40 } } or {}
    if order == "partial collection" then G.inbox[1].stacks = 2 end
    G.openMail()
    if order == "partial collection" then
      G.inbox[1].n, G.inbox[1].stacks = 20, 1
      G.add(5, 20)
    else G.deliver() end
    if order ~= "while mail is open" then G.closeMail() end
  end
  G.fire("AUCTION_CANCELED", 70) G.fire("AUCTION_CANCELED", 70)
  eq(db.listed[5], 60, order .. ": sibling still listed")
  eq(db.returning[5], not collected and 40 or nil, order .. ": cancel counted exactly once")
  if order == "before mail arrives" then
    C.MakePlan() eq(S.find(5), nil, "the next plan does not buy replacements for these 40")
  end
end

do -- closing counts a cancel as done: its late answer, which names nothing, says nothing about an older one that was refused
  split({ { 800, 50 } })
  local db = OneButtonGoldCharDB
  C_AuctionHouse.CancelAuction(70) G.fire("AUCTION_HOUSE_SHOW_ERROR", 4) -- sold meanwhile
  C_AuctionHouse.CancelAuction(72) G.fire("AUCTION_HOUSE_CLOSED")
  eq(db.returning[5], 60, "taken as a yes") G.fire("AUCTION_CANCELED", 0)
  eq(db.returning[5], 60, "its answer is not about the refused one") eq(db.listed[5], 40, "which did not come back")
  G.fire("AUCTION_CANCELED", 70) eq(db.returning[5], 100, "until the game names it")
end

for _, result in ipairs({ "second reply", "returned", "sold", "still listed" }) do
  split({ { 800, 50 } })
  local db = OneButtonGoldCharDB
  C_AuctionHouse.CancelAuction(70)
  table.remove(G.owned, 1)
  G.fire("AUCTION_HOUSE_CLOSED") eq(db.returning[5], 40, "the first was already counted")
  G.fire("AUCTION_HOUSE_SHOW")
  C_AuctionHouse.CancelAuction(72)
  if result == "returned" then table.remove(G.owned, 1) end
  if result == "sold" then G.owned[1].sold = true end
  G.fire("AUCTION_CANCELED", 0)
  eq(db.returning[5], 40, "the reply alone cannot distinguish the two cancels")
  if result == "second reply" then
    G.fire("AUCTION_CANCELED", 0) eq(db.returning[5], 100, "then the new cancel is counted")
  else
    G.clock = G.clock + 11 G.second() G.fire("OWNED_AUCTIONS_UPDATED") G.second()
    local expected = result == "returned" and 100 or 40
    eq(db.returning[5], expected, result .. ": a fresh count resolves an ambiguous reply even after the wait")
    G.fire("AUCTION_HOUSE_CLOSED") eq(db.returning[5], expected, result .. ": returns survive closing")
    eq(db.listed[5], result == "still listed" and 60 or nil, result .. ": listed stock")
  end
end

do -- what a vendor pays sets the least that Cleaner asks: while it loads, nothing is cancelled
  local function cleaner(pays)
    return function()
      OneButtonGoldCharDB.mode = "cleaner"
      G.ns.Sources.VendorPays = function() return pays end
    end
  end
  has(undercut({ { 800, 50 } }, cleaner(0)), "Cancel 100 Item5 to repost at 800c", "vendors pay nothing for it")
  kept("not known yet", { { 800, 50 } }, cleaner(nil))
end
