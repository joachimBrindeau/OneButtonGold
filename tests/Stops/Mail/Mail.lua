-- Exercises collecting mail.
local G, S = ...
local eq, has = G.eq, G.has
local text, line, said, flip, bought = S.text, S.line, S.said, S.flip, S.bought
local purchase, inboxUpdate, find, awaited, two = S.purchase, S.inboxUpdate, S.find, S.awaited, S.two

local WAITING = "Waiting for more mail..."
local function click() G.ns.Core.Run() end
local function update() G.fire("MAIL_INBOX_UPDATE") end
local function collect(inbox) -- opens the mailbox, with these mails if told, and clicks
  G.inbox = inbox or G.inbox
  G.fire("MAIL_SHOW") click()
end
local function ticks(n) for _ = 1, n do G.tick() end end
local function refuse(id) G.fire("MAIL_FAILED", id) G.tick() end -- the game tells at most the ID of an item
local function leaves() table.remove(G.inbox, G.looted) G.looted = nil end -- the mail we take, its goods not yet in the bags
local function mail(kind, id, n) return { kind = kind, id = id, n = n } end
local function letters(first) for i = first, 100 do G.inbox[i] = mail("letter", 4, 1) end end -- up to the most the inbox shows
local function posted(qty) OneButtonGoldCharDB.posted.Item5 = { id = 5, qty = qty, cost = qty * 50 } end
local function sales(id) return OneButtonGoldDB.sales["PvP Horde"]["Item" .. id] end
local function nothing() has(text(), "Nothing to do now") end
local function skipped(id) return said("The game did not hand over Item" .. id .. ". Skipped for now. Try again after this run.") end

---------------------------------------------------------------- refusals and timeouts at the mailbox
purchase()
G.fire("MAIL_SHOW") has(text(), "Collect ") click()
for _ = 1, 41 do G.tick() eq(text(), "Collecting mail: Item1...", "waiting for the same mail") end
eq(said("did not hand over"), false, "patient until the 6.3-second timeout")
G.tick() eq(skipped(1), true, "does not guess at the cause")
eq(G.tick(), 0, "stops checking")
click() G.pending = true ticks(80) has(text(), "Collecting mail: ") G.pending = nil -- the server is slow
G.said = {} G.looted = nil refuse()
eq(skipped(1), true, "an unnamed refusal has no known cause")
awaited(200, "still awaited") has(text(), "Collect ")
click() G.deliver() eq(G.bag[1], 200, "works when retried") eq(next(OneButtonGoldCharDB.mail), nil, "nothing awaited")

for slots = 0, 1 do -- room can change while a command is waiting
  purchase() collect()
  G.slots = slots refuse()
  eq(said("No bag space for Item1. Make room and try again."), slots == 0, "give the action when no bag can take the item")
  eq(skipped(1), slots == 1, "a reserved slot is not a full bag")
  awaited(200, "still awaited")
end

purchase()
G.inbox[2] = G.inbox[1]
collect() leaves() G.pending = true
G.tick() eq(G.looted, nil, "the next loot waits for the server even after the first mail is gone")
G.pending = nil G.tick() eq(G.looted, 1, "the next loot can start now")

