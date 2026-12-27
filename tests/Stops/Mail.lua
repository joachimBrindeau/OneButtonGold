-- Exercises collecting mail.
local G, S = ...
local eq, has = G.eq, G.has
local text, line, said, flip, bought = S.text, S.line, S.said, S.flip, S.bought
local purchase, inboxUpdate, find, awaited, two = S.purchase, S.inboxUpdate, S.find, S.awaited, S.two
local C

---------------------------------------------------------------- full bags at the mailbox
C = purchase()
G.fire("MAIL_SHOW") has(text(), "Collect ") C.Run()
for _ = 1, 20 do G.tick() eq(text(), "Collecting mail 1 of 1...", "waiting for the same mail") end
eq(said("bags full"), false, "patient for 20 checks")
G.tick() eq(said("Are your bags full?"), true, "then says so") eq(G.tick(), 0, "and stops checking")
C.Run() G.pending = true for _ = 1, 40 do G.tick() end has(text(), "Collecting mail 1 of 1") G.pending = nil -- the server is slow
G.said = {} G.fire("MAIL_FAILED") G.tick() eq(said("Are your bags full?"), true, "at once when the game says it failed")
eq(OneButtonGoldCharDB.mail[1], 200, "still awaited") has(text(), "Collect ")
C.Run() G.deliver() eq(G.bag[1], 200, "works after making room") eq(next(OneButtonGoldCharDB.mail), nil, "nothing awaited")

C = purchase() -- leaving while a mail is on its way
G.inbox[2] = { kind = "expired", id = 3, n = 4 }
G.fire("MAIL_SHOW") C.Run() G.fire("MAIL_CLOSED") G.tick()
eq(G.tick(), 0, "stops checking") eq(OneButtonGoldDB.sales.PvP.Item3, nil, "a mail not taken is not recorded")
eq(OneButtonGoldCharDB.mail[1], 200, "still awaited")

C = flip() -- expired goods collected after buying the same item from a vendor
G.slow = true C.Run() G.add(5, 20) G.fire("MERCHANT_CLOSED")
G.inbox = { { kind = "expired", id = 5, n = 4 } }
G.fire("MAIL_SHOW") C.Run() G.deliver()
eq(line().toPost, 24, "counted once") eq(line().left, 80, "not taken for a purchase")

C = bought() -- a new mail arrives while a sale is being collected
G.inbox = { { kind = "seller", id = 5, n = 60 } }
G.fire("MAIL_SHOW") C.Run()
G.inbox, G.looted = { { kind = "letter", id = 4, n = 1 } }, nil G.tick()
eq(OneButtonGoldDB.sales.PvP.Item5.sold, 60, "the sale is recorded") eq(said("bags full"), false, "no false alarm")

---------------------------------------------------------------- mail collected by hand

purchase()
G.clock = G.clock + 3600 eq(inboxUpdate(), 200, "still in the mailbox: awaited")
G.inbox, G.hidden = {}, 1 eq(inboxUpdate(), 200, "more mail than shown: awaited")
G.hidden = 0 eq(inboxUpdate(), nil, "gone from the mailbox: collected by hand")
purchase()
G.inbox = {}
G.clock = G.clock + 3600 eq(inboxUpdate(), 200, "the game has not told about its mail yet, however long it takes")
G.fire("UPDATE_PENDING_MAIL") eq(inboxUpdate(), nil, "it came, and is gone from the mailbox")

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
  G.fire("MAIL_CLOSED") awaited(200, "still awaited after leaving the overflowed inbox")
end

do -- no mail icon: no trip to an empty mailbox
  local function waits(n, what) text() eq(OneButtonGoldCharDB.mail[1], n, what) end
  purchase() G.fire("AUCTION_HOUSE_CLOSED") G.icon = false waits(200, "just bought")
  G.clock = G.clock + 3600 waits(200, "no mail yet") G.login() waits(200, "nor after a /reload") G.icon = nil G.fire("UPDATE_PENDING_MAIL") waits(200, "the icon shows") G.icon = false waits(nil, "nothing there")
  OneButtonGoldCharDB.mail[1] = 200 G.login() waits(nil, "after a /reload too") G.icon = nil G.fire("UPDATE_PENDING_MAIL") waits(200, "the icon came late")
  G.icon = false waits(nil, "gone") G.icon = nil G.fire("UPDATE_PENDING_MAIL") waits(nil, "other mail brings nothing back")
  for _, hidden in ipairs({ 0, 1 }) do -- seen but left in the mailbox, or not all in view
    purchase() G.fire("AUCTION_HOUSE_CLOSED") G.slots, G.hidden = 0, hidden
    G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.fire("MAIL_CLOSED") G.icon = false waits(200, "still in the mailbox")
  end
end

G.start() -- only auction mail is taken, and never one that asks for gold
G.inbox = { { kind = "letter", id = 4, n = 1 }, { kind = "buyer", id = 4, n = 1, cod = 500 } }
G.fire("MAIL_SHOW") has(text(), "Make a plan")

---------------------------------------------------------------- mail limits
C = purchase() G.inbox[1].n = 150 G.fire("MAIL_SHOW") C.Run() G.deliver() awaited(50, "the rest is still on its way")
C = purchase() -- nothing is forgotten away from the mailbox, or while collecting
G.clock = G.clock + 3600 local inbox = G.inbox G.inbox = {} G.fire("MAIL_INBOX_UPDATE") awaited(200, "the mailbox is closed")
G.inbox = inbox G.fire("MAIL_SHOW") C.Run() G.inbox = {} G.fire("MAIL_INBOX_UPDATE") awaited(nil, "gone from the mailbox") G.tick() awaited(nil, "counted once")

