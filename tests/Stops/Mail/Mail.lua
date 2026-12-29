-- Exercises collecting mail.
local G, S = ...
local eq, has = G.eq, G.has
local text, line, said, flip, bought = S.text, S.line, S.said, S.flip, S.bought
local purchase, inboxUpdate, find, awaited, two = S.purchase, S.inboxUpdate, S.find, S.awaited, S.two
local C

---------------------------------------------------------------- refusals and timeouts at the mailbox
C = purchase()
G.fire("MAIL_SHOW") has(text(), "Collect ") C.Run()
for _ = 1, 41 do G.tick() eq(text(), "Collecting mail 1 of 1...", "waiting for the same mail") end
eq(said("did not hand over"), false, "patient until the 6.3-second timeout")
G.tick() eq(said("The game did not hand over Item1. Skipped for now. Try again after this run."), true, "does not guess at the cause")
eq(G.tick(), 0, "stops checking")
C.Run() G.pending = true for _ = 1, 80 do G.tick() end has(text(), "Collecting mail 1 of 1") G.pending = nil -- the server is slow
G.said = {} G.looted = nil G.fire("MAIL_FAILED") G.tick()
eq(said("The game did not hand over Item1. Skipped for now. Try again after this run."), true, "an unnamed refusal has no known cause")
eq(OneButtonGoldCharDB.mail[1], 200, "still awaited") has(text(), "Collect ")
C.Run() G.deliver() eq(G.bag[1], 200, "works when retried") eq(next(OneButtonGoldCharDB.mail), nil, "nothing awaited")

C = purchase()
G.fire("MAIL_SHOW") C.Run() G.slots = 0 -- room can change while a command is waiting
G.fire("MAIL_FAILED") G.tick()
eq(said("No bag space for Item1. Make room and try again."), true, "give the action when no bag can take the item")
awaited(200, "still awaited")

C = purchase()
G.fire("MAIL_SHOW") C.Run() G.slots = 1 -- collection reserves a slot, but the bags are not full
G.fire("MAIL_FAILED") G.tick()
eq(said("The game did not hand over Item1. Skipped for now. Try again after this run."), true, "a reserved slot is not a full bag")

C = purchase()
G.inbox[2] = G.inbox[1]
G.fire("MAIL_SHOW") C.Run()
table.remove(G.inbox, G.looted) G.looted, G.pending = nil, true
G.tick() eq(G.looted, nil, "the next loot waits for the server even after the first mail is gone")
G.pending = nil G.tick() eq(G.looted, 1, "the next loot can start now")