do -- two ready sales, without waiting the old 300 ms between them
  bought()
  collect({ mail("seller", 5, 2), mail("seller", 5, 2) })
  local check = G.tickers[#G.tickers]
  eq(check.every, 0.15, "use the native Open All Mail cadence")
  leaves()
  check.f(check)
  eq(G.looted, 1, "a ready command can start at the first 150 ms check")
  G.deliver() update()
  eq(sales(5).sold, 4, "both identical sales count exactly once")
end

do -- Equal payouts can include different deposits and need not represent equal earnings.
  bought()
  G.ns.Ledger.Posted(5, 4, 50)
  local first = { kind = "seller", id = 5, n = 2, cash = 1000, bid = 1000, deposit = 50 }
  local second = { kind = "seller", id = 5, n = 2, cash = 1000, bid = 800, deposit = 240 }
  G.inbox = { first, second }
  G.fire("MAIL_SHOW") G.pending = true
  update()
  table.remove(G.inbox, 1) update()
  eq(OneButtonGoldCharDB.earned, 850, "the first payout was collected by hand")
  G.pending = nil
  click() G.deliver()
  eq(OneButtonGoldCharDB.earned, 1510, "each sale subtracts its own deposit and item cost")
end

do -- one refused return must not keep the remaining mail from being taken
  bought()
  local char = OneButtonGoldCharDB
  posted(4) char.returning[5] = 4
  collect({ mail("cancelled", 5, 4) })
  G.looted, G.pending = nil, true
  G.inbox[2] = mail("seller", 7, 2)
  G.fire("MAIL_FAILED", 5) update() G.tick()
  eq(G.looted, nil, "a named refusal still waits for the pending command")
  G.pending = nil G.tick()
  eq(G.looted, 2, "skip the refused item and take the other mail")
  G.inbox[3] = mail("cancelled", 5, 4)
  char.returning[5] = 8
  G.deliver() update()
  eq(G.looted, nil, "do not retry either mail for the refused item on the next inbox update")
  eq(skipped(5), true, "name the refused item and next step")
  eq(#G.said, 1, "one message for the refusal")
  eq(char.returning[5], 8, "the refused returns still wait")
  eq(char.posted.Item5.qty, 4, "the refused return does not settle the posted goods")
  eq(sales(7).sold, 2, "the following sale counts once")
  click() G.deliver()
  eq(char.returning[5], nil, "the player can retry the return with a new click")
  eq(line().toPost, 108, "each retried return counts exactly once")
end

-- One attachment is taken, then the native command refuses another
purchase()
G.inbox[1].stacks = 2 collect()
G.inbox[1].stacks, G.inbox[1].n, G.looted = 1, 100, nil
G.add(1, 100) G.inbox[2] = mail("seller", 7, 2)
refuse(1)
eq(G.looted, 2, "the partial refusal does not block the sale")
awaited(100, "only the attachment that reached the bags is deducted")
G.deliver() update()
awaited(100, "the refused attachment is still awaited")
click() G.deliver()
awaited(nil, "the remaining attachment counts once when retried")
eq(G.bag[1], 200, "both attachments reached the bags")

do -- a refusal report cannot override the inbox or leak to the next command
  bought()
  local back = mail("expired", 5, 2)
  collect({ back, back })
  G.fire("MAIL_FAILED", 5) leaves()
  G.tick() eq(G.looted, 1, "a mail that actually left does not exclude its item")
  G.looted = nil G.tick() has(text(), "(2 of 2)")
  G.looted = 1 G.deliver() update()
  eq(line().toPost, 104, "both returns count once despite the event")
end

for _, failure in ipairs({ false, 7 }) do -- no item ID or an unrelated item ID
  purchase() collect()
  G.looted = nil G.inbox[2] = mail("seller", 7, 2)
  refuse(failure or nil)
  eq(G.looted, 2, "an error that names no goods of this mail does not keep the others")
  G.deliver() eq(G.looted, nil, "nor is the refused one tried again by itself")
  awaited(200, "the uncollected purchase still waits")
end

-- The game can say "Item was not found" and nothing more: then the wait ends, and the others follow.
purchase() collect()
G.looted = nil G.inbox[2] = mail("seller", 7, 2) G.inbox[3] = mail("seller", 8, 1)
ticks(42)
eq(G.looted, 3, "goes on without an answer")
G.looted = nil refuse() eq(G.looted, 2, "also past a sale the game keeps")
G.deliver() eq(text():find("Collecting"), nil, "and ends") eq(#G.inbox, 2, "with both still there")

do -- Blizzard can publish the next batch later, after the last collectable mail left
  local function drain()
    bought()
    C_Mail.CanCheckInbox = function() return false, 5 end
    G.inbox[1], G.inbox[2], G.hidden = mail("seller", 5, 2), mail("seller", 5, 1), 2
    letters(3)
    G.openMail() G.deliver()
  end
  local function refill(full)
    G.inbox[99] = mail("cancelled", 5, 4)
    G.hidden = full and 1 or 0
    if not full then G.inbox[100] = mail("seller", 5, 3) end
    update()
  end
  drain() eq(text(), WAITING, "one take made room for a native refresh")
  eq(G.ns.Core.NextStep().run, nil, "no second click is needed")
  G.inbox[1], G.hidden = mail("letter", 6, 1), 3
  update() eq(G.looted, nil, "new mail at the same shown count is not evidence that the batch refilled")
  eq(text(), WAITING, "unrelated new mail does not consume the continuation")
  refill(false) eq(G.looted, 100, "the next batch starts without a click or trip")
  G.deliver() update()
  eq(sales(5).sold, 6, "both batches' sales count exactly once")
  eq(line().toPost, 104, "the hidden cancelled auction counts exactly once")

  drain() G.slots, G.stack, G.bag[5] = 0, 100, 100
  refill(true) eq(G.looted, nil, "a full bag prevents taking the new return")
  eq(text() == WAITING, false, "the new batch arrived even if it did not fit")
  G.slots = 1000 update()
  eq(G.looted, nil, "the refill does not re-arm when no new mail was taken")

  drain() G.closeMail() refill(false)
  eq(G.looted, nil, "walking away cancels the overflow continuation")

  drain() eq(G.tickers[#G.tickers].every, 5 + G.ns.ANSWER, "include the native refresh throttle in the wait limit")
  G.second()
  eq(text() == WAITING, false, "a native refresh cannot leave the button waiting forever")
  refill(false) eq(G.looted, nil, "a refill after timeout does not restart collection")

  drain() refill(false) G.deliver()
  G.hidden = 1
  G.inbox[99] = mail("seller", 7, 1) update()
  G.inbox[99] = nil -- the player takes it with no addon command in flight
  update()
  eq(text() == WAITING, false, "hand-looted mail does not arm a continuation")
  G.inbox[99], G.hidden = mail("seller", 7, 3), 0
  update() eq(G.looted, nil, "mail after a hand-looted sale still waits for a click")

  bought()
  G.inbox[1], G.hidden = mail("cancelled", 5, 4), 2
  letters(2)
  G.openMail()
  G.looted = nil G.fire("MAIL_FAILED", 5)
  G.inbox[99], G.inbox[100] = mail("seller", 7, 1), mail("seller", 7, 2)
  G.tick() G.deliver()
  refill(false) G.deliver()
  eq(G.inbox[1].kind, "cancelled", "the refused item still waits after a native refill")
  eq(G.inbox[99].kind, "cancelled", "another return for that item is still excluded")
  eq(sales(5).sold, 3, "sale gold for the refused item remains eligible")
end

purchase() -- leaving while a mail is on its way
G.inbox[2] = mail("expired", 3, 4)
collect() G.closeMail() G.tick()
eq(G.tick(), 0, "stops checking") eq(sales(3), nil, "a mail not taken is not recorded")
awaited(200, "still awaited")

for _, reopen in ipairs({ false, true }) do -- The second parcel has not been mailed yet.
  purchase()
  G.inbox[1].n = 150
  collect() G.closeMail()
  if reopen then G.fire("MAIL_SHOW") end
  G.deliver() -- the first parcel arrives in the bags after closing or reopening
  if reopen then update() end
  eq(G.bag[1], 150, "the first parcel reached the bags")
  awaited(50, "only the second parcel is still awaited")
  eq(G.ns.Owned(1), 200, "goods that reached the bags no longer count as incoming")
end

purchase() -- opened again before the next look: an inbox that has not loaded does not mean the mail was taken
collect() G.closeMail()
do
  local inbox = G.inbox
  G.inbox, G.looted = {}, nil G.fire("MAIL_SHOW") G.tick()
  awaited(200, "still awaited") eq(G.tick(), 0, "the old collection ended")
  G.inbox = inbox update() G.deliver() eq(G.bag[1], 200, "collected once it loaded")
end

purchase()
collect() eq(G.looted, 1, "the first collection was sent")
G.pending, G.looted = true, nil -- native command still pending after the window closes
G.closeMail() G.openMail() click()
eq(G.looted, nil, "reopening does not start a second command while the first is pending")
G.pending = nil update()
eq(G.looted, 1, "auto-collection resumes once the inbox is ready")

for _, taken in ipairs({ true, false }) do -- opened again before the next look: the new inbox tells whether the mail we were taking left
  for _, kind in ipairs({ "seller", "expired" }) do
    bought() posted(40)
    G.inbox = { { kind = kind, id = 5, n = 40, bid = 4000, cash = 3800 } }
    G.openMail() G.closeMail() G.looted = nil
    if taken then G.inbox = {} end
    G.slots = 0 G.openMail() update()
    local p = OneButtonGoldCharDB.posted.Item5
    eq(p and p.qty, not taken and 40 or nil, kind .. (taken and ": counted" or ": still there"))
    if kind == "expired" then eq(line().toPost, taken and 140 or 100, "to post again, once") end
    G.slots = 1000
  end
end

flip() -- expired goods collected after buying the same item from a vendor
G.slow = true click() G.add(5, 20) G.fire("MERCHANT_CLOSED")
collect({ mail("expired", 5, 4) }) G.deliver()
eq(line().toPost, 24, "counted once") eq(line().left, 76, "nobody knew of these 4: they replace as many purchases")
flip() posted(14) OneButtonGoldCharDB.listed[5] = 10
G.ns.Ledger.Returned({ kind = "expired", id = 5, item = "Item5" }, 4) eq(line().left, 96, "also while others are still on sale")
flip() posted(4) OneButtonGoldCharDB.returning[5] = 4
G.ns.Ledger.Returned({ kind = "cancelled", id = 5, item = "Item5" }, 4) eq(line().left, 100, "the plan knew of these: they replace no purchases") eq(line().toPost, 4, "to post again")

---------------------------------------------------------------- mail collected by hand

purchase()
G.clock = G.clock + 3600 eq(inboxUpdate(), 200, "still in the mailbox: awaited")
G.inbox, G.hidden = {}, 1 eq(inboxUpdate(), 200, "more mail than shown: awaited")
G.hidden = 0 eq(inboxUpdate(), nil, "gone from the mailbox: collected by hand")
purchase()
G.inbox = {}
G.clock = G.clock + 3600 eq(inboxUpdate(), 200, "the game has not told about its mail yet, however long it takes")
G.fire("UPDATE_PENDING_MAIL") eq(inboxUpdate(), 200, "a mail notification does not identify this purchase")
G.inbox = { mail("buyer", 1, 50) } eq(inboxUpdate(), 200, "the first parcel is not the whole purchase")
G.inbox[2] = mail("buyer", 1, 150) eq(inboxUpdate(), 200, "the whole purchase is visible")
G.inbox = {} eq(inboxUpdate(), nil, "it came, and is gone from the mailbox")

do -- collected by hand right after buying, one mail after the other
  local function left() update() return OneButtonGoldCharDB.mail[1] end
  purchase() G.slots = 0 G.inbox = { mail("buyer", 1, 150), mail("buyer", 1, 50), mail("buyer", 4, 7) }
  G.fire("MAIL_SHOW") eq(left(), 200, "all there") eq(OneButtonGoldCharDB.mail[4], 7, "one we did not know of")
  table.remove(G.inbox, 1) eq(left(), 50, "the first one is taken") eq(left(), 50, "counted once")
  table.remove(G.inbox, 1) eq(left(), nil, "all taken, although just bought") eq(OneButtonGoldCharDB.mail[4], 7, "the other stays")
  OneButtonGoldCharDB.mail[1] = 30 eq(left(), nil, "forgotten although another purchase waits") eq(OneButtonGoldCharDB.mail[4], 7, "that one stays")
end

purchase() G.slots = 0 -- A new letter pushes the oldest purchase past Blizzard's 100-mail inbox cap.
letters(2)
G.openMail() awaited(200, "purchase is visible")
G.inbox[1], G.hidden = mail("letter", 4, 1), 1
update() awaited(200, "purchase hidden by new mail was not collected")
G.closeMail() awaited(200, "still awaited after leaving the overflowed inbox")

do -- no mail icon: no trip to an empty mailbox
  local function waits(n, what) text() awaited(n, what) end
  purchase() G.fire("AUCTION_HOUSE_CLOSED") G.icon = false waits(200, "just bought")
  G.clock = G.clock + 3600 waits(200, "no mail yet") G.login() waits(200, "nor after a /reload") G.icon = nil G.fire("UPDATE_PENDING_MAIL") waits(200, "the icon shows") G.icon = false waits(200, "the icon going away does not identify the letter")
  G.inbox = { mail("buyer", 1, 200) } eq(inboxUpdate(), 200, "the purchase arrived")
  G.inbox = {} eq(inboxUpdate(), nil, "the purchase is no longer there")
  OneButtonGoldCharDB.mail[1] = 200 G.login() waits(nil, "after a /reload too") G.icon = nil G.fire("UPDATE_PENDING_MAIL") waits(200, "the icon came late")
  G.icon = false waits(nil, "gone") G.icon = nil G.fire("UPDATE_PENDING_MAIL") waits(nil, "other mail brings nothing back")
  for _, hidden in ipairs({ 0, 1 }) do -- seen but left in the mailbox, or not all in view
    purchase() G.fire("AUCTION_HOUSE_CLOSED") G.slots, G.hidden = 0, hidden
    G.openMail() G.closeMail() G.icon = false waits(200, "still in the mailbox")
  end
end

G.start() -- only auction mail is taken, and never one that asks for gold
G.inbox = { mail("letter", 4, 1), { kind = "buyer", id = 4, n = 1, cod = 500 } }
G.fire("MAIL_SHOW") nothing()

---------------------------------------------------------------- mail limits
purchase() G.inbox[1].n = 150 collect() G.deliver() awaited(50, "the rest is still on its way")
purchase() -- nothing is forgotten away from the mailbox, or while collecting
G.clock = G.clock + 3600 local inbox = G.inbox G.inbox = {} update() awaited(200, "the mailbox is closed")
G.inbox = inbox collect() G.inbox = {} update() awaited(nil, "gone from the mailbox") G.tick() awaited(nil, "counted once")

local sold = mail("seller", 5, 60)
local function swap(mine, other) -- another mail arrives in the moment that the one we take leaves
  collect({ mine }) G.inbox, G.looted = { other }, nil G.tick()
end
for what, other in pairs({ ["the sale is recorded"] = mail("letter", 4, 1), ["a sale with another item"] = mail("seller", 4, 60),
  ["a sale with another count"] = mail("seller", 5, 50), ["a sale with another cash"] = { kind = "seller", id = 5, n = 60, cash = 7 } }) do
  bought() swap(sold, other)
  eq(sales(5).sold, 60, what) eq(said("did not hand over"), false, "no false alarm")
end
two() G.fire("MERCHANT_CLOSED") find(5).held = 4
collect({ sold, sold, mail("expired", 5, 4), mail("expired", 5, 3) }) G.deliver()
eq(sales(5).sold, 120, "sales add up") eq(sales(5).expired, 7, "expiries add up")
eq(find(5).toPost, 7, "to be posted again") eq(find(5).held, nil, "at a new price") eq(find(3).toPost, 0, "not the other product")

bought() -- a purchase that looks like the expired goods being collected
swap(mail("expired", 5, 4), mail("buyer", 5, 4)) eq(sales(5).expired, 4, "told apart")
bought() C_Item.GetItemNameByID = function() return "Ore" end -- two qualities of one item have the same name
swap(mail("expired", 5, 4), mail("expired", 4, 4)) eq(line().toPost, 104, "the right quality is back")

bought() -- the mail arrives just as the player walks away
collect({ sold, sold }) G.closeMail() G.inbox, G.looted = { sold }, nil G.tick()
eq(sales(5).sold, 60, "recorded") eq(G.looted, nil, "no other mail is taken")
G.start() G.inbox = { { kind = "seller", id = 5, n = 1, empty = true } } G.fire("MAIL_SHOW") nothing() -- nothing in it

---------------------------------------------------------------- one mail with many attachments
for _, loading in ipairs({ true, 2 }) do -- the inbox header arrived before some or all of its attachment details
  purchase() G.inbox[1].loading, G.inbox[1].stacks = loading, 2
  if loading == 2 then -- the same mail was readable earlier in the visit
    G.slots = 0 G.openMail()
    G.inbox[1].loading = nil update()
    G.inbox[1].loading = 2 awaited(200, "all attachments were previously visible")
  else G.fire("MAIL_SHOW") end
  G.slots = 2 -- fits exactly one stack of 100, but not the full mail
  G.stack = 100
  update()
  eq(G.looted, nil, "a purchase with an unread attachment must not be looted")
  awaited(200, "the unread goods are still awaited")
  G.closeMail() G.login() awaited(200, "still awaited after a reload")
  G.inbox[1].loading, G.slots = nil, 1000
  G.openMail() G.deliver()
  awaited(nil, "readable goods can be collected once") eq(G.bag[1], 200, "all goods reached the bags")
end
for _, kind in ipairs({ "expired", "cancelled" }) do
  bought() posted(4)
  if kind == "cancelled" then OneButtonGoldCharDB.returning[5] = 4 end
  local back = { kind = kind, id = 5, n = 4, stacks = 2 }
  collect({ back })
  eq(G.looted, 1, "asked for the readable " .. kind .. " mail")
  G.pending, back.loading = true, 2
  update() G.tick()
  eq(line().toPost, 100, "unread " .. kind .. " goods are not collected")
  eq(OneButtonGoldCharDB.posted.Item5.qty, 4, "the posted record stays while the mail is unread")
  eq(OneButtonGoldCharDB.returning[5], kind == "cancelled" and 4 or nil, "the returning count stays")
  eq(sales(5), nil, "no expiry recorded yet")
  has(text(), "Collecting mail: ")
  G.pending, back.loading = nil, nil update() G.tick()
  G.deliver() update() G.tick()
  eq(line().toPost, 104, "the " .. kind .. " goods count once when taken")
  eq(OneButtonGoldCharDB.returning[5], nil, "nothing still returning")
  eq(G.tick(), 0, "collection stops checking")
end
bought() -- unread details can remain unavailable after the server command ends
collect({ mail("cancelled", 5, 4) }) G.inbox[1].loading = true G.looted = nil
update()
ticks(42)
eq(G.tick(), 0, "unread mail does not keep a finished command waiting")
eq(line().toPost, 100, "timing out does not count the goods")
G.inbox[1].loading = nil update() G.deliver()
eq(line().toPost, 104, "the mail can still be taken once")

for _, kind in ipairs({ "expired", "cancelled", "buyer", "seller" }) do
  for _, other in ipairs({ 5, 6 }) do -- even two identical mails are counted separately
    bought() posted(other == 5 and 8 or 4)
    local char = OneButtonGoldCharDB
    local counts = kind == "cancelled" and char.returning or kind == "expired" and char.expired or kind == "buyer" and char.mail
    if counts then counts[5] = 4 counts[other] = (counts[other] or 0) + 4 end
    local unread = { kind = kind, id = other, n = 4, loading = true }
    collect({ mail("seller", 7, 1), unread, mail(kind, 5, 4) }) G.deliver()
    ticks(21)
    eq(said("did not hand over"), false, kind .. ": unread neighbor does not stall collection")
    eq(#G.inbox, 1, "every readable mail was taken")
    G.closeMail() G.login()
    if kind == "buyer" then eq(char.mail[5], other == 5 and 4 or nil, "only the real purchase was deducted")
    elseif kind == "seller" then eq(sales(5).sold, 4, "the sale survived reload")
    else
      eq(line().toPost, 104, "the return survived reload")
      eq(char.posted.Item5 and char.posted.Item5.qty, other == 5 and 4 or nil, "the posted record was settled")
      eq(counts[5], other == 5 and 4 or nil, "only the real return was deducted") eq(counts[other], 4, "the unread return still waits")
    end
    unread.loading = nil G.openMail() G.deliver()
    eq(#G.inbox, 0, "the unread neighbor can be taken on a later visit")
    if kind == "seller" then eq(sales(5).sold, other == 5 and 8 or 4, "each sale counted once")
    elseif kind == "buyer" then eq(next(char.mail), nil, "each purchase was deducted once")
    else
      eq(line().toPost, other == 5 and 108 or 104, "each return counted once")
      eq(next(counts), nil, "each return was deducted once")
    end
  end
end

-- The first of two mails left the inbox, while the other one can no longer be read. Returns that one.
local function firstLeaves(kind, id)
  local other = mail(kind, id, 4)
  G.slots = 0 G.inbox = { mail(kind, 5, 4), other }
  G.openMail()
  table.remove(G.inbox, 1) other.loading = true update()
  return other
end

do -- one identical return disappears while another's attachment becomes unread
  bought() posted(8)
  local other = firstLeaves("expired", 5) update()
  eq(line().toPost, 100, "do not settle an ambiguous decrease")
  other.loading = nil update()
  eq(line().toPost, 104, "settle once when the other mail is readable")
  update() eq(line().toPost, 104, "do not settle the same return twice")
end

bought() posted(8) -- goods are taken while a mail about other goods becomes unread: that one says nothing about them
firstLeaves("expired", 7) eq(line().toPost, 104, "counted at once")

bought() posted(8) -- an identical return that is still unread arrives before the first one is taken
G.slots = 0 G.inbox = { mail("expired", 5, 4) } G.openMail()
G.inbox[2] = { kind = "expired", id = 5, n = 4, loading = true } update()
table.remove(G.inbox, 1) update() eq(line().toPost, 104, "the first one is taken for certain")

do -- if a visit ends before the ambiguity clears, purchases are still awaited after reload
  bought() OneButtonGoldCharDB.mail[5] = 8
  G.stack, G.bag[5] = 100, 100
  local other = firstLeaves("buyer", 5)
  G.closeMail() G.login()
  eq(OneButtonGoldCharDB.mail[5], 8, "don't order more while the count is unresolved")
  other.loading, G.slots = nil, 1000 G.openMail() G.deliver()
  eq(OneButtonGoldCharDB.mail[5], nil, "a later complete inbox can settle what remains")
end

G.new() AUCTION_EXPIRED_MAIL_SUBJECT = "%s: expired" G.login() -- a language with the item name first
G.inbox = { mail("letter", 4, 1) } G.fire("MAIL_SHOW") nothing()
G.inbox[2] = mail("expired", 5, 4) has(text(), "Collect ")
purchase() G.inbox[1].stacks = 10 collect()
G.inbox[1].stacks, G.inbox[1].n = 4, 80 G.tick() awaited(200, "partly emptied: still awaited in full") has(text(), "Collecting mail: ")
G.deliver() awaited(nil, "every attachment counts")
purchase() G.inbox[1].invoice, G.inbox[1].n = 200, 80 collect() G.deliver() awaited(120, "what is attached counts, not the invoice")

G.start() OneButtonGoldCharDB.mail[1], G.inbox = 200, {} G.fire("UPDATE_PENDING_MAIL") eq(inboxUpdate(), nil, "an empty mailbox clears an old count")

purchase() -- two different items in one mail
collect({ { kind = "buyer", id = 1, n = 100, other = { 4, 50 } } }) G.deliver() awaited(100, "only the goods of the same kind count")

-- Looting order: money, started stacks, the best craft's materials in balance, goods to sell.
do
  G.start() G.stack, G.slots = 20, 6 G.bag[7] = 5
  local function craft(out, a, b) return { key = "r" .. out, output = out, yield = 1, recipe = out, prof = "X", left = 40, runs = 40, toPost = 0, unitCost = 1, profit = 1, spend = 1, share = 1, inputs = { { id = a, qty = 1, unit = 1, source = "ah" }, { id = b, qty = 1, unit = 1, source = "ah" } } } end
  OneButtonGoldCharDB.plan = { lines = { craft(3, 1, 2), craft(8, 4, 6) }, spend = 1, profit = 1, at = 0 }
  local function m(id, n, kind) return mail(kind or "buyer", id, n) end
  G.inbox = { m(6, 20), m(3, 20, "expired"), m(4, 20), m(1, 20), m(1, 20), m(2, 20), m(2, 20), m(7, 10, "expired"), m(9, 1, "seller") }
  local order, take = {}, AutoLootMailItem
  AutoLootMailItem = function(i) order[#order + 1] = G.inbox[i].id take(i) end
  G.trackSlots = true
  G.openMail() G.deliver()
  AutoLootMailItem, G.trackSlots = take, nil
  local got = table.concat(order, " ")
  eq(got:sub(1, 3) == "9 7" or got:sub(1, 3) == "7 9", true, "what needs no slot first: " .. got)
  local rest = got:sub(5)
  eq(rest == "1 2 1 2 4" or rest == "2 1 2 1 4" or rest == "2 1 1 2 4" or rest == "1 2 2 1 4" or rest == "2 1 2 1 6" or rest == "2 1 1 2 6" or rest == "1 2 1 2 6" or rest == "1 2 2 1 6", true, "the best craft complete, then the next: " .. got)
  eq(G.slots, 1, "one slot stays free") eq(G.ns.Core.NextStep().run, nil, "crafting is next, not more mail")
  -- a craft that is complete comes off the list
  eq(G.ns.Rank(1, 100), math.huge, "enough of it") eq(G.ns.Rank(3, 100), 3, "goods to sell after materials") eq(G.ns.Rank(99, 100), math.huge, "not in the plan: last")
  G.goods = { { id = 6, price = 1, stock = -1 }, { id = 4, price = 1, stock = -1 } } G.bag[4], G.bag[6] = 20, 0 G.slots = 5
  G.slow = true G.closeMail() G.fire("MERCHANT_SHOW") has(text(), "Item6")
end

-- The mailbox empties itself once per visit.
do
  G.start() G.inbox = { mail("expired", 5, 4), mail("letter", 6, 1) } G.fire("MAIL_SHOW") eq(G.looted, nil, "not before the mail is there")
  update() eq(G.looted, 1, "by itself") G.deliver() eq(G.bag[5], 4, "collected") eq(#G.inbox, 1, "the letter stays")
  G.inbox = { mail("expired", 5, 4) } update() eq(G.looted, nil, "once") has(text(), "Collect 1 auction mail")
end

do -- new mail can be about our auctions: look inside once, before the next plan
  local function idle() bought() posted(100) G.bag[5] = 0 line().toPost = 0 end
  local go = "Collect your auction mail at a mailbox"
  idle() eq(text() == go, false, "no news") G.fire("UPDATE_PENDING_MAIL") eq(text(), go, "new mail")
  G.login() eq(text(), go, "also after a /reload")
  G.icon = false eq(text() == go, false, "read meanwhile") G.icon = nil
  G.openMail() G.closeMail() eq(text() == go, false, "other mail left unread does not send us back")
  G.fire("MAIL_SHOW") G.inbox = { mail("expired", 5, 100) } update() G.closeMail() G.icon = false eq(text(), go, "auction mail left inside, also without the icon")
  G.icon = nil idle() OneButtonGoldCharDB.posted = {} G.fire("UPDATE_PENDING_MAIL") eq(text() == go, false, "nothing of ours can have sold")
  local sale = { key = "1", name = "Item5", left = 0, due = G.clock + 60, unit = 100 } OneButtonGoldCharDB.sold = { sale }
  eq(text() == go, false, "that sale was paid") sale.left = 1 eq(text(), go, "its money may be there")
end

bought() G.slots = 0 G.inbox = { mail("seller", 5, 1) } -- from the mailbox to the Auction House with mail left: the goods in the bags are posted, and no mail is collected from there
G.fire("MAIL_SHOW") G.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.Auctioneer) eq(G.ns.at.mail, true, "another window closed")
G.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.MailInfo) eq(G.ns.at.mail, nil, "left the mailbox")
S.arrive(5) has(text(), "Post 100 Item5")

G.start() G.inbox = { mail("expired", 5, 4) } -- a smaller mail with the same goods arrives while we take one: that one still left
G.openMail()
table.insert(G.inbox, mail("expired", 5, 2)) update()
G.deliver() eq(#G.inbox, 0, "both are collected") eq(G.bag[5], 6, "without a wait")

do -- a plan is done after returned goods reached the bags, but before the game tells that their mail is empty: they count once
  for _, loaded in ipairs({ true, false }) do
    S.bought() G.fire("MERCHANT_CLOSED") G.bag[5] = 0
    local char, C, trip, waits = OneButtonGoldCharDB, G.ns.Core, G.ns.Time.Trip, true
    char.plan.lines, char.returning[5], char.posted.Item5 = {}, 60, { id = 5, qty = 60, cost = 3000, most = 50 }
    G.ns.Time.Trip = function(id) if waits then G.ns.Sources.loading = true end return trip(id) end
    G.inbox = { { kind = "cancelled", id = 5, n = 60 } }
    G.fire("MAIL_SHOW") if loaded then G.fire("MAIL_INBOX_UPDATE") end
    C.MakePlan() G.eq(C.Planning(), true, "it waits for a way")
    if loaded then G.inbox, G.looted = {}, nil G.add(5, 60) else G.inbox = {} end
    waits = false G.retry() G.frameEnds(3) G.eq(C.Planning(), false, "done")
    if loaded then G.fire("MAIL_INBOX_UPDATE") G.eq(G.ns.ToPost(5), 60, "no more to post than we have")
    else G.eq(char.returning[5], 60, "an inbox that did not load yet tells nothing") end
  end
end