local sold = { kind = "seller", id = 5, n = 60 }
for what, other in pairs({ item = { kind = "seller", id = 4, n = 60 }, count = { kind = "seller", id = 5, n = 50 }, cash = { kind = "seller", id = 5, n = 60, cash = 7 } }) do
  C = bought() -- another sale arrives in the same moment
  G.inbox = { sold } G.fire("MAIL_SHOW") C.Run() G.inbox, G.looted = { other }, nil G.tick()
  eq(OneButtonGoldDB.sales.PvP.Item5.sold, 60, "a sale with another " .. what)
end
C = two() G.fire("MERCHANT_CLOSED") find(5).held = 4
G.inbox = { sold, sold, { kind = "expired", id = 5, n = 4 }, { kind = "expired", id = 5, n = 3 } } G.fire("MAIL_SHOW") C.Run() G.deliver()
eq(OneButtonGoldDB.sales.PvP.Item5.sold, 120, "sales add up") eq(OneButtonGoldDB.sales.PvP.Item5.expired, 7, "expiries add up")
eq(find(5).toPost, 7, "to be posted again") eq(find(5).held, nil, "at a new price") eq(find(3).toPost, 0, "not the other product")

C = bought() -- a purchase that looks like the expired goods being collected
G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_SHOW") C.Run()
G.inbox, G.looted = { { kind = "buyer", id = 5, n = 4 } }, nil G.tick() eq(OneButtonGoldDB.sales.PvP.Item5.expired, 4, "told apart")
C = bought() C_Item.GetItemNameByID = function() return "Ore" end -- two qualities of one item have the same name
G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_SHOW") C.Run()
G.inbox, G.looted = { { kind = "expired", id = 4, n = 4 } }, nil G.tick() eq(line().toPost, 104, "the right quality is back")

C = bought() -- the mail arrives just as the player walks away
G.inbox = { sold, sold } G.fire("MAIL_SHOW") C.Run() G.fire("MAIL_CLOSED") G.inbox, G.looted = { sold }, nil G.tick()
eq(OneButtonGoldDB.sales.PvP.Item5.sold, 60, "recorded") eq(G.looted, nil, "no other mail is taken")
G.start() G.inbox = { { kind = "seller", id = 5, n = 1, empty = true } } G.fire("MAIL_SHOW") has(text(), "Make a plan") -- nothing in it

---------------------------------------------------------------- one mail with many attachments
G.new() AUCTION_EXPIRED_MAIL_SUBJECT = "%s: expired" G.login() -- a language with the item name first
G.inbox = { { kind = "letter", id = 4, n = 1 } } G.fire("MAIL_SHOW") has(text(), "Make a plan")
G.inbox[2] = { kind = "expired", id = 5, n = 4 } has(text(), "Collect ")
C = purchase() G.inbox[1].stacks = 10 G.fire("MAIL_SHOW") C.Run()
G.inbox[1].stacks, G.inbox[1].n = 4, 80 G.tick() awaited(200, "partly emptied: still awaited in full") has(text(), "Collecting mail ")
G.deliver() awaited(nil, "every attachment counts")
C = purchase() G.inbox[1].invoice, G.inbox[1].n = 200, 80 G.fire("MAIL_SHOW") C.Run() G.deliver() awaited(120, "what is attached counts, not the invoice")

G.fire("AUCTION_HOUSE_CLOSED") OneButtonGoldCharDB.mail[1], G.inbox = 200, {} G.fire("UPDATE_PENDING_MAIL") eq(inboxUpdate(), nil, "an empty mailbox clears it")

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
  local add = G.add G.add = function(id, n) -- goods use up slots, as in the game
    G.slots = G.slots - (math.ceil((G.bag[id] or 0) / 20 + n / 20) - math.ceil((G.bag[id] or 0) / 20)) add(id, n)
  end
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.deliver()
  AutoLootMailItem, G.add = take, add
  local got = table.concat(order, " ")
  eq(got:sub(1, 3) == "9 7" or got:sub(1, 3) == "7 9", true, "what needs no slot first: " .. got)
  local rest = got:sub(5)
  eq(rest == "1 2 1 2 4" or rest == "2 1 2 1 4" or rest == "2 1 1 2 4" or rest == "1 2 2 1 4" or rest == "2 1 2 1 6" or rest == "2 1 1 2 6" or rest == "1 2 1 2 6" or rest == "1 2 2 1 6", true, "the best craft complete, then the next: " .. got)
  eq(G.slots, 1, "one slot stays free") eq(C.NextStep().run, nil, "crafting is next, not more mail")
  -- a craft that is complete comes off the list
  eq(G.ns.Rank(1, 100), math.huge, "enough of it") eq(G.ns.Rank(3, 100), 3, "goods to sell after materials") eq(G.ns.Rank(99, 100), math.huge, "not in the plan: last")
  G.goods = { { id = 6, price = 1, stock = -1 }, { id = 4, price = 1, stock = -1 } } G.bag[4], G.bag[6] = 20, 0 G.slots = 5
  G.slow = true G.fire("MAIL_CLOSED") G.fire("MERCHANT_SHOW") has(text(), "Item6")
end

-- The mailbox empties itself once per visit.
do
  G.start() G.inbox = { { kind = "expired", id = 5, n = 4 }, { kind = "letter", id = 6, n = 1 } } G.fire("MAIL_SHOW") eq(G.looted, nil, "not before the mail is there")
  G.fire("MAIL_INBOX_UPDATE") eq(G.looted, 1, "by itself") G.deliver() eq(G.bag[5], 4, "collected") eq(#G.inbox, 1, "the letter stays")
  G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_INBOX_UPDATE") eq(G.looted, nil, "once") has(text(), "Collect 1 auction mail")
end