do -- two ready sales, without waiting the old 300 ms between them
  C = bought()
  G.inbox = { { kind = "seller", id = 5, n = 2 }, { kind = "seller", id = 5, n = 2 } }
  G.fire("MAIL_SHOW") C.Run()
  local check = G.tickers[#G.tickers]
  eq(check.every, 0.15, "use the native Open All Mail cadence")
  table.remove(G.inbox, G.looted) G.looted = nil
  check.f(check)
  eq(G.looted, 1, "a ready command can start at the first 150 ms check")
  G.deliver() G.fire("MAIL_INBOX_UPDATE")
  eq(OneButtonGoldDB.sales["PvP Horde"].Item5.sold, 4, "both identical sales count exactly once")
end

do -- Equal payouts can include different deposits and need not represent equal earnings.
  C = bought()
  G.ns.Ledger.Posted(5, 4, 50)
  local first = { kind = "seller", id = 5, n = 2, cash = 1000, bid = 1000, deposit = 50 }
  local second = { kind = "seller", id = 5, n = 2, cash = 1000, bid = 800, deposit = 240 }
  G.inbox = { first, second }
  G.fire("MAIL_SHOW") G.pending = true
  G.fire("MAIL_INBOX_UPDATE")
  table.remove(G.inbox, 1) G.fire("MAIL_INBOX_UPDATE")
  eq(OneButtonGoldCharDB.earned, 850, "the first payout was collected by hand")
  G.pending = nil
  C.Run() G.deliver()
  eq(OneButtonGoldCharDB.earned, 1510, "each sale subtracts its own deposit and item cost")
end

do -- one refused return must not keep the remaining mail from being taken
  C = bought()
  local char = OneButtonGoldCharDB
  char.posted.Item5, char.returning[5] = { id = 5, qty = 4, cost = 200 }, 4
  G.inbox = { { kind = "cancelled", id = 5, n = 4 } }
  G.fire("MAIL_SHOW") C.Run()
  G.looted, G.pending = nil, true
  G.inbox[2] = { kind = "seller", id = 7, n = 2 }
  G.fire("MAIL_FAILED", 5) G.fire("MAIL_INBOX_UPDATE") G.tick()
  eq(G.looted, nil, "a named refusal still waits for the pending command")
  G.pending = nil G.tick()
  eq(G.looted, 2, "skip the refused item and take the other mail")
  G.inbox[3] = { kind = "cancelled", id = 5, n = 4 }
  char.returning[5] = 8
  G.deliver() G.fire("MAIL_INBOX_UPDATE")
  eq(G.looted, nil, "do not retry either mail for the refused item on the next inbox update")
  eq(said("The game did not hand over Item5. Skipped for now. Try again after this run."), true, "name the refused item and next step")
  eq(#G.said, 1, "one message for the refusal")
  eq(char.returning[5], 8, "the refused returns still wait")
  eq(char.posted.Item5.qty, 4, "the refused return does not settle the posted goods")
  eq(OneButtonGoldDB.sales["PvP Horde"].Item7.sold, 2, "the following sale counts once")
  C.Run() G.deliver()
  eq(char.returning[5], nil, "the player can retry the return with a new click")
  eq(line().toPost, 108, "each retried return counts exactly once")
end

do -- one attachment is taken, then the native command refuses another
  C = purchase()
  G.inbox[1].stacks = 2 G.fire("MAIL_SHOW") C.Run()
  G.inbox[1].stacks, G.inbox[1].n, G.looted = 1, 100, nil
  G.add(1, 100) G.inbox[2] = { kind = "seller", id = 7, n = 2 }
  G.fire("MAIL_FAILED", 1) G.tick()
  eq(G.looted, 2, "the partial refusal does not block the sale")
  awaited(100, "only the attachment that reached the bags is deducted")
  G.deliver() G.fire("MAIL_INBOX_UPDATE")
  awaited(100, "the refused attachment is still awaited")
  C.Run() G.deliver()
  awaited(nil, "the remaining attachment counts once when retried")
  eq(G.bag[1], 200, "both attachments reached the bags")
end

do -- a refusal report cannot override the inbox or leak to the next command
  C = bought()
  local mail = { kind = "expired", id = 5, n = 2 }
  G.inbox = { mail, mail } G.fire("MAIL_SHOW") C.Run()
  G.fire("MAIL_FAILED", 5) table.remove(G.inbox, G.looted) G.looted = nil
  G.tick() eq(G.looted, 1, "a mail that actually left does not exclude its item")
  G.looted = nil G.tick() has(text(), "Collecting mail 2 of 2")
  G.looted = 1 G.deliver() G.fire("MAIL_INBOX_UPDATE")
  eq(line().toPost, 104, "both returns count once despite the event")
end

for _, failure in ipairs({ 0, 7 }) do -- no item ID or an unrelated item ID
  C = purchase() G.fire("MAIL_SHOW") C.Run()
  G.looted = nil G.inbox[2] = { kind = "seller", id = 7, n = 2 }
  G.fire("MAIL_FAILED", failure ~= 0 and failure or nil) G.tick()
  eq(G.looted, 2, "an error that names no goods of this mail does not keep the others")
  G.deliver() eq(G.looted, nil, "nor is the refused one tried again by itself")
  awaited(200, "the uncollected purchase still waits")
end

do -- The game can say "Item was not found" and nothing more: then the wait ends, and the others follow.
  C = purchase() G.fire("MAIL_SHOW") C.Run()
  G.looted = nil G.inbox[2] = { kind = "seller", id = 7, n = 2 } G.inbox[3] = { kind = "seller", id = 8, n = 1 }
  for _ = 1, 42 do G.tick() end
  eq(G.looted, 3, "goes on without an answer")
  G.looted = nil G.fire("MAIL_FAILED") G.tick() eq(G.looted, 2, "also past a sale the game keeps")
  G.deliver() eq(text():find("Collecting"), nil, "and ends") eq(#G.inbox, 2, "with both still there")
end

do -- Blizzard can publish the next batch later, after the last collectable mail left
  local function drain()
    bought()
    C_Mail.CanCheckInbox = function() return false, 5 end
    G.inbox[1], G.inbox[2], G.hidden = { kind = "seller", id = 5, n = 2 }, { kind = "seller", id = 5, n = 1 }, 2
    for i = 3, 100 do G.inbox[i] = { kind = "letter", id = 4, n = 1 } end
    G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.deliver()
  end
  local function refill(full)
    G.inbox[99] = { kind = "cancelled", id = 5, n = 4 }
    G.hidden = full and 1 or 0
    if not full then G.inbox[100] = { kind = "seller", id = 5, n = 3 } end
    G.fire("MAIL_INBOX_UPDATE")
  end
  drain() eq(text(), "Waiting for more mail...", "one take made room for a native refresh")
  eq(G.ns.Core.NextStep().run, nil, "no second click is needed")
  G.inbox[1], G.hidden = { kind = "letter", id = 6, n = 1 }, 3
  G.fire("MAIL_INBOX_UPDATE") eq(G.looted, nil, "new mail at the same shown count is not evidence that the batch refilled")
  eq(text(), "Waiting for more mail...", "unrelated new mail does not consume the continuation")
  refill(false) eq(G.looted, 100, "the next batch starts without a click or trip")
  G.deliver() G.fire("MAIL_INBOX_UPDATE")
  eq(OneButtonGoldDB.sales["PvP Horde"].Item5.sold, 6, "both batches' sales count exactly once")
  eq(line().toPost, 104, "the hidden cancelled auction counts exactly once")

  drain() G.slots, G.stack, G.bag[5] = 0, 100, 100
  refill(true) eq(G.looted, nil, "a full bag prevents taking the new return")
  eq(text() == "Waiting for more mail...", false, "the new batch arrived even if it did not fit")
  G.slots = 1000 G.fire("MAIL_INBOX_UPDATE")
  eq(G.looted, nil, "the refill does not re-arm when no new mail was taken")

  drain() G.closeMail() refill(false)
  eq(G.looted, nil, "walking away cancels the overflow continuation")

  drain() eq(G.tickers[#G.tickers].every, 5 + G.ns.ANSWER, "include the native refresh throttle in the wait limit")
  G.second()
  eq(text() == "Waiting for more mail...", false, "a native refresh cannot leave the button waiting forever")
  refill(false) eq(G.looted, nil, "a refill after timeout does not restart collection")

  drain() refill(false) G.deliver()
  G.hidden = 1
  G.inbox[99] = { kind = "seller", id = 7, n = 1 } G.fire("MAIL_INBOX_UPDATE")
  G.inbox[99] = nil -- the player takes it with no addon command in flight
  G.fire("MAIL_INBOX_UPDATE")
  eq(text() == "Waiting for more mail...", false, "hand-looted mail does not arm a continuation")
  G.inbox[99], G.hidden = { kind = "seller", id = 7, n = 3 }, 0
  G.fire("MAIL_INBOX_UPDATE") eq(G.looted, nil, "mail after a hand-looted sale still waits for a click")

  bought()
  G.inbox[1], G.hidden = { kind = "cancelled", id = 5, n = 4 }, 2
  for i = 2, 100 do G.inbox[i] = { kind = "letter", id = 4, n = 1 } end
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE")
  G.looted = nil G.fire("MAIL_FAILED", 5)
  G.inbox[99], G.inbox[100] = { kind = "seller", id = 7, n = 1 }, { kind = "seller", id = 7, n = 2 }
  G.tick() G.deliver()
  refill(false) G.deliver()
  eq(G.inbox[1].kind, "cancelled", "the refused item still waits after a native refill")
  eq(G.inbox[99].kind, "cancelled", "another return for that item is still excluded")
  eq(OneButtonGoldDB.sales["PvP Horde"].Item5.sold, 3, "sale gold for the refused item remains eligible")
end

C = purchase() -- leaving while a mail is on its way
G.inbox[2] = { kind = "expired", id = 3, n = 4 }
G.fire("MAIL_SHOW") C.Run() G.closeMail() G.tick()
eq(G.tick(), 0, "stops checking") eq(OneButtonGoldDB.sales["PvP Horde"].Item3, nil, "a mail not taken is not recorded")
eq(OneButtonGoldCharDB.mail[1], 200, "still awaited")

for _, reopen in ipairs({ false, true }) do -- The second parcel has not been mailed yet.
  C = purchase()
  G.inbox[1].n = 150
  G.fire("MAIL_SHOW") C.Run() G.closeMail()
  if reopen then G.fire("MAIL_SHOW") end
  G.deliver() -- the first parcel arrives in the bags after closing or reopening
  if reopen then G.fire("MAIL_INBOX_UPDATE") end
  eq(G.bag[1], 150, "the first parcel reached the bags")
  awaited(50, "only the second parcel is still awaited")
  eq(G.ns.Owned(1), 200, "goods that reached the bags no longer count as incoming")
end

C = purchase() -- opened again before the next look: an inbox that has not loaded does not mean the mail was taken
G.fire("MAIL_SHOW") C.Run() G.closeMail()
do
  local inbox = G.inbox
  G.inbox, G.looted = {}, nil G.fire("MAIL_SHOW") G.tick()
  awaited(200, "still awaited") eq(G.tick(), 0, "the old collection ended")
  G.inbox = inbox G.fire("MAIL_INBOX_UPDATE") G.deliver() eq(G.bag[1], 200, "collected once it loaded")
end

C = purchase()
G.fire("MAIL_SHOW") C.Run() eq(G.looted, 1, "the first collection was sent")
G.pending, G.looted = true, nil -- native command still pending after the window closes
G.closeMail() G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") C.Run()
eq(G.looted, nil, "reopening does not start a second command while the first is pending")
G.pending = nil G.fire("MAIL_INBOX_UPDATE")
eq(G.looted, 1, "auto-collection resumes once the inbox is ready")

for _, taken in ipairs({ true, false }) do -- opened again before the next look: the new inbox tells whether the mail we were taking left
  for _, kind in ipairs({ "seller", "expired" }) do
    bought() OneButtonGoldCharDB.posted.Item5 = { id = 5, qty = 40, cost = 2000 }
    G.inbox = { { kind = kind, id = 5, n = 40, bid = 4000, cash = 3800 } }
    G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.closeMail() G.looted = nil
    if taken then G.inbox = {} end
    G.slots = 0 G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.fire("MAIL_INBOX_UPDATE")
    local p = OneButtonGoldCharDB.posted.Item5
    eq(p and p.qty, not taken and 40 or nil, kind .. (taken and ": counted" or ": still there"))
    if kind == "expired" then eq(line().toPost, taken and 140 or 100, "to post again, once") end
    G.slots = 1000
  end
end

C = flip() -- expired goods collected after buying the same item from a vendor
G.slow = true C.Run() G.add(5, 20) G.fire("MERCHANT_CLOSED")
G.inbox = { { kind = "expired", id = 5, n = 4 } }
G.fire("MAIL_SHOW") C.Run() G.deliver()
eq(line().toPost, 24, "counted once") eq(line().left, 76, "nobody knew of these 4: they replace as many purchases")
flip() OneButtonGoldCharDB.listed[5], OneButtonGoldCharDB.posted.Item5 = 10, { id = 5, qty = 14, cost = 700 }
G.ns.Ledger.Returned({ kind = "expired", id = 5, item = "Item5" }, 4) eq(line().left, 96, "also while others are still on sale")
flip() OneButtonGoldCharDB.returning[5], OneButtonGoldCharDB.posted.Item5 = 4, { id = 5, qty = 4, cost = 200 }
G.ns.Ledger.Returned({ kind = "cancelled", id = 5, item = "Item5" }, 4) eq(line().left, 100, "the plan knew of these: they replace no purchases") eq(line().toPost, 4, "to post again")

C = bought() -- a new mail arrives while a sale is being collected
G.inbox = { { kind = "seller", id = 5, n = 60 } }
G.fire("MAIL_SHOW") C.Run()
G.inbox, G.looted = { { kind = "letter", id = 4, n = 1 } }, nil G.tick()
eq(OneButtonGoldDB.sales["PvP Horde"].Item5.sold, 60, "the sale is recorded") eq(said("did not hand over"), false, "no false alarm")

---------------------------------------------------------------- mail collected by hand

purchase()
G.clock = G.clock + 3600 eq(inboxUpdate(), 200, "still in the mailbox: awaited")
G.inbox, G.hidden = {}, 1 eq(inboxUpdate(), 200, "more mail than shown: awaited")
G.hidden = 0 eq(inboxUpdate(), nil, "gone from the mailbox: collected by hand")
purchase()
G.inbox = {}
G.clock = G.clock + 3600 eq(inboxUpdate(), 200, "the game has not told about its mail yet, however long it takes")
G.fire("UPDATE_PENDING_MAIL") eq(inboxUpdate(), 200, "a mail notification does not identify this purchase")
G.inbox = { { kind = "buyer", id = 1, n = 50 } } eq(inboxUpdate(), 200, "the first parcel is not the whole purchase")
G.inbox[2] = { kind = "buyer", id = 1, n = 150 } eq(inboxUpdate(), 200, "the whole purchase is visible")
G.inbox = {} eq(inboxUpdate(), nil, "it came, and is gone from the mailbox")

do -- collected by hand right after buying, one mail after the other
  local function update() G.fire("MAIL_INBOX_UPDATE") return OneButtonGoldCharDB.mail[1] end
  purchase() G.slots = 0 G.inbox = { { kind = "buyer", id = 1, n = 150 }, { kind = "buyer", id = 1, n = 50 }, { kind = "buyer", id = 4, n = 7 } }
  G.fire("MAIL_SHOW") eq(update(), 200, "all there") eq(OneButtonGoldCharDB.mail[4], 7, "one we did not know of")
  table.remove(G.inbox, 1) eq(update(), 50, "the first one is taken") eq(update(), 50, "counted once")
  table.remove(G.inbox, 1) eq(update(), nil, "all taken, although just bought") eq(OneButtonGoldCharDB.mail[4], 7, "the other stays")
  OneButtonGoldCharDB.mail[1] = 30 eq(update(), nil, "forgotten although another purchase waits") eq(OneButtonGoldCharDB.mail[4], 7, "that one stays")
end

do -- A new letter pushes the oldest purchase past Blizzard's 100-mail inbox cap.
  purchase() G.slots = 0
  for i = 2, 100 do G.inbox[i] = { kind = "letter", id = 4, n = 1 } end
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") awaited(200, "purchase is visible")
  G.inbox[1], G.hidden = { kind = "letter", id = 4, n = 1 }, 1
  G.fire("MAIL_INBOX_UPDATE") awaited(200, "purchase hidden by new mail was not collected")
  G.closeMail() awaited(200, "still awaited after leaving the overflowed inbox")
end

do -- no mail icon: no trip to an empty mailbox
  local function waits(n, what) text() eq(OneButtonGoldCharDB.mail[1], n, what) end
  purchase() G.fire("AUCTION_HOUSE_CLOSED") G.icon = false waits(200, "just bought")
  G.clock = G.clock + 3600 waits(200, "no mail yet") G.login() waits(200, "nor after a /reload") G.icon = nil G.fire("UPDATE_PENDING_MAIL") waits(200, "the icon shows") G.icon = false waits(200, "the icon going away does not identify the letter")
  G.inbox = { { kind = "buyer", id = 1, n = 200 } } eq(inboxUpdate(), 200, "the purchase arrived")
  G.inbox = {} eq(inboxUpdate(), nil, "the purchase is no longer there")
  OneButtonGoldCharDB.mail[1] = 200 G.login() waits(nil, "after a /reload too") G.icon = nil G.fire("UPDATE_PENDING_MAIL") waits(200, "the icon came late")
  G.icon = false waits(nil, "gone") G.icon = nil G.fire("UPDATE_PENDING_MAIL") waits(nil, "other mail brings nothing back")
  for _, hidden in ipairs({ 0, 1 }) do -- seen but left in the mailbox, or not all in view
    purchase() G.fire("AUCTION_HOUSE_CLOSED") G.slots, G.hidden = 0, hidden
    G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.closeMail() G.icon = false waits(200, "still in the mailbox")
  end
end

G.start() -- only auction mail is taken, and never one that asks for gold
G.inbox = { { kind = "letter", id = 4, n = 1 }, { kind = "buyer", id = 4, n = 1, cod = 500 } }
G.fire("MAIL_SHOW") has(text(), "Nothing to do now")

---------------------------------------------------------------- mail limits
C = purchase() G.inbox[1].n = 150 G.fire("MAIL_SHOW") C.Run() G.deliver() awaited(50, "the rest is still on its way")
C = purchase() -- nothing is forgotten away from the mailbox, or while collecting
G.clock = G.clock + 3600 local inbox = G.inbox G.inbox = {} G.fire("MAIL_INBOX_UPDATE") awaited(200, "the mailbox is closed")
G.inbox = inbox G.fire("MAIL_SHOW") C.Run() G.inbox = {} G.fire("MAIL_INBOX_UPDATE") awaited(nil, "gone from the mailbox") G.tick() awaited(nil, "counted once")

local sold = { kind = "seller", id = 5, n = 60 }
for what, other in pairs({ item = { kind = "seller", id = 4, n = 60 }, count = { kind = "seller", id = 5, n = 50 }, cash = { kind = "seller", id = 5, n = 60, cash = 7 } }) do
  C = bought() -- another sale arrives in the same moment
  G.inbox = { sold } G.fire("MAIL_SHOW") C.Run() G.inbox, G.looted = { other }, nil G.tick()
  eq(OneButtonGoldDB.sales["PvP Horde"].Item5.sold, 60, "a sale with another " .. what)
end
C = two() G.fire("MERCHANT_CLOSED") find(5).held = 4
G.inbox = { sold, sold, { kind = "expired", id = 5, n = 4 }, { kind = "expired", id = 5, n = 3 } } G.fire("MAIL_SHOW") C.Run() G.deliver()
eq(OneButtonGoldDB.sales["PvP Horde"].Item5.sold, 120, "sales add up") eq(OneButtonGoldDB.sales["PvP Horde"].Item5.expired, 7, "expiries add up")
eq(find(5).toPost, 7, "to be posted again") eq(find(5).held, nil, "at a new price") eq(find(3).toPost, 0, "not the other product")

C = bought() -- a purchase that looks like the expired goods being collected
G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_SHOW") C.Run()
G.inbox, G.looted = { { kind = "buyer", id = 5, n = 4 } }, nil G.tick() eq(OneButtonGoldDB.sales["PvP Horde"].Item5.expired, 4, "told apart")
C = bought() C_Item.GetItemNameByID = function() return "Ore" end -- two qualities of one item have the same name
G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_SHOW") C.Run()
G.inbox, G.looted = { { kind = "expired", id = 4, n = 4 } }, nil G.tick() eq(line().toPost, 104, "the right quality is back")

C = bought() -- the mail arrives just as the player walks away
G.inbox = { sold, sold } G.fire("MAIL_SHOW") C.Run() G.closeMail() G.inbox, G.looted = { sold }, nil G.tick()
eq(OneButtonGoldDB.sales["PvP Horde"].Item5.sold, 60, "recorded") eq(G.looted, nil, "no other mail is taken")
G.start() G.inbox = { { kind = "seller", id = 5, n = 1, empty = true } } G.fire("MAIL_SHOW") has(text(), "Nothing to do now") -- nothing in it

---------------------------------------------------------------- one mail with many attachments
for _, loading in ipairs({ true, 2 }) do -- the inbox header arrived before some or all of its attachment details
  purchase() G.inbox[1].loading, G.inbox[1].stacks = loading, 2
  if loading == 2 then -- the same mail was readable earlier in the visit
    G.slots = 0 G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE")
    G.inbox[1].loading = nil G.fire("MAIL_INBOX_UPDATE")
    G.inbox[1].loading = 2 awaited(200, "all attachments were previously visible")
  else G.fire("MAIL_SHOW") end
  G.slots = 2 -- fits exactly one stack of 100, but not the full mail
  G.stack = 100
  G.fire("MAIL_INBOX_UPDATE")
  eq(G.looted, nil, "a purchase with an unread attachment must not be looted")
  awaited(200, "the unread goods are still awaited")
  G.closeMail() G.login() awaited(200, "still awaited after a reload")
  G.inbox[1].loading, G.slots = nil, 1000
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.deliver()
  awaited(nil, "readable goods can be collected once") eq(G.bag[1], 200, "all goods reached the bags")
end
for _, kind in ipairs({ "expired", "cancelled" }) do
  C = bought()
  OneButtonGoldCharDB.posted.Item5 = { id = 5, qty = 4, cost = 200 }
  if kind == "cancelled" then OneButtonGoldCharDB.returning[5] = 4 end
  local mail = { kind = kind, id = 5, n = 4, stacks = 2 }
  G.inbox = { mail } G.fire("MAIL_SHOW") C.Run()
  eq(G.looted, 1, "asked for the readable " .. kind .. " mail")
  G.pending, mail.loading = true, 2
  G.fire("MAIL_INBOX_UPDATE") G.tick()
  eq(line().toPost, 100, "unread " .. kind .. " goods are not collected")
  eq(OneButtonGoldCharDB.posted.Item5.qty, 4, "the posted record stays while the mail is unread")
  eq(OneButtonGoldCharDB.returning[5], kind == "cancelled" and 4 or nil, "the returning count stays")
  eq(OneButtonGoldDB.sales["PvP Horde"].Item5, nil, "no expiry recorded yet")
  has(text(), "Collecting mail 1 of 1")
  G.pending, mail.loading = nil, nil G.fire("MAIL_INBOX_UPDATE") G.tick()
  G.deliver() G.fire("MAIL_INBOX_UPDATE") G.tick()
  eq(line().toPost, 104, "the " .. kind .. " goods count once when taken")
  eq(OneButtonGoldCharDB.returning[5], nil, "nothing still returning")
  eq(G.tick(), 0, "collection stops checking")
end
C = bought() -- unread details can remain unavailable after the server command ends
G.inbox = { { kind = "cancelled", id = 5, n = 4 } }
G.fire("MAIL_SHOW") C.Run() G.inbox[1].loading = true G.looted = nil
G.fire("MAIL_INBOX_UPDATE")
for _ = 1, 42 do G.tick() end
eq(G.tick(), 0, "unread mail does not keep a finished command waiting")
eq(line().toPost, 100, "timing out does not count the goods")
G.inbox[1].loading = nil G.fire("MAIL_INBOX_UPDATE") G.deliver()
eq(line().toPost, 104, "the mail can still be taken once")

for _, kind in ipairs({ "expired", "cancelled", "buyer", "seller" }) do
  for _, other in ipairs({ 5, 6 }) do -- even two identical mails are counted separately
    C = bought()
    local char, sales = OneButtonGoldCharDB, OneButtonGoldDB.sales["PvP Horde"]
    char.posted.Item5 = { id = 5, qty = other == 5 and 8 or 4, cost = other == 5 and 400 or 200 }
    local counts = kind == "cancelled" and char.returning or kind == "expired" and char.expired or kind == "buyer" and char.mail
    if counts then counts[5] = 4 counts[other] = (counts[other] or 0) + 4 end
    local unread = { kind = kind, id = other, n = 4, loading = true }
    G.inbox = { { kind = "seller", id = 7, n = 1 }, unread, { kind = kind, id = 5, n = 4 } }
    G.fire("MAIL_SHOW") C.Run() G.deliver()
    for _ = 1, 21 do G.tick() end
    eq(said("did not hand over"), false, kind .. ": unread neighbor does not stall collection")
    eq(#G.inbox, 1, "every readable mail was taken")
    G.closeMail() G.login()
    if kind == "buyer" then eq(char.mail[5], other == 5 and 4 or nil, "only the real purchase was deducted")
    elseif kind == "seller" then eq(sales.Item5.sold, 4, "the sale survived reload")
    else
      eq(line().toPost, 104, "the return survived reload")
      eq(char.posted.Item5 and char.posted.Item5.qty, other == 5 and 4 or nil, "the posted record was settled")
      eq(counts[5], other == 5 and 4 or nil, "only the real return was deducted") eq(counts[other], 4, "the unread return still waits")
    end
    unread.loading = nil G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.deliver()
    eq(#G.inbox, 0, "the unread neighbor can be taken on a later visit")
    if kind == "seller" then eq(sales.Item5.sold, other == 5 and 8 or 4, "each sale counted once")
    elseif kind == "buyer" then eq(next(char.mail), nil, "each purchase was deducted once")
    else
      eq(line().toPost, other == 5 and 108 or 104, "each return counted once")
      eq(next(counts), nil, "each return was deducted once")
    end
  end
end

do -- one identical return disappears while another's attachment becomes unread
  bought() OneButtonGoldCharDB.posted.Item5 = { id = 5, qty = 8, cost = 400 }
  local other = { kind = "expired", id = 5, n = 4 }
  G.slots = 0 G.inbox = { { kind = "expired", id = 5, n = 4 }, other }
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE")
  table.remove(G.inbox, 1) other.loading = true G.fire("MAIL_INBOX_UPDATE") G.fire("MAIL_INBOX_UPDATE")
  eq(line().toPost, 100, "do not settle an ambiguous decrease")
  other.loading = nil G.fire("MAIL_INBOX_UPDATE")
  eq(line().toPost, 104, "settle once when the other mail is readable")
  G.fire("MAIL_INBOX_UPDATE") eq(line().toPost, 104, "do not settle the same return twice")
end

do -- goods are taken while a mail about other goods becomes unread: that one says nothing about them
  bought() OneButtonGoldCharDB.posted.Item5 = { id = 5, qty = 8, cost = 400 }
  local other = { kind = "expired", id = 7, n = 4 }
  G.slots = 0 G.inbox = { { kind = "expired", id = 5, n = 4 }, other } G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE")
  table.remove(G.inbox, 1) other.loading = true G.fire("MAIL_INBOX_UPDATE") eq(line().toPost, 104, "counted at once")
end

do -- an identical return that is still unread arrives before the first one is taken
  bought() OneButtonGoldCharDB.posted.Item5 = { id = 5, qty = 8, cost = 400 }
  G.slots = 0 G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE")
  G.inbox[2] = { kind = "expired", id = 5, n = 4, loading = true } G.fire("MAIL_INBOX_UPDATE")
  table.remove(G.inbox, 1) G.fire("MAIL_INBOX_UPDATE") eq(line().toPost, 104, "the first one is taken for certain")
end

do -- if a visit ends before the ambiguity clears, purchases are still awaited after reload
  bought() OneButtonGoldCharDB.mail[5] = 8
  local other = { kind = "buyer", id = 5, n = 4 }
  G.slots, G.stack, G.bag[5] = 0, 100, 100
  G.inbox = { { kind = "buyer", id = 5, n = 4 }, other }
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE")
  table.remove(G.inbox, 1) other.loading = true G.fire("MAIL_INBOX_UPDATE")
  G.closeMail() G.login()
  eq(OneButtonGoldCharDB.mail[5], 8, "don't order more while the count is unresolved")
  other.loading, G.slots = nil, 1000 G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.deliver()
  eq(OneButtonGoldCharDB.mail[5], nil, "a later complete inbox can settle what remains")
end

G.new() AUCTION_EXPIRED_MAIL_SUBJECT = "%s: expired" G.login() -- a language with the item name first
G.inbox = { { kind = "letter", id = 4, n = 1 } } G.fire("MAIL_SHOW") has(text(), "Nothing to do now")
G.inbox[2] = { kind = "expired", id = 5, n = 4 } has(text(), "Collect ")
C = purchase() G.inbox[1].stacks = 10 G.fire("MAIL_SHOW") C.Run()
G.inbox[1].stacks, G.inbox[1].n = 4, 80 G.tick() awaited(200, "partly emptied: still awaited in full") has(text(), "Collecting mail ")
G.deliver() awaited(nil, "every attachment counts")
C = purchase() G.inbox[1].invoice, G.inbox[1].n = 200, 80 G.fire("MAIL_SHOW") C.Run() G.deliver() awaited(120, "what is attached counts, not the invoice")

G.start() OneButtonGoldCharDB.mail[1], G.inbox = 200, {} G.fire("UPDATE_PENDING_MAIL") eq(inboxUpdate(), nil, "an empty mailbox clears an old count")

C = purchase() G.inbox = { { kind = "buyer", id = 1, n = 100, other = { 4, 50 } } } -- two different items in one mail
G.fire("MAIL_SHOW") C.Run() G.deliver() awaited(100, "only the goods of the same kind count")

-- Looting order: money, started stacks, the best craft's materials in balance, goods to sell.
do
  C = G.start() G.stack, G.slots = 20, 6 G.bag[7] = 5
  local function craft(out, a, b) return { key = "r" .. out, kind = "craft", output = out, yield = 1, recipe = out, prof = "X", left = 40, runs = 40, toPost = 0, unitCost = 1, profit = 1, spend = 1, share = 1, inputs = { { id = a, qty = 1, unit = 1, source = "ah" }, { id = b, qty = 1, unit = 1, source = "ah" } } } end
  OneButtonGoldCharDB.plan = { lines = { craft(3, 1, 2), craft(8, 4, 6) }, spend = 1, profit = 1, at = 0 }
  local function m(id, n, kind) return { kind = kind or "buyer", id = id, n = n } end
  G.inbox = { m(6, 20), m(3, 20, "expired"), m(4, 20), m(1, 20), m(1, 20), m(2, 20), m(2, 20), m(7, 10, "expired"), m(9, 1, "seller") }
  local order, take = {}, AutoLootMailItem
  AutoLootMailItem = function(i) order[#order + 1] = G.inbox[i].id take(i) end
  G.trackSlots = true
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.deliver()
  AutoLootMailItem, G.trackSlots = take, nil
  local got = table.concat(order, " ")
  eq(got:sub(1, 3) == "9 7" or got:sub(1, 3) == "7 9", true, "what needs no slot first: " .. got)
  local rest = got:sub(5)
  eq(rest == "1 2 1 2 4" or rest == "2 1 2 1 4" or rest == "2 1 1 2 4" or rest == "1 2 2 1 4" or rest == "2 1 2 1 6" or rest == "2 1 1 2 6" or rest == "1 2 1 2 6" or rest == "1 2 2 1 6", true, "the best craft complete, then the next: " .. got)
  eq(G.slots, 1, "one slot stays free") eq(C.NextStep().run, nil, "crafting is next, not more mail")
  -- a craft that is complete comes off the list
  eq(G.ns.Rank(1, 100), math.huge, "enough of it") eq(G.ns.Rank(3, 100), 3, "goods to sell after materials") eq(G.ns.Rank(99, 100), math.huge, "not in the plan: last")
  G.goods = { { id = 6, price = 1, stock = -1 }, { id = 4, price = 1, stock = -1 } } G.bag[4], G.bag[6] = 20, 0 G.slots = 5
  G.slow = true G.closeMail() G.fire("MERCHANT_SHOW") has(text(), "Item6")
end

-- The mailbox empties itself once per visit.
do
  G.start() G.inbox = { { kind = "expired", id = 5, n = 4 }, { kind = "letter", id = 6, n = 1 } } G.fire("MAIL_SHOW") eq(G.looted, nil, "not before the mail is there")
  G.fire("MAIL_INBOX_UPDATE") eq(G.looted, 1, "by itself") G.deliver() eq(G.bag[5], 4, "collected") eq(#G.inbox, 1, "the letter stays")
  G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_INBOX_UPDATE") eq(G.looted, nil, "once") has(text(), "Collect 1 auction mail")
end

do -- new mail can be about our auctions: look inside once, before the next plan
  local function idle() S.bought() G.bag[5] = 0 S.line().toPost = 0 OneButtonGoldCharDB.posted = { Item5 = { id = 5, qty = 100, cost = 5000 } } end
  local go = "Collect your auction mail at a mailbox"
  idle() eq(text() == go, false, "no news") G.fire("UPDATE_PENDING_MAIL") eq(text(), go, "new mail")
  G.login() eq(text(), go, "also after a /reload")
  G.icon = false eq(text() == go, false, "read meanwhile") G.icon = nil
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.closeMail() eq(text() == go, false, "other mail left unread does not send us back")
  G.fire("MAIL_SHOW") G.inbox = { { kind = "expired", id = 5, n = 100 } } G.fire("MAIL_INBOX_UPDATE") G.closeMail() G.icon = false eq(text(), go, "auction mail left inside, also without the icon")
  G.icon = nil idle() OneButtonGoldCharDB.posted = {} G.fire("UPDATE_PENDING_MAIL") eq(text() == go, false, "nothing of ours can have sold")
  local sale = { key = "1", name = "Item5", left = 0, due = G.clock + 60, unit = 100 } OneButtonGoldCharDB.sold = { sale }
  eq(text() == go, false, "that sale was paid") sale.left = 1 eq(text(), go, "its money may be there")
end

do -- from the mailbox to the Auction House with mail left: the goods in the bags are posted, and no mail is collected from there
  S.bought() G.slots = 0 G.inbox = { { kind = "seller", id = 5, n = 1 } }
  G.fire("MAIL_SHOW") G.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.Auctioneer) eq(G.ns.at.mail, true, "another window closed")
  G.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.MailInfo) eq(G.ns.at.mail, nil, "left the mailbox")
  S.arrive(5) has(text(), "Post 100 Item5")
end

do -- a smaller mail with the same goods arrives while we take one: that one still left
  G.start() G.inbox = { { kind = "expired", id = 5, n = 4 } }
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE")
  table.insert(G.inbox, { kind = "expired", id = 5, n = 2 }) G.fire("MAIL_INBOX_UPDATE")
  G.deliver() eq(#G.inbox, 0, "both are collected") eq(G.bag[5], 6, "without a wait")
end
