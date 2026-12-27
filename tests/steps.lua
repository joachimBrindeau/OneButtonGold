-- lua tests/steps.lua : one fresh fake game per situation the full cycle in run.lua does not meet.
local print = print
local G = dofile("tests/game.lua")
local eq, has = G.eq, G.has
local C
-- The items of a step in the window, and its note. Nil when it is not shown.
local function phase(key) for _, p in ipairs(C.Phases()) do if p.key == key then return p.items, p.note end end end
local function text() return C.NextStep().text end
local function line() return C.Lines()[1] end
local function said(part)
  for _, t in ipairs(G.said) do if t:find(part, 1, true) then return true end end
  return false
end

-- The newest log entry of this kind, and whether its reason or name has this part.
local function entry(kind) local log = NextGoldCharDB.log for i = #log, 1, -1 do if log[i].kind == kind then return log[i] end end end
local function logged(kind, part) local e = entry(kind) return e ~= nil and ((e.why or "") .. " " .. (e.name or "")):find(part, 1, true) ~= nil end

-- The reason of an empty plan, as the window shows it.
local function why(part)
  for _, w in ipairs(NextGoldCharDB.plan.why or {}) do if (w[1] .. " " .. (w[2] or "")):find(part, 1, true) then return true end end
  return false
end

local function lookUp(id) text() G.results(id) end
local function arrive(id) G.fire("AUCTION_HOUSE_SHOW") lookUp(id) end
local function visit(id) G.fire("AUCTION_HOUSE_CLOSED") arrive(id) end
local function plan() G.fire("MERCHANT_SHOW") C.SetBudget(500000) C.MakePlan() end
local function ask() G.asks = true arrive(5) C.Run() end -- Blizzard asks to confirm the post of Item5

-- A vendor sells Item5 for 50c, players sell it for 1000c.
local function flip(stock)
  C = G.start()
  G.scan = { ["5"] = 1000 }
  G.market[5] = { { 1000, 50 } }
  G.goods = { { id = 5, price = 50, stock = stock or -1 } }
  plan()
  eq(#C.Lines(), 1, "one flip planned") eq(line().kind, "vendor", "a vendor flip")
end
local function bought()
  flip()
  for _ = 1, 5 do C.Run() end
  G.fire("MERCHANT_CLOSED")
  eq(line().toPost, 100, "everything bought is to be posted")
end

-- A plan that needs Item1 from the Auction House. Item2 is already in the bags.
local function materials()
  C = G.start()
  G.learn()
  G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED")
  C.SetBudget(500000) C.MakePlan()
  G.bag[2] = 100
  NextGoldCharDB.plan.bought = true -- prices were checked, see the checks before the first purchase
  arrive(1)
  has(text(), "Buy 200 Item1, 20000c")
end
local function quoted() materials() C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) end
local function purchase()
  quoted() C.Run()
  G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("AUCTION_HOUSE_CLOSED")
  eq(NextGoldCharDB.mail[1], 200, "the purchase is awaited")
end

---------------------------------------------------------------- vendor flips
flip()
has(text(), "Buy 100 Item5, 5000c") C.Run() -- one click, five stacks
eq(line().left, 0, "left to buy") eq(line().toPost, 100, "bought goods are to be posted")
eq(G.gold, 995000, "paid the vendor price")
has(text(), "Auction House to post") G.fire("MERCHANT_CLOSED")
arrive(5)
has(text(), "Post 100 Item5 at 1000c") C.Run()
eq(G.posted[1].how, "commodity", "sold as a commodity") eq(line().toPost, 0, "all posted")
has(text(), "Make a plan")

flip(7) -- limited stock
has(text(), "Buy 7 Item5") C.Run() eq(line().left, 0, "never plans more than the vendor has")

flip(30) -- someone else bought most of it since the plan
G.goods[1].stock = 3 G.fire("MERCHANT_UPDATE") has(text(), "Buy 3 Item5")

flip() -- the vendor is now more than 10% dearer than planned
G.goods[1].price = 56 G.fire("MERCHANT_UPDATE")
eq(C.NextStep().run, nil, "a dearer vendor is not offered")
C.Run() eq(G.gold, 1000000, "nothing spent")
G.goods[1].price = 55 G.fire("MERCHANT_UPDATE") has(text(), "Buy 100 Item5, 5500c")
line().inputs[1].unit, G.goods[1].price = 10, 11 has(text(), "Buy 100 Item5, 1100c") -- exactly 10%

flip() -- gold for three only
G.gold = 170 has(text(), "Buy 3 Item5, 150c")

flip() -- goods that leave the bags are not a purchase
C.Run() G.add(5, -4) eq(line().toPost, 100, "using some changes nothing") eq(line().left, 0, "nor what is left")
G.add(5, 4) eq(line().toPost, 100, "getting them back changes nothing")

---------------------------------------------------------------- posting
bought() -- not a commodity
G.items[5] = true G.market[5] = { { 900, 1 }, { 800, 1 }, { 950, 1 } }
G.fire("AUCTION_HOUSE_SHOW") has(text(), "Checking Item5") G.results(5)
has(text(), "Post 100 Item5 at 800c") C.Run()
eq(G.posted[1].how, "item", "posted as an item") eq(G.posted[1][3], 800, "at the lowest buyout") eq(line().toPost, 0, "all posted")

for _, how in ipairs({ "commodity", "item" }) do -- Blizzard asks to confirm the post
  bought()
  G.items[5], G.asks = how == "item" or nil, true
  arrive(5) C.Run()
  eq(G.cached[how], 1, "handed to Blizzard's " .. how .. " frame") eq(line().toPost, 100, "not posted until it leaves the bags")
  G.add(5, -100) eq(line().toPost, 0, "posted once confirmed")
end

bought() -- nobody else sells it, then one absurd listing, then one just below our floor
G.market[5] = {} arrive(5) has(text(), "at 1000c") G.fire("AUCTION_HOUSE_CLOSED")
G.market[5] = { { 99999, 1 } } arrive(5) has(text(), "at 1500c") G.fire("AUCTION_HOUSE_CLOSED")
G.market[5] = { { 53, 1 } } arrive(5) has(text(), "at 53c") G.fire("AUCTION_HOUSE_CLOSED")
G.market[5] = { { 52, 5 } } arrive(5) has(text(), "Make a plan")
eq(line().held ~= nil, true, "held below cost") has(entry("held").why, G.ns.Money(line().held)) -- the window shows the same loss eq(logged("held", "Would lose"), true, "says why") eq(#G.posted, 0, "nothing posted")
G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") eq(line().held, nil, "looks again on the next visit")

bought() -- soulbound goods cannot be posted
G.bound[5] = true G.fire("AUCTION_HOUSE_SHOW") text() eq(#G.searches, 0, "no lookup for bound goods")

bought() -- goods that arrive while a post is on its way do not hide part of it
ask()
G.add(5, 10) G.add(5, -100)
eq(line().toPost, 0, "all 100 were posted")

bought() -- a new plan while a post is on its way
ask()
C.MakePlan() G.add(5, -100)
for _, l in ipairs(C.Lines()) do eq(l.toPost, 0, "a new plan does not forget the post") end

bought() -- a second click while the first post is on its way
ask()
has(text(), "Posting ") C.Run() eq(#G.posted, 1, "posted once")
G.clock = G.clock + 10 has(text(), "Checking Item5") -- no answer: offered again
for _, event in ipairs({ "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_POST_ERROR" }) do
  bought() ask() has(text(), "Posting ") G.fire(event) has(text(), "Checking Item5") -- refused: offered again at once
end

for _, cheap in ipairs({ { 40, 1 }, { 40, 30, 30 } }) do -- one cheap unit, then our own cheap ones
  bought()
  G.market[5] = { cheap, { 1000, 50 } } arrive(5)
  has(text(), "Post 100 Item5 at 1000c")
end

---------------------------------------------------------------- failed purchases
for _, event in ipairs({ "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_FAILED" }) do
  for _, confirmed in ipairs({ false, true }) do
    materials()
    C.Run() has(text(), "Getting final price")
    if confirmed then
      G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) C.Run()
      eq(C.NextStep().run, nil, "waits for the answer")
    end
    G.inbox = {} -- a failed purchase sends nothing
    G.fire(event)
    eq(said("did not go through"), true, "says it failed") eq(next(NextGoldCharDB.mail), nil, "nothing is awaited")
    has(text(), "Checking Item1") eq(#G.searches, 2, "looks the price up again")
    G.results(1) has(text(), "Buy 200 Item1, 20000c")
    G.fire("COMMODITY_PURCHASE_SUCCEEDED") eq(next(NextGoldCharDB.mail), nil, "an answer to nothing is ignored")
  end
end

materials() -- the first click only asks for the price, and 10% more is the limit
C.Run() C.Run() eq(G.started, 1, "asked once") eq(G.confirmed, 0, "not bought without a price")
G.fire("COMMODITY_PRICE_UPDATED", 110, 22000) has(text(), "Confirm 200 Item1, 22000c") eq(G.confirmed, 0, "a second click is needed")
materials()
C.Run() G.fire("COMMODITY_PRICE_UPDATED", 110, 22001) eq(G.cancelled, 1, "one copper above the limit is cancelled")
materials()
G.gold = 19999 has(text(), "Not enough gold for 200 Item1, 20000c") C.Run() eq(G.started, 0, "no purchase without the gold")
materials()
C.Run() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") has(text(), "Checking Item1") -- leaving forgets it

quoted() -- leaving before the answer to a confirmed purchase
C.Run()
G.fire("AUCTION_HOUSE_CLOSED") eq(NextGoldCharDB.mail[1], 200, "paid goods are awaited")
G.fire("AUCTION_HOUSE_SHOW") has(text(), "mailbox") eq(G.confirmed, 1, "never bought twice")

quoted() -- skipping a product drops its quote
C.Skip(line())
eq(G.cancelled, 1, "quote cancelled") has(text(), "Make a plan")

materials() -- a purchase made elsewhere is not ours
C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED") eq(next(NextGoldCharDB.mail), nil, "nothing is awaited")

materials() -- the price never comes
C.Run() G.clock = G.clock + 9 has(text(), "Getting final price")
G.clock = G.clock + 1 has(text(), "Checking Item1") eq(G.cancelled, 1, "asked again after 10 seconds")

materials() -- a material that is not sold in bulk
G.items[1] = true arrive(1) text()
eq(logged("changed", "Not sold in bulk"), true, "says why") C.MakePlan() eq(#C.Lines(), 0, "not planned again")

C = G.start() -- one item both resold and used for crafting
G.scan["2"] = 1000 G.market[2] = { { 1000, 50 } }
G.learn()
plan() eq(#C.Lines(), 2, "a craft and a flip")
local need = 0
for _, l in ipairs(C.Lines()) do need = need + l.left end
for _ = 1, 50 do if C.NextStep().run and (C.NextStep().phase == "ah" or C.NextStep().phase == "vendor") then C.Run() end end
eq(G.bag[2], need, "enough for both")

---------------------------------------------------------------- full bags at the mailbox
purchase()
G.fire("MAIL_SHOW") has(text(), "Collect ") C.Run()
for _ = 1, 20 do G.tick() eq(text(), "Collecting mail 1 of 1...", "waiting for the same mail") end
eq(said("bags full"), false, "patient for 20 checks")
G.tick() eq(said("Are your bags full?"), true, "then says so") eq(G.tick(), 0, "and stops checking")
C.Run() G.pending = true for _ = 1, 40 do G.tick() end has(text(), "Collecting mail 1 of 1") G.pending = nil -- the server is slow
G.said = {} G.fire("MAIL_FAILED") G.tick() eq(said("Are your bags full?"), true, "at once when the game says it failed")
eq(NextGoldCharDB.mail[1], 200, "still awaited") has(text(), "Collect ")
C.Run() G.deliver() eq(G.bag[1], 200, "works after making room") eq(next(NextGoldCharDB.mail), nil, "nothing awaited")

purchase() -- leaving while a mail is on its way
G.inbox[2] = { kind = "expired", id = 3, n = 4 }
G.fire("MAIL_SHOW") C.Run() G.fire("MAIL_CLOSED") G.tick()
eq(G.tick(), 0, "stops checking") eq(NextGoldDB.sales.PvP.Item3, nil, "a mail not taken is not recorded")
eq(NextGoldCharDB.mail[1], 200, "still awaited")

flip() -- expired goods collected after buying the same item from a vendor
G.slow = true C.Run() G.add(5, 20) G.fire("MERCHANT_CLOSED")
G.inbox = { { kind = "expired", id = 5, n = 4 } }
G.fire("MAIL_SHOW") C.Run() G.deliver()
eq(line().toPost, 24, "counted once") eq(line().left, 80, "not taken for a purchase")

bought() -- a new mail arrives while a sale is being collected
G.inbox = { { kind = "seller", id = 5, n = 60 } }
G.fire("MAIL_SHOW") C.Run()
G.inbox, G.looted = { { kind = "letter", id = 4, n = 1 } }, nil G.tick()
eq(NextGoldDB.sales.PvP.Item5.sold, 60, "the sale is recorded") eq(said("bags full"), false, "no false alarm")

---------------------------------------------------------------- mail collected by hand
local function inboxUpdate() G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") local n = NextGoldCharDB.mail[1] G.fire("MAIL_CLOSED") G.tick() G.looted = nil return n end -- leaves before anything is collected
purchase()
G.clock = G.clock + 3600 eq(inboxUpdate(), 200, "still in the mailbox: awaited")
G.inbox, G.hidden = {}, 1 eq(inboxUpdate(), 200, "more mail than shown: awaited")
G.hidden = 0 eq(inboxUpdate(), nil, "gone from the mailbox: collected by hand")
purchase()
G.inbox = {}
G.clock = G.clock + 3600 eq(inboxUpdate(), 200, "the game has not told about its mail yet, however long it takes")
G.fire("UPDATE_PENDING_MAIL") eq(inboxUpdate(), nil, "it came, and is gone from the mailbox")

do -- collected by hand right after buying, one mail after the other
  local function update() G.fire("MAIL_INBOX_UPDATE") return NextGoldCharDB.mail[1] end
  purchase() G.slots = 0 G.inbox = { { kind = "buyer", id = 1, n = 150 }, { kind = "buyer", id = 1, n = 50 }, { kind = "buyer", id = 4, n = 7 } }
  G.fire("MAIL_SHOW") eq(update(), 200, "all there") eq(NextGoldCharDB.mail[4], 7, "one we did not know of")
  table.remove(G.inbox, 1) eq(update(), 50, "the first one is taken") eq(update(), 50, "counted once")
  table.remove(G.inbox, 1) eq(update(), nil, "all taken, although just bought") eq(NextGoldCharDB.mail[4], 7, "the other stays")
  NextGoldCharDB.mail[1] = 30 eq(update(), nil, "forgotten although another purchase waits") eq(NextGoldCharDB.mail[4], 7, "that one stays")
end

do -- no mail icon: no trip to an empty mailbox
  local function waits(n, what) text() eq(NextGoldCharDB.mail[1], n, what) end
  purchase() G.fire("AUCTION_HOUSE_CLOSED") G.icon = false waits(200, "just bought")
  G.clock = G.clock + 3600 waits(200, "no mail yet") C = G.login() waits(200, "nor after a /reload") G.icon = nil G.fire("UPDATE_PENDING_MAIL") waits(200, "the icon shows") G.icon = false waits(nil, "nothing there")
  NextGoldCharDB.mail[1] = 200 C = G.login() waits(nil, "after a /reload too") G.icon = nil G.fire("UPDATE_PENDING_MAIL") waits(200, "the icon came late")
  G.icon = false waits(nil, "gone") G.icon = nil G.fire("UPDATE_PENDING_MAIL") waits(nil, "other mail brings nothing back")
  for _, hidden in ipairs({ 0, 1 }) do -- seen but left in the mailbox, or not all in view
    purchase() G.fire("AUCTION_HOUSE_CLOSED") G.slots, G.hidden = 0, hidden
    G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.fire("MAIL_CLOSED") G.icon = false waits(200, "still in the mailbox")
  end
end

C = G.start() -- only auction mail is taken, and never one that asks for gold
G.inbox = { { kind = "letter", id = 4, n = 1 }, { kind = "buyer", id = 4, n = 1, cod = 500 } }
G.fire("MAIL_SHOW") has(text(), "Make a plan")

---------------------------------------------------------------- limits of a purchase
local function find(id) for _, l in ipairs(C.Lines()) do if l.output == id then return l end end end
local function confirmed() quoted() C.Run() eq(G.confirmed, 1, "confirmed") end
local function awaited(n, what) eq(NextGoldCharDB.mail[1], n, what) end

materials() -- the market has less than we want: two purchases, each with its own limit
G.market[1] = { { 90, 50 }, { 110, 100 }, { 111, 5000 } } visit(1)
has(text(), "Buy 150 Item1, 15500c") C.Run() eq(G.quote[2], 150, "asks for what is cheap enough")
G.fire("COMMODITY_PRICE_UPDATED", 111, 16501) eq(G.cancelled, 1, "the limit is for 150, not for 200") has(text(), "Checking Item1")
G.results(1) C.Run() G.fire("COMMODITY_PRICE_UPDATED", 110, 16500) C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED")
awaited(150, "first part") has(text(), "Checking Item1")
G.market[1] = { { 100, 5000 } } G.results(1) has(text(), "Buy 50 Item1, 5000c")
C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 5000) C.Run() awaited(200, "both parts")

materials() G.gold = 20000 has(text(), "Buy 200 Item1") -- exactly enough gold
materials() G.bag[1], G.bag[2] = 50, 0 -- the shopping list in Auctionator: only what is short and bought here, with our limit
eq(phase("ah")[1].shop, true, "offered at the Auction House") G.ns.Auction.Shop()
eq(#G.shopped, 1, "no vendor goods") eq(G.shopped[1].searchString, "Item1", "by name") eq(G.shopped[1].isExact, true, "exactly")
eq(G.shopped[1].quantity, 150, "what is missing") eq(G.shopped[1].maxPrice, 110.5, "never above our limit") eq(G.started or 0, 0, "buys nothing by itself")
C_AuctionHouse.StartCommoditiesPurchase(1, 150) C_AuctionHouse.ConfirmCommoditiesPurchase(1, 150) awaited(150, "bought in Auctionator: counted")
G.shopped = nil G.fire("AUCTION_HOUSE_CLOSED") G.ns.Auction.Shop() eq(G.shopped, nil, "not elsewhere") eq(phase("ah"), nil, "all bought")
materials() -- too expensive: what is in the bags or on its way is still crafted
G.bag[1], NextGoldCharDB.mail[1], G.market[1] = 61, 40, { { 500, 5000 } } visit(1) text() eq(line().left, 50, "shrunk to what we have")
materials() -- vendor goods are not bought at the Auction House
G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW")
has(text(), "Buy 100 Item2 from Trader Bob") eq(#G.searches, 1, "not looked up")

---------------------------------------------------------------- where the vendor stands, from QuestieDB
do
  local npcs = { [1] = { "Far Bob", "H", { [10] = { { 80, 80 } } } }, [2] = { "Near Ann", "AH", { [10] = { { 30, 40 } } } },
    [3] = { "Enemy", "A", { [10] = { { 1, 1 } } } }, [4] = { "Overseas", "H", { [20] = { { 1, 1 } } } },
    [5] = { "In a dungeon", "H", { [10] = { { -1, -1 } } } }, [6] = { "No map", "H", { [30] = { { 1, 1 } }, [40] = { { 1, 1 } } } }, [7] = { "Nobody's" } }
  local function questie(zones)
    local function get(field) return function(id) return npcs[id][field] end end
    GetLibQuestieDB = function(_, who) eq(who, "NextGold", "says who asks")
      return { Item = { vendors = function(id) return id == 2 and { 1, 2, 3, 4, 5, 6, 7 } or nil end },
        Npc = { name = get(1), friendlyToFaction = get(2), spawns = get(3) },
        Support = { Get = function() return zones or { private = { areaIdToUiMapIdOverride = "return { [30] = 0 }", areaIdToUiMapId = "return { [10] = 11, [20] = 120, [30] = 11 }" } } end } }
    end
  end
  local function away() materials() G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED") end
  away() questie() has(text(), "Buy 100 Item2 from Near Ann") eq(C.NextStep().run ~= nil, true, "can be clicked")
  C.Run() eq(G.pin.map, 11, "on the right map") eq(G.pin.x, 0.3, "x") eq(G.pin.y, 0.4, "y") eq(G.tracked, true, "with an arrow") eq(said("Near Ann is marked"), true, "says so")
  G.place = { 90, 90, 0, 1 } has(text(), "from Far Bob") -- the nearest from where we stand now
  G.place = { 0, 0, 0, 2 } has(text(), "from Overseas") eq(C.NextStep().run ~= nil, true, "another continent")
  G.place = {} has(text(), "from Trader Bob") eq(C.NextStep().run, nil, "inside a dungeon: the vendor we saw")
  G.place = { 0, 0, 0, 1 } NextGoldDB.vendor[2].stock = 5 has(text(), "from Trader Bob") -- others may not have a limited item
  NextGoldDB.vendor[2].stock = nil C_Map.CanSetUserWaypointOnMap = function() return false end
  has(text(), "from Near Ann") eq(C.NextStep().run, nil, "named, when the map takes no pin")
  away() questie({}) has(text(), "from Trader Bob") -- its data changed shape
  away() questie() npcs[2][3] = 5 has(text(), "from Trader Bob") -- a broken entry
  away() GetLibQuestieDB = function() end has(text(), "from Trader Bob") -- it refused our version
end

---------------------------------------------------------------- answers that come late, twice or for something else
quoted() -- a second quote replaces the first, and is held to the same limit
G.fire("COMMODITY_PRICE_UPDATED", 105, 21000) has(text(), "Confirm 200 Item1, 21000c")
G.clock = G.clock + 60 has(text(), "Confirm 200 Item1, 21000c")
G.fire("COMMODITY_PRICE_UPDATED", 111, 22200) eq(G.cancelled, 1, "too expensive after all") C.Run() eq(G.confirmed, 0, "not bought")

quoted() -- the server no longer holds the price: a click on Confirm pays nothing, the listings are read again
G.held = 1 has(text(), "Confirm 200 Item1") G.held = 0 C.Run() eq(G.confirmed, 0, "not paid") eq(G.cancelled, 1, "dropped") has(text(), "Checking Item1")
G.results(1) has(text(), "Buy 200 Item1, 20000c") C.Run() eq(G.started, 2, "asked again") has(text(), "Getting final price")
G.held = 30 G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) C.Run() eq(G.confirmed, 1, "then paid") G.held = 0 has(text(), "Buying 200 Item1") eq(G.cancelled, 1, "a paid purchase is never dropped")

confirmed() -- a quote after the confirmation changes nothing
G.fire("COMMODITY_PRICE_UPDATED", 900, 180000) eq(G.cancelled, 0, "too late to cancel") eq(said("cancelled that purchase"), false, "and does not say so") C.Run() eq(G.confirmed, 1, "bought once") awaited(200, "paid")
G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("COMMODITY_PURCHASE_SUCCEEDED") awaited(200, "counted once")
G.fire("COMMODITY_PURCHASE_FAILED") awaited(200, "a failure after the success is not ours")
G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) C.Run() eq(G.confirmed, 1, "nothing left to confirm")

confirmed() -- the answer to a confirmed purchase never comes
G.clock = G.clock + 9 eq(C.NextStep().run, nil, "waits") G.clock = G.clock + 1 has(text(), "mailbox")
eq(G.cancelled, 0, "a paid purchase is not cancelled") awaited(200, "still awaited") C.Run() eq(G.confirmed, 1, "nor bought again")

quoted() -- the ten seconds start at the confirmation
G.clock = G.clock + 9 C.Run() G.clock = G.clock + 5 eq(C.NextStep().run, nil, "still waiting")
G.fire("COMMODITY_PURCHASE_FAILED") G.fire("COMMODITY_PURCHASE_FAILED") awaited(nil, "failed")

materials() -- a failed quote leaves earlier purchases alone
NextGoldCharDB.mail[1] = 30 visit(1) has(text(), "Buy 170 Item1") C.Run() G.fire("COMMODITY_PRICE_UNAVAILABLE") awaited(30, "earlier purchase")
materials() C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED") has(text(), "Getting final price") -- somebody else's success

materials() -- results for another item, or when nothing was asked
G.market[2], G.items[4], G.market[4] = { { 1, 9999 } }, true, { { 1, 9999 } } G.fire("AUCTION_HOUSE_CLOSED")
G.results(1) G.results(2) G.results(4)
G.fire("AUCTION_HOUSE_SHOW") text() G.results(2) has(text(), "Checking Item1") G.results(4) has(text(), "Checking Item1")
G.results(1) has(text(), "Buy 200 Item1, 20000c")
G.clock = G.clock + 29 has(text(), "Buy 200 Item1") eq(#G.searches, 2, "listings are good for 30 seconds")
G.clock = G.clock + 1 has(text(), "Checking Item1") eq(#G.searches, 3, "then looked up again")

for _, busy in ipairs({ "throttled", "loading" }) do -- the server is not ready for a lookup
  materials() G.fire("AUCTION_HOUSE_CLOSED") G[busy] = true G.fire("AUCTION_HOUSE_SHOW")
  has(text(), "Checking Item1") eq(#G.searches, 1, "no lookup while " .. busy)
  G[busy] = false text() eq(#G.searches, 2, "looked up as soon as possible")
end

---------------------------------------------------------------- the plan changes during a purchase
quoted() C.MakePlan() eq(G.cancelled, 1, "a new plan drops the quote") has(text(), "Checking Item3") C.Run() eq(G.confirmed, 0, "nothing bought")
materials() C.MakePlan() has(text(), "Checking Item3") eq(#G.searches, 2, "a new plan looks again")
for _, change in ipairs({ function() C.MakePlan() end, function() C.Skip(line()) end }) do
  confirmed() change() eq(G.cancelled, 0, "a paid purchase is not cancelled") awaited(200, "still awaited")
  C.Run() eq(G.confirmed, 1, "nor bought twice") G.fire("COMMODITY_PURCHASE_FAILED") awaited(nil, "its failure still counts")
end

---------------------------------------------------------------- posting limits
-- A craft of Item3 and a flip of Item5 in one plan.
local function two()
  C = G.start() G.learn()
  G.scan["5"], G.market[5], G.market[3] = 1000, { { 1000, 50 } }, { { 1000, 50 } }
  G.goods[2] = { id = 5, price = 50, stock = -1 }
  plan() eq(#C.Lines(), 2, "two products")
end
local function listed(market, item) bought() G.items[5] = item G.market[5] = market arrive(5) return text() end

has(listed({ { 40, 6 }, { 1000, 500 } }), "at 1000c") -- 6 of 506 are cheap
has(listed({ { 40, 4 }, { 1000, 10 } }), "at 1000c") -- 4 cheap ones against our 100
has(listed({ { false, 1 }, { 900, 1 } }, true), "at 900c") -- only a bid
has(listed({ { 40, 30, true }, { 1000, 50 } }, true), "at 1000c") -- our own
listed({ { 40, 30 }, { 1000, 50 } }, true) eq(line().held ~= nil, true, "not our own") text() text()
local holds = 0
for _, e in ipairs(NextGoldCharDB.log) do if e.kind == "held" then holds = holds + 1 end end
eq(holds, 1, "says it once")
bought() line().unitCost, G.market[5] = 2000, {} arrive(5) text() -- the usual price is below our cost
eq(line().held ~= nil, true, "held") eq(#G.posted, 0, "never below cost")

bought() G.locked[5] = true G.fire("AUCTION_HOUSE_SHOW") text() eq(#G.searches, 0, "no lookup for locked goods")
bought() G.available = 40 arrive(5) has(text(), "Post 40 of 100 Item5") C.Run() eq(line().toPost, 60, "the rest is still to post")
bought() G.available = 0 arrive(5) eq(C.NextStep().run, nil, "nothing can be posted")
bought() G.bag[5] = 130 G.asks = true arrive(5) has(text(), "Post 100 Item5") -- 30 are the player's own
C.Run() G.add(5, -130) eq(line().toPost, 0, "never negative")

two() G.fire("MERCHANT_CLOSED") -- one product at a time
find(3).toPost, G.bag[3], find(5).toPost, G.bag[5] = 10, 10, 20, 20 G.market[5] = { { 10, 500 } }
arrive(5) has(text(), "Checking Item3") eq(find(5).held ~= nil, true, "Item5 is held")
G.results(3) has(text(), "Post 10 Item3") C.Run() eq(find(3).toPost, 0, "posted") eq(find(5).toPost, 20, "the other is untouched")
materials() line().toPost, G.bag[3] = 10, 10 has(text(), "Checking Item3") -- posting comes before buying
materials() C.Run() line().toPost, G.bag[3] = 10, 10 has(text(), "Getting final price") -- but not before a pending purchase

bought() -- leaving without confirming the post
ask() G.fire("AUCTION_HOUSE_CLOSED")
arrive(5) has(text(), "Post 100 Item5") eq(line().toPost, 100, "still to post")

bought() -- the new plan has its own line for goods that are being posted
NextGoldDB.sales.PvP.Item5 = { sold = 100, expired = 0, at = G.clock } ask()
C.MakePlan() eq(#C.Lines(), 1, "one line") eq(line().left, 100, "more to buy") eq(line().toPost, 100, "goods kept")
G.add(5, -100) eq(line().toPost, 0, "posted") eq(line().left, 100, "still to buy")

---------------------------------------------------------------- merchant limits
flip() G.slow = true C.Run() -- goods arrive in two parts
eq(line().toPost, 0, "nothing yet") G.add(5, 12) eq(line().left, 88, "part") eq(line().toPost, 12, "part") G.add(5, 8) eq(line().left, 80, "all") eq(line().toPost, 20, "all")
flip(7) C.Run() G.add(5, 3) eq(line().left, 0, "never negative")
flip() G.goods = { { id = 9, price = 1, stock = -1 }, { id = 5, price = 50, stock = -1 }, { id = 5, price = 54, stock = -1 } } -- only what is planned, first offer
has(text(), "Buy 100 Item5, 5000c") C.Run() eq(G.bag[5], 100, "the right goods") eq(G.bag[9], nil, "nothing else")

materials() G.fire("AUCTION_HOUSE_CLOSED") G.bag[2] = 0 -- materials have the same 10% limit
G.goods = { { id = 3, price = 50, stock = -1 }, { id = 2, price = 56, stock = -1 } } G.fire("MERCHANT_SHOW") eq(C.NextStep().run, nil, "too dear, and Item3 is ours to craft")
G.goods[2].price = 55 has(text(), "Buy 100 Item2, 5500c")

C = G.start() -- small amounts of one item for a craft and for a flip
G.scan["2"] = 1000 G.market[2] = { { 1000, 50 } } G.learn() plan()
find(3).left, find(2).left = 5, 5
for _ = 1, 9 do if C.NextStep().run and (C.NextStep().phase == "ah" or C.NextStep().phase == "vendor") then C.Run() end end
eq(G.bag[2], 10, "five for each") eq(find(2).toPost, 5, "five to post")

---------------------------------------------------------------- mail limits
purchase() G.inbox[1].n = 150 G.fire("MAIL_SHOW") C.Run() G.deliver() awaited(50, "the rest is still on its way")
purchase() -- nothing is forgotten away from the mailbox, or while collecting
G.clock = G.clock + 3600 local inbox = G.inbox G.inbox = {} G.fire("MAIL_INBOX_UPDATE") awaited(200, "the mailbox is closed")
G.inbox = inbox G.fire("MAIL_SHOW") C.Run() G.inbox = {} G.fire("MAIL_INBOX_UPDATE") awaited(nil, "gone from the mailbox") G.tick() awaited(nil, "counted once")

local sold = { kind = "seller", id = 5, n = 60 }
for what, other in pairs({ item = { kind = "seller", id = 4, n = 60 }, count = { kind = "seller", id = 5, n = 50 }, cash = { kind = "seller", id = 5, n = 60, cash = 7 } }) do
  bought() -- another sale arrives in the same moment
  G.inbox = { sold } G.fire("MAIL_SHOW") C.Run() G.inbox, G.looted = { other }, nil G.tick()
  eq(NextGoldDB.sales.PvP.Item5.sold, 60, "a sale with another " .. what)
end
two() G.fire("MERCHANT_CLOSED") find(5).held = 4
G.inbox = { sold, sold, { kind = "expired", id = 5, n = 4 }, { kind = "expired", id = 5, n = 3 } } G.fire("MAIL_SHOW") C.Run() G.deliver()
eq(NextGoldDB.sales.PvP.Item5.sold, 120, "sales add up") eq(NextGoldDB.sales.PvP.Item5.expired, 7, "expiries add up")
eq(find(5).toPost, 7, "to be posted again") eq(find(5).held, nil, "at a new price") eq(find(3).toPost, 0, "not the other product")

bought() -- a purchase that looks like the expired goods being collected
G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_SHOW") C.Run()
G.inbox, G.looted = { { kind = "buyer", id = 5, n = 4 } }, nil G.tick() eq(NextGoldDB.sales.PvP.Item5.expired, 4, "told apart")
bought() C_Item.GetItemNameByID = function() return "Ore" end -- two qualities of one item have the same name
G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_SHOW") C.Run()
G.inbox, G.looted = { { kind = "expired", id = 4, n = 4 } }, nil G.tick() eq(line().toPost, 104, "the right quality is back")

bought() -- the mail arrives just as the player walks away
G.inbox = { sold, sold } G.fire("MAIL_SHOW") C.Run() G.fire("MAIL_CLOSED") G.inbox, G.looted = { sold }, nil G.tick()
eq(NextGoldDB.sales.PvP.Item5.sold, 60, "recorded") eq(G.looted, nil, "no other mail is taken")
C = G.start() G.inbox = { { kind = "seller", id = 5, n = 1, empty = true } } G.fire("MAIL_SHOW") has(text(), "Make a plan") -- nothing in it

---------------------------------------------------------------- making the plan
two()
local items, note = phase("vendor") local auctions, paid = phase("ah")
eq(#items, 2, "a material and a flip") eq(note, 100 * 50 + 100 * 50 .. "c", "what the vendor costs") eq(#auctions, 1, "the other material") eq(paid, 200 * 100 .. "c", "what the Auction House costs") eq(phase("craft")[1].qty, 100, "to craft")
NextGoldCharDB.mail[1], find(5).toPost = 200, 8
eq(phase("ah"), nil, "awaited goods are not bought") eq(#phase("vendor"), 2, "the rest is") eq(phase("collect")[1].qty, 200, "to collect") eq(phase("post")[1].qty, 8, "to post")
C.Skip(C.Lines()[2]) eq(#C.Lines(), 1, "one skipped") eq(find(5) ~= nil, true, "the right one") C.MakePlan() eq(#C.Lines(), 2, "back in the next plan")

flip() C.SetBudget(5000000) eq(C.Budget(), 1000000, "never more than we own") C.SetBudget(nil) eq(C.Budget(), 500000, "half by default")
bought() C.MakePlan() eq(line().left, 0, "enough of these") eq(line().toPost, 100, "goods kept")
flip() G.slow = true C.Run() G.add(5, 20) C.MakePlan() eq(#C.Lines(), 1, "one line") eq(line().left, 80, "the rest") eq(line().toPost, 20, "goods kept")
G.scan = {} C.MakePlan() eq(line().left, 0, "no longer worth buying") eq(line().profit, 0, "no profit promised") eq(line().toPost, 20, "but still to post")

materials() -- goods waiting to be posted are not materials
local mine = { kind = "vendor", output = 1, left = 0, toPost = 200, inputs = {}, unitCost = 1, usual = 100 }
table.insert(C.Lines(), mine) G.bag[1] = 200 C.MakePlan() eq(NextGoldCharDB.plan.spend, 20000, "buys its own")
G.fire("AUCTION_HOUSE_CLOSED") G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") eq(C.NextStep().run, nil, "not crafted away")
G.bag[1] = 0 eq(phase("ah")[1].qty, 200, "goods sold by hand do not raise the need")

C = G.login() eq(#C.Lines(), 2, "the plan survives a reload") eq(NextGoldCharDB.recipes[77].output, 3, "recipes too")
NextGoldCharDB.mail[1], NextGoldDB.sales.PvP.a, NextGoldDB.never.b, NextGoldDB.single[4] = 5, 1, 1, 1 C = G.login()
awaited(5, "awaited mail too") eq(NextGoldDB.vendor[2].price, 50, "vendors too")
eq(NextGoldDB.sales.PvP.a and NextGoldDB.never.b and NextGoldDB.single[4], 1, "all that was learned")

---------------------------------------------------------------- Auctionator still reads the prices
do
  C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") G.fire("AUCTION_HOUSE_SHOW") C.SetBudget(500000)
  G.scanner() G.progress(0.429)
  C.MakePlan() eq(#C.Lines(), 0, "no plan on old prices") eq(text(), "Reading prices for your next plan (42%)...", "says how far") eq(C.NextStep().run, nil, "waits")
  G.finish() eq(#C.Lines(), 1, "planned by itself")
  local plan = NextGoldCharDB.plan G.scanned() eq(NextGoldCharDB.plan, plan, "only when asked")
  G.progress(0.5, "full_") has(text(), "Reading prices for your next plan (50%)") C.MakePlan() G.fire("AUCTION_HOUSE_CLOSED")
  eq(text():find("Reading prices"), nil, "a failed scan blocks nothing") G.scanned() eq(NextGoldCharDB.plan, plan, "and is forgotten")
end
---------------------------------------------------------------- limits that follow the profit
materials() G.ns.Planner.MAX_SLIPPAGE = 2 -- costs 250, sells for 1000: a material may cost double
G.bag[1] = 0 G.ns.Auction.Shop() eq(G.shopped[1].maxPrice, 200.5, "dearer, and still a good profit") eq(said("above my limit"), false, "nothing to say")
line().price = 331 G.ns.Auction.Shop() eq(G.shopped[1].maxPrice, 114.5, "little profit, little room")
G.scan["1"] = 190 G.ns.Auction.Shop() eq(said("above my limit"), true, "says why Auctionator shows none") eq(said("at the top of the window"), true, "and where to click")
NextGoldCharDB.plan.bought = nil C_AuctionHouse.StartCommoditiesPurchase(4, 1) C_AuctionHouse.ConfirmCommoditiesPurchase(4, 1) eq(NextGoldCharDB.plan.bought, nil, "not for the plan")
C_AuctionHouse.StartCommoditiesPurchase(1, 1) C_AuctionHouse.ConfirmCommoditiesPurchase(1, 1) eq(NextGoldCharDB.plan.bought, true, "a purchase by hand starts the plan too")

---------------------------------------------------------------- a price above our limit, bought by hand
materials() G.bag[1] = 0 C_AuctionHouse.StartCommoditiesPurchase(1, 10) G.fire("COMMODITY_PRICE_UPDATED", 110, 1100) eq(said("above my limit"), false, "at the limit")
C_AuctionHouse.StartCommoditiesPurchase(1, 10) G.fire("COMMODITY_PRICE_UPDATED", 111, 1101) eq(said("above my limit"), true, "warned") eq(G.cancelled, 0, "the player decides")
materials() C_AuctionHouse.StartCommoditiesPurchase(4, 10) G.fire("COMMODITY_PRICE_UPDATED", 999, 9990) eq(said("above my limit"), false, "not in the plan")

---------------------------------------------------------------- crafting
local function bench(yield)
  C = G.start() G.yield = yield or 1 G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  G.bag[1], G.bag[2] = 1000, 1000
end
local function open(prof) G.profession = prof G.fire("TRADE_SKILL_LIST_UPDATE") end
bench(5) eq(line().left, 20, "runs of five") eq(phase("craft")[1].qty, 100, "a hundred units") open("Leatherworking") has(text(), "Craft 100 Item3")
G.fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "g", 77) G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 99) eq(line().left, 20, "not our craft")
G.search = "Recipe77" G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77) eq(G.search, "Recipe77", "more to make") line().left, line().toPost = 20, 0
C.Run() eq(G.search, "", "search cleared") eq(line().left, 0, "all crafted") eq(line().toPost, 100, "all to post") eq(G.bag[1], 960, "no more than planned")
G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77) eq(line().toPost, 100, "a craft beyond the plan is the player's") eq(line().left, 0, "never negative")
bench() open("Leatherworking") G.search = "mine" C.Run() eq(G.search, "mine", "the player's own search stays")
bench() open("Tailoring") eq(C.NextStep().run, nil, "another profession")
bench() G.bag[1], NextGoldCharDB.mail[1] = 0, 200 open("Leatherworking") eq(C.NextStep().run, nil, "materials in the mail cannot be used")
bench() open("Leatherworking") G.cooldown = 100 has(text(), "Make a plan") eq(logged("changed", "On cooldown"), true, "says why") eq(line().left, 0, "left out")
for _, who in ipairs({ "linked", "guild", "npc" }) do
  bench() G.viewing = who open("Leatherworking") eq(C.NextStep().run, nil, "not our own window: " .. who)
end

---------------------------------------------------------------- what we learn
local function known() local n = 0 for _ in pairs(NextGoldCharDB.recipes) do n = n + 1 end return n end
for _, who in ipairs({ "linked", "guild", "npc" }) do C = G.start() G.viewing = who G.learn() eq(known(), 0, "recipes of others: " .. who) end
C = G.start() G.slot = { reagentType = 2, required = true } G.learn() eq(known(), 0, "a special reagent is needed")
G.slot.required = false G.learn() eq(known(), 1, "or not")
G.learned, G.list = { [78] = true }, { 78 } G.learn("Tailoring") eq(known(), 2, "one more profession") G.list = nil
G.learned = {} G.learn() eq(known(), 2, "an empty list is not loaded yet") G.learned = { [79] = true, [78] = true } G.learn() eq(NextGoldCharDB.recipes[77], nil, "unlearned")
C = G.start() G.cooldown = 100 G.learn() eq(NextGoldCharDB.recipes[77].stock, 1, "waiting for its cooldown: once")
-- A recipe on cooldown is not planned until it is ready again, so that no materials are bought for it.
do
  local function planned() C.MakePlan() return #C.Lines() end
  C = G.start() G.cooldown = 600 G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(80000)
  eq(planned(), 0, "on cooldown") G.clock = G.clock + 599 eq(planned(), 0, "still") G.clock = G.clock + 1 eq(planned(), 1, "ready again, without opening it") eq(line().left, 1, "once")
  G.charges = 1 G.learn() eq(planned(), 1, "it has a charge left") eq(line().left, 1, "and only one") G.charges = 0 G.learn() eq(planned(), 0, "none left") G.cooldown = nil G.learn() eq(planned(), 1, "over") eq(line().left > 1, true, "no limit")
  -- Making it starts the cooldown, also for the next plan.
  G.cooldown = 600 G.charges = 1 G.learn() C.MakePlan() G.charges = 0 G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77) G.fire("SPELL_UPDATE_COOLDOWN") eq(line().toPost > 0, true, "made")
  G.cooldown = nil G.fire("SPELL_UPDATE_COOLDOWN") G.cooldown = 600 -- of another spell: ours is not forgotten
  G.bag[3] = 0 line().toPost = 0 eq(planned(), 0, "not twice")
end
-- The player switches professions without closing the window: for a moment the name and the list are of different ones.
for _, first in ipairs({ "name", "list" }) do
  C = G.start() G.learned = { [77] = true, [88] = true, [99] = true }
  local lists, old = { Leatherworking = { 77 }, ["First Aid"] = { 88 }, Cooking = { 99 } }, nil
  local function event(prof, list) G.profession, G.list = prof, lists[list] G.fire("TRADE_SKILL_LIST_UPDATE") end
  for _, new in ipairs({ "Leatherworking", "First Aid", "Cooking" }) do
    if old then if first == "name" then event(new, old) else event(old, new) end end
    event(new, new) G.frameEnds() old = new
  end
  local r = NextGoldCharDB.recipes
  eq(known(), 3, "nothing lost, new first: " .. first) eq(r[77].prof, "Leatherworking", first) eq(r[88].prof, "First Aid", first) eq(r[99].prof, "Cooking", first)
  -- Even when they differ for longer, nothing is lost, and the next event puts it right.
  event("Cooking", "Leatherworking") G.frameEnds() eq(known(), 3, "kept") event("Leatherworking", "Leatherworking") G.frameEnds() eq(r[77].prof, "Leatherworking", "put right")
end

local function planned() C.MakePlan() return #C.Lines() end
flip() G.age = 1 eq(planned(), 1, "yesterday's price") G.age = 2 eq(planned(), 0, "an old price") G.age = nil eq(planned(), 0, "a price of unknown age")
-- Auctionator's price history has changed shape: keep the plan we have, and say so.
for what, history in pairs({ gone = false, ["nothing"] = function() end, empty = function() return {} end,
  ["other names"] = function() return { { lowest = 1000, available = 5000 } } end, ["an error"] = function() error("changed") end }) do
  flip() local before = NextGoldCharDB.plan
  Auctionator.Database.GetPriceHistory = history or nil
  local ok = pcall(C.MakePlan)
  eq(ok, true, "no Lua error: " .. what) eq(said("Auctionator has changed"), true, "says so: " .. what) eq(NextGoldCharDB.plan, before, "keeps the plan: " .. what)
end
for _, bind in ipairs({ 1, 4 }) do flip() G.bind = bind eq(planned(), 0, "cannot be sold: " .. bind) end
-- Just after the game starts, items are not loaded: wait for them instead of blaming the prices.
flip() local old = NextGoldCharDB.plan G.bind = nil C.MakePlan() eq(NextGoldCharDB.plan, old, "keeps the plan while loading") eq(text(), "Making your plan...", "says so") eq(C.NextStep().run, nil, "waits")
G.retry() G.bind = 0 G.retry() eq(text() ~= "Making your plan...", true, "done") eq(NextGoldCharDB.plan ~= old, true, "plans by itself once loaded") eq(#C.Lines(), 1, "with the goods")
flip() G.learn() G.bind = nil C.MakePlan() for _ = 1, 21 do G.retry() end eq(#C.Lines(), 0, "gives up") eq(why("still loading"), true, "asks to try again")
eq(why("Learning prices"), false, "does not blame the prices")
flip() NextGoldDB.sales.PvP.Item5 = { sold = 0, expired = 10, at = G.clock } planned() eq(line().left, 50, "did not sell")
NextGoldDB.sales.PvP.Item5 = { sold = 60, expired = 0, at = G.clock } planned() eq(line().left, 120, "sold well")
flip() G.learn() G.days = 4 eq(planned(), 0, "too little history") eq(why("Learning prices: day 4 of 5"), true, "says how far") eq(why("Visit the Auction House once a day"), true, "and what to do") eq(why("Scan at"), false, "the scan is recent")
-- An empty plan gives its main reason and one next move, never more.
do
  local function reason(part, move) eq(planned(), 0, part) eq(#NextGoldCharDB.plan.why, 2, "two rows") eq(why(part), true, part) eq(why(move), true, move) end
  C = G.start() reason("Nothing to make or resell yet", "visit a vendor")
  flip() G.scan = {} reason("Not in the last scan 1 of 1", "later scan")
  flip() G.scan["5"] = 51 reason("Not enough profit 1 of 1", "later scan") eq(why("Learning prices"), false, "enough days")
  flip() G.days = 1 reason("Learning prices: day 1 of 5", "Visit the Auction House once a day")
end
for _, at in ipairs({ -90000, false }) do -- scanned over a day ago, or never
  flip() G.learn() G.fire("MERCHANT_CLOSED") C.Lines()[1].left = 0 NextGoldDB.scans.PvP = at or nil
  local plan = NextGoldCharDB.plan eq(text(), "Go to the Auction House to plan", "no plan on old prices")
  C.AskPlan() eq(G.popup, nil, "asks for no amount") eq(said("too old"), true, "says why") eq(NextGoldCharDB.plan, plan, "the plan stays")
end

C = G.start() -- what a merchant really sells for gold
G.goods = { { id = 5, price = 50, stock = -1, extended = true }, { id = 6, price = 50, stock = -1, extended = true }, { id = 7, price = 0, stock = -1 }, { id = 8, price = 50, stock = -1, stack = 5 } }
G.fire("MERCHANT_SHOW") for id = 5, 7 do eq(NextGoldDB.vendor[id], nil, "not for gold: " .. id) end eq(NextGoldDB.vendor[8].price, 50, "price of one")
G.goods[4].price = 60 G.fire("MERCHANT_UPDATE") eq(NextGoldDB.vendor[8].price, 60, "a new price")
G.fire("MERCHANT_CLOSED") G.goods[4].price = 1 G.fire("MERCHANT_UPDATE") eq(NextGoldDB.vendor[8].price, 60, "not after closing")
flip() G.goods[1].stock = 0 G.fire("MERCHANT_UPDATE") eq(planned(), 0, "sold out")
-- Someone else bought the last one since the plan: it leaves the plan at the vendor, with the reason.
flip(1) G.fire("MERCHANT_CLOSED") has(text(), "Buy 1 Item5 from Trader Bob") eq(C.NextStep().about, "1 in stock when you last looked", "what we know from afar")
G.goods[1].stock = 0 UnitName = function() return "Other Vendor" end G.goods, G.kept = {}, G.goods G.fire("MERCHANT_SHOW") text() eq(line().left, 1, "another vendor says nothing about it") G.fire("MERCHANT_CLOSED")
UnitName = function() return "Trader Bob" end G.goods = G.kept G.fire("MERCHANT_SHOW") has(text(), "Make a plan") eq(line().left, 0, "off the plan")
eq(phase("changes")[1].why, "Sold out", "listed with the reason") eq(logged("changed", "Sold out"), true, "and logged") text() eq(#phase("changes"), 1, "once")
materials() G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED") G.goods = { { id = 2, price = 50, stock = 0 } } G.fire("MERCHANT_SHOW") text()
eq(phase("vendor"), nil, "a material that is sold out is not asked for") eq(line().left, 0, "nor what needs it") eq(#phase("changes"), 1, "with one reason")

---------------------------------------------------------------- a vendor opens
do
  local function visit(before)
    flip() G.fire("MERCHANT_CLOSED") if before then before() end
    G.fire("MERCHANT_SHOW") return line()
  end
  eq(visit().left, 0, "bought without a click") eq(G.gold, 995000, "all of it, once")
  eq(visit(function() G.goods[1].price = 56 end).left, 100, "not above the limit") eq(G.gold, 1000000, "nothing paid")
  eq(visit(function() G.gold = 1000 end).left, 80, "what the gold allows") G.gold = 1000000 G.fire("MERCHANT_UPDATE") eq(line().left, 80, "once per visit") C.Run() eq(line().left, 0, "the button buys the rest")
  visit(function() G.slow = true end) eq(G.gold, 999000, "one stack asked") G.fire("MERCHANT_UPDATE") eq(G.gold, 999000, "never twice")
  G.fire("MERCHANT_CLOSED") G.add(5, 20) eq(line().left, 80, "counted") eq(G.gold, 999000, "leaving stops it")
  visit(function() G.goods[1].refused = ERR_INV_FULL end) G.goods[1].refused = nil G.fire("MERCHANT_UPDATE") eq(line().left, 100, "not again by itself after full bags") C.Run() eq(line().left, 0, "but by a click")
  local id = GetMerchantItemID
  visit(function() GetMerchantItemID = function() end end) eq(line().left, 100, "waits for the goods to load") GetMerchantItemID = id G.fire("MERCHANT_UPDATE") eq(line().left, 0, "then buys")
  flip() eq(line().left, 100, "a plan made at the vendor waits for a click") G.fire("MERCHANT_UPDATE") eq(line().left, 100, "still")
end

---------------------------------------------------------------- vendor goods that arrive late
flip() G.slow = true C.Run() C.Run() eq(G.gold, 999000, "paid once") has(text(), "Buying 0 of 20 Item5...") eq(C.NextStep().run, nil, "no click")
G.add(5, 12) eq(text(), "Buying 12 of 20 Item5...", "shows what arrived") eq(line().toPost, 12, "a part") G.add(5, 8) eq(line().left, 80, "all of it") has(text(), "Buying 0 of 20 Item5...") eq(G.gold, 998000, "the next stack, by itself")
flip() G.slow = true C.Run() G.clock = G.clock + 9 has(text(), "Buying 0 of 20 Item5...") G.clock = G.clock + 1 has(text(), "Buy 100 Item5") -- refused
flip() G.slow = true C.Run() G.fire("UI_ERROR_MESSAGE", 1, "You are too far away.") has(text(), "Buying 0 of 20") G.fire("UI_ERROR_MESSAGE", 1, ERR_INV_FULL) has(text(), "Buy 100 Item5") -- the game says no
flip() G.slow = true C.Run() C.MakePlan() G.add(5, 20) eq(#C.Lines(), 1, "one line") eq(line().left, 80, "counted in the new plan") eq(line().toPost, 20, "to post")
flip() G.slow = true C.Run() G.scan = {} C.MakePlan() eq(#C.Lines(), 0, "no longer planned")
G.add(5, 20) eq(#C.Lines(), 1, "the paid goods return") eq(line().left, 0, "none to buy") eq(line().toPost, 20, "still to post") eq(line().profit, 0, "no profit promised")
flip() G.slow = true C.Run() G.add(5, 20) C.Skip(line()) eq(#C.Lines(), 0, "skipped") G.add(5, 20) eq(line().toPost, 20, "only what arrived after the skip")
flip() G.slow = true C.Run() G.add(5, 20) eq(phase("vendor")[1].bags, 20, "the row tells what is already bought")
C = G.start(true) G.goods = { { id = 5, price = 50, stock = -1 } } G.scan = { ["5"] = 1000 } G.market[5] = { { 1000, 50 } } -- the window offers a refused purchase again by itself
plan() G.fire("MERCHANT_CLOSED") G.slow = true G.fire("MERCHANT_SHOW") eq(NextGoldFrame.go.text, "Buying 0 of 20 Item5...", "waits")
G.clock = G.clock + 10 G.second() has(NextGoldFrame.go.text, "Buy 100 Item5")

C = G.start() -- materials that arrive are not goods to resell
G.scan["2"] = 1000 G.market[2] = { { 1000, 50 } } G.learn() plan() find(2).left, G.slow = 0, true
C.Run() G.add(2, 20) eq(find(2).toPost, 0, "materials stay materials")

---------------------------------------------------------------- one mail with many attachments
G.new() AUCTION_EXPIRED_MAIL_SUBJECT = "%s: expired" C = G.login() -- a language with the item name first
G.inbox = { { kind = "letter", id = 4, n = 1 } } G.fire("MAIL_SHOW") has(text(), "Make a plan")
G.inbox[2] = { kind = "expired", id = 5, n = 4 } has(text(), "Collect ")
purchase() G.inbox[1].stacks = 10 G.fire("MAIL_SHOW") C.Run()
G.inbox[1].stacks, G.inbox[1].n = 4, 80 G.tick() awaited(200, "partly emptied: still awaited in full") has(text(), "Collecting mail ")
G.deliver() awaited(nil, "every attachment counts")
purchase() G.inbox[1].invoice, G.inbox[1].n = 200, 80 G.fire("MAIL_SHOW") C.Run() G.deliver() awaited(120, "what is attached counts, not the invoice")

---------------------------------------------------------------- materials in the bank
materials() G.fire("AUCTION_HOUSE_CLOSED") G.bank[1] = 30
has(text(), "Get 30 Item1 from your bank") eq(C.NextStep().run, nil, "nothing to click")
G.bank[1] = 900 has(text(), "Get 200 Item1 from your bank") -- no more than needed
G.bank[1], G.bag[1] = 30, 1 has(text(), "Get 30 Item1 from your bank") -- the bags are not the bank
G.bag[1] = 20 has(text(), "Get 30 Item1 from your bank") -- one bank visit, before crafting what the bags allow
G.bank[1] = 0 has(text(), "Craft ") G.bank[1] = 30
G.bag[1], NextGoldCharDB.mail[1] = 20, 80
local item = phase("ah")[1]
eq(item.id, 1, "to buy") eq(item.bags, 20, "in the bags") eq(item.mail, 80, "in the mail") eq(item.qty, 70, "still short, without what the bank has")
G.bank[1] = 0 eq(phase("ah")[1].qty, 100, "an empty bank")
materials() G.bank[1] = 50 has(text(), "Buy 150 Item1, 15000c") -- never pays for what the bank has

---------------------------------------------------------------- answers that do not say which purchase they are for
do
  -- A craft that needs 10 Item1 (at most 110 each), and with two also 10 Item4 (at most 66 each).
  local function buying(two)
    C = G.start()
    local inputs = { { id = 1, qty = 2, unit = 100, source = "ah" }, two and { id = 4, qty = 2, unit = 60, source = "ah" } or nil }
    NextGoldCharDB.plan = { lines = { { key = "c", kind = "craft", output = 3, yield = 1, prof = "X", recipe = 77,
      inputs = inputs, left = 5, runs = 5, toPost = 0, unitCost = 200, price = 900, usual = 1000, profit = 0, spend = 0, share = 0 } } }
    NextGoldCharDB.plan.bought = true
    G.market[1], G.market[4] = { { 100, 5000 } }, { { 60, 5000 } }
    arrive(1) has(text(), "Buy 10 Item1")
  end
  local function byHand(id, n)
    C_AuctionHouse.StartCommoditiesPurchase(id, n) G.fire("COMMODITY_PRICE_UPDATED", 100, 100 * n)
    C_AuctionHouse.ConfirmCommoditiesPurchase(id, n)
  end
  local function noConfirm() eq(text():find("Confirm"), nil, "offers the wrong total: " .. text()) C.Run() eq(G.confirmed, 0, "nothing paid") end

  buying() C.Run() eq(G.started, 1, "asked") G.clock = G.clock + 10 lookUp(1)
  G.market[1] = { { 100, 4 } } G.clock = G.clock + 31 lookUp(1) C.Run() -- would now ask for 4
  G.fire("COMMODITY_PRICE_UPDATED", 30, 300) noConfirm() -- the late answer, for 10
  buying(true) C.Run() G.clock = G.clock + 10 G.add(1, 10) lookUp(4) C.Run() -- Item1 came from elsewhere, now Item4
  G.fire("COMMODITY_PRICE_UPDATED", 50, 500) noConfirm() -- the late answer, for Item1

  buying() C.Run() G.clock = G.clock + 10 lookUp(1) has(text(), "Reopen") C.Run() eq(G.started, 1, "not asked while one is unanswered")
  G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) has(text(), "Buy 10 Item1") C.Run() eq(G.started, 2, "asked again")
  G.clock = G.clock + 10 lookUp(1) has(text(), "Reopen") visit(1) has(text(), "Buy 10 Item1")
  buying() C.Run() G.fire("COMMODITY_PRICE_UPDATED", 111, 1101) eq(G.cancelled, 1, "too expensive") lookUp(1) has(text(), "Buy 10 Item1")
  buying() C.Run() C_AuctionHouse.StartCommoditiesPurchase(4, 3) -- by hand, it replaces ours
  G.fire("COMMODITY_PRICE_UPDATED", 60, 180) noConfirm() eq(G.cancelled, 0, "the player's own quote is not cancelled")

  buying() byHand(1, 10) awaited(10, "bought by hand")
  C = G.login() awaited(10, "after a reload") G.fire("AUCTION_HOUSE_SHOW") eq(C.NextStep().run, nil, "nothing left to buy")
  buying() C = G.login() G.fire("AUCTION_HOUSE_SHOW") byHand(1, 6) awaited(6, "a reload does not count it twice")
  buying() byHand(1, 4) C.Run() eq(G.confirmed, 1, "waits for the answer")
  G.fire("COMMODITY_PURCHASE_SUCCEEDED") awaited(4, "kept") G.fire("COMMODITY_PURCHASE_FAILED") awaited(4, "a later failure is not its own")
  lookUp(1) has(text(), "Buy 6 Item1")
  buying() NextGoldCharDB.mail[1] = 3 byHand(1, 4) awaited(7, "added")
  G.fire("COMMODITY_PURCHASE_FAILED") awaited(3, "taken back, the earlier purchase stays")
  buying() C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() C.Run() eq(G.confirmed, 1, "confirmed once") awaited(10, "counted once")
  G.fire("COMMODITY_PURCHASE_SUCCEEDED") awaited(10, "still once")

  buying() C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() C_AuctionHouse.StartCommoditiesPurchase(4, 3)
  has(text(), "Buying 10 Item1...") G.fire("COMMODITY_PURCHASE_FAILED") awaited(10, "it may be the other one that failed")
  buying() byHand(1, 4) byHand(1, 3) G.fire("COMMODITY_PURCHASE_FAILED") awaited(7, "either payment may have failed")
  buying() G.fire("COMMODITY_PURCHASE_SUCCEEDED") C.Run() G.clock = G.clock + 10 lookUp(1) has(text(), "Reopen") -- a stray answer is not credit for later
  buying(true) C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() G.clock = G.clock + 10 lookUp(4)
  has(text(), "Reopen") G.fire("COMMODITY_PURCHASE_SUCCEEDED") has(text(), "Buy 10 Item4") -- a payment needs its answer too

  G.new() G.load({}, function(f) return not G.window(f) end) -- before login: no errors
  C_AuctionHouse.StartCommoditiesPurchase(1, 2) C_AuctionHouse.ConfirmCommoditiesPurchase(1, 2) C_AuctionHouse.PlaceBid(9, 1)

  local function completed(auction, n, what) G.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", auction) eq(NextGoldCharDB.mail[8], n, what) end
  buying() C_AuctionHouse.PlaceBid(9, 500) eq(NextGoldCharDB.mail[8], nil, "a bid is not a purchase")
  completed(5, nil, "another auction") completed(9, 1, "bought") completed(9, 1, "once")
  C_AuctionHouse.PlaceBid(404, 500) completed(404, 1, "already sold")
end

---------------------------------------------------------------- professions whose recipes we do not know yet
do
  C = G.start() eq(text(), "Make a plan", "no professions")
  G.professions = { "Herbalism", false, "Mining", "Tailoring", false, "Fishing" }
  local step = C.NextStep()
  eq(step.text, "Open Tailoring", "past the empty slots") eq(step.spell, "Tailoring", "its spell") eq(step.run, nil, "the player casts it") eq(step.run, nil, "not us")
  G.learned = {} G.learn("Tailoring") step = C.NextStep()
  eq(step.text, "Open Mining", "nothing usable in Tailoring, not asked again") eq(step.spell, "Smelting", "Mining opens with Smelting")
  for _, view in ipairs({ "linked", "guild", "npc" }) do G.viewing = view G.learn("Mining") G.viewing = nil eq(text(), "Open Mining", view .. " window is not ours") end
  G.learn("Mining") eq(text(), "Make a plan", "gathering is never offered")
  G.fire("PLAYER_LOGIN") eq(text(), "Make a plan", "nor asked again after the next login")
  C = G.start() G.professions = { false, "Mining", false } eq(text(), "Open Mining", "between empty slots")

  C = G.start() G.learn("Mining") G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  G.bag = { [1] = 200, [2] = 100 } G.professions = { "Mining", "Tailoring" }
  eq(#phase("craft"), 1, "a craft is planned")
  eq(phase("craft")[1].spell, "Smelting", "its row opens the profession") G.profession = "Mining" eq(phase("craft")[1].spell, nil, "not when it is open") G.profession = nil
  -- A click on a craft finds its recipe in Blizzard's list, now or when its profession opens.
  local craft = phase("craft")[1].craft
  local function opens(prof) G.profession = prof G.fire("TRADE_SKILL_LIST_UPDATE") G.second() end
  local function closes() G.profession = nil G.fire("TRADE_SKILL_CLOSE") end
  G.ns.Craft.Find(craft) eq(G.search, nil, "still closed") opens("Mining") eq(G.search, "Recipe" .. craft.recipe, "found once open")
  G.search = nil opens("Mining") eq(G.search, nil, "only once: the player may search for something else")
  G.ns.Craft.Find(craft) eq(G.search, "Recipe" .. craft.recipe, "at once when open") closes()
  G.search = nil G.ns.Craft.Find(craft) opens("Tailoring") eq(G.search, nil, "not in another profession") closes()
  G.clock = G.clock + 10 opens("Mining") eq(G.search, nil, "forgotten after ten seconds") closes()
  NextGoldCharDB.read.Tailoring = nil -- unread again, for the checks below
  eq(text(), "Open Tailoring", "before the plan we have") NextGoldCharDB.read.Tailoring = true
  step = C.NextStep() has(step.text, "Craft ") eq(step.about, "Opens Mining", "then the plan") eq(step.spell, "Smelting", "same spell for a craft") NextGoldCharDB.read.Tailoring = nil

  -- No new plan before every profession is read. The old one stays.
  local old = NextGoldCharDB.plan
  G.professions = { "Mining", "Tailoring", "Cooking" } C.MakePlan()
  eq(NextGoldCharDB.plan, old, "no new plan yet")
  step = C.NextStep() eq(step.text, "Open Tailoring", "before the old plan") eq(step.spell, "Tailoring", "one click opens it")
  G.learn("Tailoring") eq(text(), "Open Cooking", "then the next one") C.MakePlan() eq(NextGoldCharDB.plan, old, "still not")
  G.learn("Cooking") eq(C.NextStep().about, "Opens Mining", "all read: on with the old plan") C.MakePlan() eq(NextGoldCharDB.plan ~= old, true, "and a new one can be made")
  C = G.start() G.professions = { "Mining" } G.learn("Smelting") eq(text(), "Make a plan", "a window named after its spell locks nobody out")
end

---------------------------------------------------------------- a payment that fails late
for _, refreshed in ipairs({ true, false }) do
  confirmed() G.clock = G.clock + 10 if refreshed then text() end
  G.fire("COMMODITY_PURCHASE_FAILED") awaited(refreshed and 200 or nil, refreshed and "given up waiting, so it stays awaited" or "still ours, so released")
end
G.fire("AUCTION_HOUSE_CLOSED") NextGoldCharDB.mail[1], G.inbox = 200, {} G.fire("UPDATE_PENDING_MAIL") eq(inboxUpdate(), nil, "an empty mailbox clears it")

purchase() G.inbox = { { kind = "buyer", id = 1, n = 100, other = { 4, 50 } } } -- two different items in one mail
G.fire("MAIL_SHOW") C.Run() G.deliver() awaited(100, "only the goods of the same kind count")

---------------------------------------------------------------- own sales, running auctions and stock elsewhere
do
  local DAY = 24 * 3600
  local function left() C.MakePlan() return line() and line().left end
  local function sales(s) flip() C.SetBudget(1000000) s.at = s.at or G.clock NextGoldDB.sales.PvP.Item5 = s end
  sales({ sold = 80, expired = 0 }) eq(left(), 160, "sold today")
  G.clock = G.clock + 14 * DAY eq(left(), 100, "half after 14 days, so the listings lead") eq(left(), 100, "reading does not fade it again")
  G.clock = G.clock - 7 * DAY eq(left(), 113, "a week fades less")
  sales({ sold = 80, expired = 40 }) left() G.clock = G.clock + 14 * DAY G.fire("MERCHANT_CLOSED")
  G.inbox = { { kind = "seller", id = 5, n = 60 }, { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_SHOW") C.Run() G.deliver()
  eq(NextGoldDB.sales.PvP.Item5.sold, 100, "a new sale adds to the faded number") eq(NextGoldDB.sales.PvP.Item5.expired, 24, "so does an expiry")

  sales({ sold = 80, expired = 0 }) NextGoldCharDB.listed[5] = 60 eq(left(), 100, "running auctions are goods we have")
  NextGoldCharDB.listed[5] = 160 eq(left(), nil, "enough on sale")
  flip() C.SetBudget(10000) eq(left(), 68, "a third of the budget") NextGoldCharDB.listed[5] = 20 eq(left(), 48, "goods on sale use up a part of it")

  for where, spend in pairs({ nowhere = 25000, bank = 5000, mail = 5000 }) do
    C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000)
    if where == "bank" then G.bank[1] = 200 elseif where == "mail" then NextGoldCharDB.mail[1] = 200 end
    C.MakePlan() eq(NextGoldCharDB.plan.spend, spend, "materials: " .. where) eq(line().unitCost, 250, "they still have their value: " .. where)
  end

  C = G.start() G.learn() G.goods = { { id = 1, price = 90, stock = 3 }, { id = 2, price = 50, stock = -1 } } plan() -- a vendor with a few of them
  eq(line().left, 100, "planned at the Auction House") eq(line().inputs[1].source, "ah", "from there") eq(line().inputs[1].unit, 100, "at its price")
  has(text(), "Buy 3 Item1, 270c")
  C = G.start() G.learn() G.goods = { { id = 3, price = 50, stock = 3 }, { id = 2, price = 50, stock = -1 } } plan()
  eq(line().kind, "craft", "making many gains more than reselling three") eq(line().left, 100, "all of them")
end

---------------------------------------------------------------- our running auctions
do
  local function listed(n, what) eq(NextGoldCharDB.listed[5], n, what) end
  local function own(...) G.owned = { ... } G.fire("OWNED_AUCTIONS_UPDATED") G.second() end -- the answer to our request
  local function selling(...) flip() G.fire("AUCTION_HOUSE_SHOW") G.second() own(...) end
  local function posted() bought() arrive(5) end

  selling({ 5, 40 }, { 5, 10 }, { 5, 30, sold = true }) listed(50, "active only, summed") C.MakePlan() eq(line().left, 50, "a new plan leaves them out")
  selling({ 5, 100 }) C.MakePlan() eq(#C.Lines(), 0, "enough on sale")
  selling({ 5, 40 }) G.partial = true own() listed(40, "an incomplete answer keeps the old count") G.partial = false G.second() listed(nil, "read once complete")
  selling({ 5, 40 }) own() listed(nil, "a complete empty list clears the count")

  G.start() G.throttled = true G.fire("AUCTION_HOUSE_SHOW") G.second() eq(G.asked, 0, "throttled")
  G.throttled = false G.second() G.second() eq(G.asked, 1, "asked once")
  G.fire("AUCTION_HOUSE_AUCTION_CREATED", 1) G.second() G.second() eq(G.asked, 2, "again after a post")
  G.start() G.fire("AUCTION_HOUSE_SHOW") G.fire("AUCTION_HOUSE_CLOSED") G.second() eq(G.asked, 0, "not with the Auction House closed")

  posted() C.Run() eq(#G.posted, 1, "posted") listed(100, "counts at once") G.second() own({ 5, 100 }) listed(100, "not twice")
  G.fire("AUCTION_HOUSE_CLOSED") G.login() listed(100, "after a reload")
  posted() G.second() local before = G.asked C.Run() G.second() eq(G.asked, before + 1, "asked after the goods left the bags") own({ 5, 100 }) listed(100, "once")

  selling({ 5, 40 }) G.throttled = true G.fire("AUCTION_HOUSE_AUCTION_CREATED", 1) own({ 5, 40 })
  before = G.asked G.throttled = false G.second() eq(G.asked, before + 1, "an answer does not replace a request that still waits")
  selling({ 5, 40 }) before = G.asked G.fire("AUCTION_CANCELED", 1) G.second() eq(G.asked, before + 1, "asked after a cancelled auction") own() listed(nil, "gone")
end

---------------------------------------------------------------- craft chains
-- Item3 (recipe 77) needs 2 Item1 and 1 Item2. Item1 costs 100, or is made by a miner (recipe 80) from one Item6.
do
  local function world(window, ore)
    C = G.start(window) G.scan["6"] = ore or 90 G.market[6] = { { ore or 90, 5000 } } G.learn() -- at 90 Item1 is worth making, not selling
    NextGoldCharDB.recipes[80] = { key = "r80", kind = "craft", recipe = 80, prof = "Mining", output = 1, yield = 1, inputs = { { 6, 1 } } }
    C_TradeSkillUI.CraftRecipe = function(id, n)
      for _ = 1, n do
        if id == 80 then G.bag[6] = G.bag[6] - 1 G.add(1, 1) else G.bag[1], G.bag[2] = G.bag[1] - 2, G.bag[2] - 1 G.add(3, 1) end
        G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id)
      end
    end
    G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  end
  local function get(key, part) for _, l in ipairs(C.Lines()) do if l.key == key and (l.part or false) == (part or false) then return l end end end
  local function close() G.profession = nil G.fire("TRADE_SKILL_CLOSE") end

  world(false, 150) eq(#C.Lines(), 1, "dearer to make") eq(get("r77").inputs[1].unit, 100, "so it is bought")

  world() local part, goods = get("r80", true), get("r77")
  local n = goods.left
  eq(#C.Lines(), 2, "one part, one product") eq(goods.unitCost, 230, "two at 90 and one at 50") eq(part.left, 2 * n, "just enough") eq(NextGoldCharDB.plan.spend, n * 230, "what it costs")
  eq(#phase("ah"), 1, "one material") eq(phase("ah")[1].id, 6, "the ore: Item1 is made, not bought") eq(#phase("vendor"), 1, "and one") eq(phase("vendor")[1].id, 2, "from the vendor")
  G.add(6, 2 * n) G.add(2, n) eq(C.NextStep().about, "Opens Mining", "the part first") open("Mining") eq(text(), ("Craft %d Item1"):format(2 * n), "all of it")
  C_TradeSkillUI.CraftRecipe(80, 10) text() eq(part.left, 2 * n - 10, "ten made")
  close() C = G.login() part, goods = get("r80", true), get("r77") eq(C.NextStep().about, "Opens Mining", "goes on after a reload")
  open("Mining") eq(text(), ("Craft %d Item1"):format(2 * n - 10), "with the rest") C.Run()
  eq(part.toPost, 0, "a part is never posted") eq(G.bag[1], 2 * n, "all made") text() eq(part.left, 0, "none left to make")
  close() eq(C.NextStep().about, "Opens Leatherworking", "then the product") open("Leatherworking") C.Run() text()
  eq(goods.left, 0, "made") eq(goods.toPost, n, "to be posted") eq(part.left, 0, "used parts are not made again") close() eq(text(), "Go to the Auction House to post", "done")

  world() part = get("r80", true) local runs = part.runs G.add(6, runs) open("Mining") C_TradeSkillUI.CraftRecipe(80, 1)
  eq(part.runs, runs - 1, "one craft less to go") G.add(1, -1) text() eq(part.left, runs - 1, "a part that is gone again is not made twice")

  world() part, goods = get("r80", true), get("r77") G.add(1, 50) text() eq(part.left, 2 * goods.left - 50, "found parts need not be made")
  C.Skip(goods) text() eq(part.left, 0, "nothing needs the part any more") eq(phase("ah") or phase("vendor"), nil, "and nothing is bought for it")
  world() C.Skip(get("r77"), true) C.MakePlan() eq(#C.Lines(), 0, "without the product, no parts either")
  world() G.scan["1"], NextGoldDB.vendor[1] = nil, { price = 50, stock = 0 } C.MakePlan() eq(get("r80", true) ~= nil, true, "made when the vendor is sold out")
  world() NextGoldDB.never.r80 = true C.MakePlan() eq(#C.Lines(), 1, "a recipe never listed makes no parts")
  world() NextGoldCharDB.recipes[81] = { key = "r81", kind = "craft", recipe = 81, prof = "Mining", output = 6, yield = 1, inputs = { { 1, 1 } } }
  G.scan["6"] = nil C.MakePlan() eq(#C.Lines(), 1, "a circle is no source")

  world(false, 20) part, goods = get("r80", true), get("r77") -- cheap ore: Item1 is sold too, made by the same recipe
  local own = get("r80") local want, sell = part.left, own.left
  eq(#C.Lines(), 3, "part, product and goods") G.add(6, want + sell) G.add(2, goods.left) open("Mining")
  for _ = 1, 3 do local s = C.NextStep() if s.run and s.text:find("Item1") then C.Run() end end
  eq(own.toPost, sell, "own goods are posted") eq(own.left, 0, "all of them") eq(G.bag[1], want + sell, "all made") eq(part.left, 0, "parts too")
  open("Leatherworking") C.Run() eq(goods.left, 0, "enough parts") eq(G.bag[1], sell, "goods for sale are not used as materials")
  G.profession = nil G.fire("TRADE_SKILL_CLOSE") G.inbox = { { kind = "expired", id = 1, n = 4 } } G.fire("MAIL_SHOW") C.Run() G.deliver() G.fire("MAIL_CLOSED")
  eq(own.toPost, sell + 4, "returned goods are posted again") eq(part.toPost, 0, "and counted once, not for the part too")

  world(true) NextGoldFrame:Show() -- every row of the real window can be hovered and clicked
  local rows = {} for i, r in ipairs(G.rows) do rows[i] = r end
  for _, r in ipairs(rows) do if r.phase and r.row.sign.atlas:find("list%-plus") then r.row.scripts.OnClick(r.row, "LeftButton") end end
  local hovered = 0
  for _, r in ipairs(G.rows) do r.row.scripts.OnEnter(r.row) if r.id then hovered = hovered + 1 r.row.scripts.OnClick(r.row, "RightButton") end end
  assert(hovered >= 4, "only " .. hovered .. " rows seen")
end

---------------------------------------------------------------- checks before the first purchase
do
  -- 5 crafts of Item3 from 2 Item1 (100c) and 2 Item4 (60c) each. They cost 320c and sell for about 900c.
  local function start()
    C = G.start()
    NextGoldCharDB.plan = { lines = { { key = "c", kind = "craft", output = 3, yield = 1, prof = "X", recipe = 77,
      inputs = { { id = 1, qty = 2, unit = 100, source = "ah" }, { id = 4, qty = 2, unit = 60, source = "ah" } },
      left = 5, runs = 5, toPost = 0, unitCost = 320, price = 900, usual = 1000, profit = 0, spend = 0, share = 0 } } }
    G.market[1], G.market[3], G.market[4] = { { 100, 5000 } }, { { 900, 500 } }, { { 60, 5000 } }
    G.fire("AUCTION_HOUSE_SHOW")
  end
  local function left() return C.Lines()[1].left end
  local function answer(id) has(text(), "Checking Item" .. id) G.results(id) end

  do -- product, then every material, then buy
    start() answer(3) answer(4) answer(1) has(text(), "Buy 10 Item1") eq(left(), 5, "whole plan")
  end
  do -- the product fell in price: nothing is bought
    start() G.market[3] = { { 340, 500 } } answer(3) text() eq(left(), 0, "dropped") eq(logged("changed", "Sells too low"), true, "logged") eq(G.started, 0, "started")
  end
  do -- just enough profit is kept, one copper less is not
    -- 320 * 1.1 / 0.95 = 370.5
    start() G.market[3] = { { 371, 500 } } answer(3) text() eq(left(), 5, "kept")
    start() G.market[3] = { { 370, 500 } } answer(3) text() eq(left(), 0, "dropped")
  end
  do -- the last material is short: shrunk before the first is bought
    start() G.market[4] = { { 60, 4 } } answer(3) answer(4) answer(1)
    has(text(), "Make a new plan") eq(left(), 2, "two crafts") eq(G.started, 0, "nothing bought") eq(G.ns.Sources.live[4].supply, 4, "what a new plan can get")
    local c = phase("changes")[1] eq(c.why, "4 of 10 at 66c or less", "how many of how many, and our limit") eq(logged("changed", c.why), true, "logged")
    local old, make = NextGoldCharDB.plan, C.MakePlan C.MakePlan = function() end C.Run() C.MakePlan = make -- it could not be made
    eq(NextGoldCharDB.plan, old, "kept") has(text(), "Buy 4 Item1")
  end
  do -- the last material is too expensive: nothing is bought
    start() G.market[4] = { { 67, 5000 } } answer(3) answer(4) text() eq(left(), 0, "dropped") eq(G.started, 0, "started")
  end
  do -- no check after the first purchase
    start() answer(3) answer(4) answer(1) C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 1000) C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED")
    G.fire("AUCTION_HOUSE_CLOSED") G.market[3] = { { 1, 500 } } G.fire("AUCTION_HOUSE_SHOW")
    has(text(), "Checking Item4") eq(left(), 5, "kept")
    C = G.login() eq(NextGoldCharDB.plan.bought, true, "after a reload too")
  end
  do -- asking a price is not a purchase: checked again on the next visit
    start() answer(3) answer(4) answer(1) C.Run() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") has(text(), "Checking Item3")
  end
  do -- a product without an answer does not block
    start() text() G.clock = G.clock + 9 has(text(), "Checking Item3") G.clock = G.clock + 1 has(text(), "Checking Item4") eq(left(), 5, "kept") eq(said("could not check"), true, "said")
  end
  -- a new plan is checked
  start() answer(3) answer(4) answer(1) C.MakePlan() eq(NextGoldCharDB.plan.bought, nil, "not started")
  -- One more line in the plan, before the others.
  local function add(line)
    line.kind, line.key, line.prof, line.recipe, line.toPost = "craft", "x", "X", 78, 0
    table.insert(C.Lines(), 1, line)
  end
  local function second(left)
    add({ output = 6, yield = 1, left = left, runs = 5, unitCost = 320, price = 900, usual = 1000, profit = 0, spend = 0, share = 0,
      inputs = { { id = 1, qty = 2, unit = 100, source = "ah" } } })
    G.market[6] = { { 900, 500 } }
  end
  do -- a material we make ourselves is not checked as a product
    start() add({ output = 4, yield = 1, left = 10, runs = 10, part = true, unitCost = 10, profit = 0, spend = 0, share = 0,
      inputs = { { id = 2, qty = 1, unit = 10, source = "vendor" } } })
    answer(3) answer(1) has(text(), "Buy 10 Item1")
  end
  -- a finished product is not checked
  start() second(0) has(text(), "Checking Item3")
  do -- each product gets its own ten seconds
    start() second(5) text() G.clock = G.clock + 6 answer(6) text() G.clock = G.clock + 6
    has(text(), "Checking Item3") eq(said("could not check"), false, "still waiting")
  end
  do -- a craft that makes several counts them all
    start() C.Lines()[1].yield = 5 G.market[3] = { { 100, 1 }, { 900, 10 } } -- one cheap unit against 25 of ours
    answer(3) text() eq(left(), 5, "kept")
  end
  do -- a changed plan is checked from the start
    start() local plan = NextGoldCharDB.plan answer(3) answer(4) answer(1)
    C.MakePlan() NextGoldCharDB.plan = plan has(text(), "Checking Item3")
  end
  -- listings below our cost: no price to match at all
  start() G.market[3] = { { 300, 500 } } answer(3) text() eq(left(), 0, "dropped") eq(G.started, 0, "started")
  -- the material we buy first is short: the plan shrinks before it is bought
  start() G.market[1] = { { 100, 4 } } answer(3) answer(4) answer(1) has(text(), "Make a new plan") eq(left(), 2, "two crafts")
  -- both are short: the second is still checked after the first shrank the plan
  start() G.market[4], G.market[1] = { { 60, 4 } }, { { 100, 2 } } answer(3) answer(4) answer(1) has(text(), "Make a new plan") eq(left(), 1, "one craft") eq(G.started, 0, "nothing bought")
  -- prices for posting are not reused for buying: gear in the bags can have another key than the plain item
  start() G.items[3], G.market[3], C.Lines()[1].toPost = true, { { 900, 500 } }, 1 G.add(3, 1) answer(3) has(text(), "Post 1 Item3")
  G.bound[3] = true local asked = #G.searches has(text(), "Checking Item3") eq(#G.searches, asked + 1, "asked again")
  -- goods to resell are not checked: a vendor sells them, not the Auction House
  start() second(5) C.Lines()[1].kind = "vendor" has(text(), "Checking Item3")
end

---------------------------------------------------------------- what was really paid
do
  local P = G.load({}, function(f) return f:find("^src/Plan/Planner/") end).Planner
  -- Item3 takes 2 Item1 (Auction House, planned at 100) and 1 Item2 (vendor, 50): 250 as planned.
  local function made(price)
    C = G.start() G.learn() G.fire("MERCHANT_SHOW") C.SetBudget(500000) C.MakePlan()
    for _ = 1, 20 do local s = C.NextStep() if not (s.run and s.text:find("Item2")) then break end C.Run() end
    G.fire("MERCHANT_CLOSED") G.market[1] = { { price, 5000 } }
    G.fire("AUCTION_HOUSE_SHOW") lookUp(3) lookUp(1) C.Run() G.fire("COMMODITY_PRICE_UPDATED", price, price * G.quote[2]) C.Run()
    G.inbox[#G.inbox].bid = price * G.quote[2]
    G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("AUCTION_HOUSE_CLOSED")
    G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") C.Run() G.deliver() G.fire("MAIL_CLOSED")
    G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") C.Run() G.profession = nil G.fire("TRADE_SKILL_CLOSE")
    eq(line().toPost, 100, "made at " .. price)
    return line()
  end
  eq(P.Floor(made(100)), 264, "bought as planned: 250 / 0.95") eq(P.Floor(made(110)), 285, "bought at the limit: 270 / 0.95")
  G.scan["1"] = 40 G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan()
  local kept
  for _, l in ipairs(C.Lines()) do if l.output == 3 and l.toPost > 0 then kept = true assert(P.Floor(l) >= 285, "a new, cheaper plan keeps the floor of goods already made") end end
  eq(kept, true, "the goods are still to be posted")
  G.bag, line().toPost = {}, 0 G.fire("BAG_UPDATE_DELAYED") C.MakePlan() eq(next(NextGoldCharDB.paid), nil, "forgotten once we have none")
  made(110).toPost = 0 G.scan["1"], G.bag[3] = 40, 10 C.MakePlan()
  G.bag[1], G.bag[2] = 200, 100 G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") C.Run()
  assert(P.Floor(line()) >= 285, "old and new goods together keep the higher cost")
  flip() G.goods[1].price = 54 C.Run() eq(P.Floor(line()), 57, "goods to resell: 54 / 0.95") eq(NextGoldCharDB.paid[5], 54, "remembered for the next plan")
  -- the price counts from the confirm click, and next to a material we never paid for
  materials() C.Run() G.fire("COMMODITY_PRICE_UPDATED", 110, 22000) C.Run() eq(NextGoldCharDB.paid[1], 110, "known before the mail")
  G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("AUCTION_HOUSE_CLOSED") G.fire("MAIL_SHOW") C.Run() G.deliver() G.fire("MAIL_CLOSED")
  G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") C.Run() eq(P.Floor(line()), 285, "own Item2 still has its planned value")
  C = G.start() G.yield = 2 G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  G.bag[1], G.bag[2] = 200, 100 G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") C.Run() eq(line().unitCost, 125, "two for the price of one craft")
  for _, where in ipairs({ "bank", "mail", "listed" }) do
    C = G.start() NextGoldCharDB.paid[1] = 110
    if where == "bank" then G.bank[1] = 1 else NextGoldCharDB[where][1] = 1 end
    C.MakePlan() eq(NextGoldCharDB.paid[1], 110, "not forgotten: " .. where)
  end
  flip() line().toPost, line().unitCost, NextGoldCharDB.paid = 5, 90, {} C.MakePlan() eq(line().unitCost, 90, "goods from before prices were remembered")
  C = G.start() G.inbox = { { kind = "buyer", id = 1, n = 10, bid = 1100 }, { kind = "buyer", id = 1, n = 10, bid = 900 } }
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") eq(NextGoldCharDB.paid[1], 110, "the highest price counts, not the last")

  for what, t in pairs({ -- the mail of a purchase: bid is for all of them
    ["ten attachments"] = { { kind = "buyer", id = 1, n = 200, stacks = 10, bid = 20000 }, 100 },
    ["partly collected"] = { { kind = "buyer", id = 1, n = 80, stacks = 4, invoice = 200, bid = 20000 }, 100 },
    ["no count on the invoice: never too low"] = { { kind = "buyer", id = 1, n = 80, stacks = 4, nocount = true, bid = 20000 }, 250 },
    ["no price"] = { { kind = "buyer", id = 1, n = 80 } },
    ["a sale is not a purchase"] = { { kind = "seller", id = 1, n = 80, bid = 20000 } },
  }) do C = G.start() G.inbox = { t[1] } G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") eq(NextGoldCharDB.paid[1], t[2], what) end
end

---------------------------------------------------------------- our own sales
do
  -- Item3 costs 200 to make, lists at 1000 today and at 600 on its low days.
  local P = G.load({}, function(f) return f:find("^src/Plan/Planner/") end).Planner
  local function own(sold, expired, unit, now)
    return P.Plan({ { key = "r3", kind = "craft", output = 3, yield = 1, inputs = { { 1, 1 } } } }, { recipes = {}, most = function() return math.huge end, errand = function() end, seconds = function() return 0 end, skip = {},
      sales = function() return sold, expired, unit, unit and sold or 0 end, deposit = function() return 0 end, have = function() return 0 end, free = function() return 0 end, vendor = function() return 200 end,
      price = function(id) if id == 3 then return { now = now or 1000, low = 600, median = 700, days = 9, listed = 5000 } end end }, 1e6).lines[1]
  end
  eq(own(0, 0).price, 600, "no sales: the low days") eq(own(50, 0, 800).price, 800, "proven at 800")
  eq(own(50, 0, 800, 500).price, 500, "never above today's price") eq(own(50, 0, 210), nil, "our real price does not pay")
  local all, some = own(50, 0, 800), own(50, 40, 800)
  assert(some.profit / some.left < all.profit / all.left, "goods that often expire promise less")
  assert(own(0, 0).profit > 0, "no sales yet: nothing held against it")

  C = G.start() G.learn()
  local function sell(n, bid, nocount)
    G.inbox = { { kind = "seller", id = 3, n = n, bid = bid, nocount = nocount, cash = math.floor((bid or 0) * 0.95) } }
    if not bid then G.inbox[1].cash = nil end
    G.fire("MAIL_SHOW") C.Run() G.deliver() G.fire("MAIL_CLOSED")
    return NextGoldDB.sales.PvP.Item3
  end
  local r = sell(20, 20 * 900) eq(r.sold, 20, "sold") eq(r.unit, 900, "price of one, before the cut")
  eq(sell(20, 20 * 700).unit, 800, "the average") eq(sell(10).unit, 800, "a mail without a price changes nothing")
  eq(sell(20, 18000, true).unit, 800, "no count: the total is not the price of one") eq(next(NextGoldCharDB.paid), nil, "a sale is not a purchase")
  local function price() C.MakePlan() return line().price end
  G.scan["3"] = 850 G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) eq(price(), 800, "the plan uses it")
  NextGoldDB.sales.PvP.Item3 = { sold = 40, expired = 2, at = G.clock } eq(price(), 850, "a record from before prices still works")
  NextGoldDB.sales.PvP.Item3 = { sold = 40, expired = 0, at = G.clock } eq(sell(1, 700).sold, 41, "all sales count for demand")
  eq(price(), 850, "one sale with a price is not enough") sell(9, 9 * 700) eq(price(), 700, "ten are")
  NextGoldDB.sales.PvP.Item3 = nil sell(20, 20 * 900) sell(10) eq(sell(10, 10 * 600).unit, 800, "by how many were sold at each price")
  NextGoldDB.sales.PvP.Item3 = { sold = 10, expired = 0, unit = 700, priced = 10, at = G.clock } eq(price(), 700, "ten recent ones")
  G.clock = G.clock + 14 * 24 * 3600 eq(price(), 850, "after two weeks they count for five")

  local function viaPart(expired) -- Item3 from Item1, which we make from Item6 at 200
    local l = P.Plan({ { key = "r3", kind = "craft", output = 3, yield = 1, inputs = { { 1, 1 } } } }, { recipes = { { { key = "r1", kind = "craft", output = 1, yield = 1, inputs = { { 6, 1 } } } } }, most = function() return math.huge end, errand = function() end, seconds = function() return 0 end, skip = {},
      sales = function() return 49, expired, nil, 0 end, deposit = function() return 0 end, have = function() return 0 end, free = function() return 0 end, vendor = function(id) return id == 6 and 200 or nil end,
      price = function(id) if id == 3 then return { now = 600, low = 600, median = 600, days = 9, listed = 5000 } end end }, 1e6).lines
    eq(#l, 2, "a part and a product") return math.floor(l[2].profit / l[2].left + 0.5)
  end
  eq(viaPart(0), 370, "all sold") eq(viaPart(50), 185, "half sold, with a material we make")
end

---------------------------------------------------------------- the region's sale rate, from TradeSkillMaster
do
  local P = G.load({}, function(f) return f:find("^src/Plan/Planner/") end).Planner
  eq(P.Share(0, 0), 1, "no rate: all sell") eq(P.Share(49, 50), 0.5, "until some expire")
  eq(P.Share(0, 0, 0.3), 0.3, "the rate at first") eq(P.Share(10, 0, 0.5), 0.75, "half ours after ten") assert(P.Share(990, 0, 0.1) > 0.99, "then ours alone")

  C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000)
  -- Like the real one: whole numbers, and nothing for zero.
  local rate, asked, daily = nil, nil, 500
  local function api(source, item)
    asked = item
    if source == "DBRegionMarketAvg" then return rate and 900 end
    if source == "DBRegionSoldPerDay * 1000" then return daily > 0 and daily * 1000 or nil end
    eq(source, "DBRegionSaleRate * 1000", "in thousandths")
    return rate and rate > 0 and math.floor(rate * 1000 + 0.5) or nil
  end
  local function planned(r, sales)
    rate, NextGoldCharDB.plan, NextGoldDB.sales.PvP.Item3 = r, nil, sales C.MakePlan()
    local l = line() if l then return l.left, l.profit / l.left end
  end
  local all, each = planned()
  TSM_API = { GetCustomPriceValue = api }
  local n, gain = planned() eq(n, all, "TradeSkillMaster without data changes nothing") eq(gain, each, "nor the gain") has(asked, "i:")
  n, gain = planned(0.5) eq(n, 50, "a tenth of what sells in a day") eq(math.floor(gain * 2 + 0.5), math.floor(each + 0.5), "and half the gain")
  daily = 200 eq(planned(0.5), 20, "fewer when fewer sell, however many are listed") daily = 0 eq(planned(0.5), 1, "one when hardly any sell") daily = 500
  eq(planned(0), nil, "what never sells is not made") assert(planned(0, { sold = 60, expired = 0, at = G.clock }) >= 120, "unless we do sell it")
  NextGoldDB.deposit[3] = 50 local _, less = planned(0.5) eq(math.floor(gain - less + 0.5), 25, "half of the deposits are lost")
  TSM_API = nil
end

---------------------------------------------------------------- deposits lost on goods that expire
do
  -- Item3 costs 200 a craft and sells at 600. made: its material is made from Item6.
  local P = G.load({}, function(f) return f:find("^src/Plan/Planner/") end).Planner
  local function plan(sold, expired, deposit, yield, made)
    return P.Plan({ { key = "r3", kind = "craft", output = 3, yield = yield or 1, inputs = { { 1, 1 } } } }, { most = function() return math.huge end, errand = function() end, seconds = function() return 0 end, skip = {},
      recipes = made and { { { key = "r1", kind = "craft", output = 1, yield = 1, inputs = { { 6, 1 } } } } } or {},
      sales = function() return sold, expired, nil, 0 end, deposit = function() return deposit end, have = function() return 0 end, free = function() return 0 end,
      vendor = function(id) if id == (made and 6 or 1) then return 200 end end,
      price = function(id) if id == 3 then return { now = 600, low = 600, median = 600, days = 9, listed = 5000 } end end }, 1e6).lines
  end
  local function each(...) local l = plan(...) l = l[#l] return l and math.floor(l.profit / l.left + 0.5) end
  eq(each(0, 0, 100), 370, "nothing expired yet: no deposit lost") eq(each(49, 50, 0), 185, "half sells")
  eq(each(49, 50, 100), 135, "half of the deposits are lost") eq(each(49, 50, 100, 2), 370, "a deposit for each of the two goods")
  eq(each(49, 50, 100, 1, true), 135, "same when the material is made") eq(#plan(49, 50, 400), 0, "deposits eat the profit")
  eq(each(74, 25, 90), 255, "a quarter expires, so a quarter of the deposits")

  -- Posts ten Item3. answer: the deposit for all ten, nil when the game gives none.
  local asked
  local function post(single, answer)
    C = G.start() G.learn() asked = nil
    C_AuctionHouse.CalculateCommodityDeposit = function(id, duration, n) asked = ("commodity %d %d %d"):format(id, duration, n) return answer end
    C_AuctionHouse.CalculateItemDeposit = function(l, duration, n) asked = ("item %d %d %d"):format(l.id, duration, n) return answer end
    G.items[3] = single or nil NextGoldDB.sales.PvP.Item3 = { sold = 49, expired = 50, at = G.clock }
    G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
    local before = line().profit / line().left
    G.bag[3], line().left, line().toPost = 10, 0, 10 arrive(3) C.Run()
    local p = G.posted[1] or {}
    return before, table.concat({ #G.posted, tostring(p[1]), tostring(p[2]), tostring(p[3]), tostring(p.how), line().toPost }, " ")
  end
  for how, single in pairs({ commodity = false, item = true }) do
    local before, posted = post(single, 500)
    eq(asked, how .. " 3 2 10", "asked for what we post") eq(NextGoldDB.deposit[3], 50, "for one: " .. how) eq(posted, "1 3 10 1000 " .. how .. " 0", "posted")
    G.fire("PLAYER_LOGIN") eq(NextGoldDB.deposit[3], 50, "kept after logging in again: " .. how)
    G.fire("AUCTION_HOUSE_CLOSED") G.bag[3], NextGoldCharDB.listed[3], NextGoldCharDB.plan = nil, nil, nil C.MakePlan()
    eq(before - line().profit / line().left, 25, "the next plan loses half of the deposits: " .. how)
    local _, same = post(single, nil) eq(NextGoldDB.deposit[3], nil, "no answer, nothing recorded: " .. how) eq(same, posted, "no answer, same post: " .. how)
  end
end

---------------------------------------------------------------- profit really earned
do
  local function earned(copper, what) eq(NextGoldCharDB.earned, copper, what) end
  -- Posts n Item3 that cost this much each. They leave the bags in one or more parts.
  local function post(n, cost, parts)
    if #C.Lines() == 0 then G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() end
    local l = line()
    G.bag[3], l.left, l.toPost, l.unitCost, G.asks = n, 0, n, cost, true
    arrive(3) C.Run()
    l.unitCost = 9999 -- crafting more can change it before the goods leave the bags
    for _ = 1, parts or 1 do G.add(3, -n / (parts or 1)) end
    G.asks = nil G.fire("AUCTION_HOUSE_CLOSED")
  end
  local function posted(n, cost, deposit, parts, window) C = G.start(window) post(n, cost, parts) NextGoldDB.deposit[3] = deposit end
  local function mail(m)
    m.id = 3 G.inbox = { m } G.fire("MAIL_SHOW") C.Run()
    local before = NextGoldCharDB.earned
    G.tick() earned(before, "still in the inbox: not counted")
    G.deliver() eq(#G.inbox, 0, "collected") G.fire("MAIL_CLOSED")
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
  posted(10, 200, 5) expired(4) earned(-20, "a lost deposit before the first sale") sold(6, 3000) earned(1780, "that loss is kept")
  posted(10, 200, 5) sold(4, 2000) expired(6) earned(1170, "a lost deposit after a sale")
  posted(10, 200, 5) expired(25) earned(-50, "only for the units we posted")
  posted(10, 200, nil) expired(10) earned(nil, "unknown deposit: not guessed")
  C = G.start() NextGoldDB.deposit[3] = 5 expired(10) earned(nil, "goods we did not post") sold(5, 5000) earned(nil, "nor when they sell")
  -- A cancelled auction: the goods come back, the deposit does not.
  posted(10, 200, 5) eq(line().toPost, 0, "all posted") mail({ kind = "cancelled", n = 10 })
  eq(line().toPost, 10, "cancelled goods can be posted again") earned(-50, "the deposit is lost") eq(next(NextGoldCharDB.posted), nil, "no longer on sale")
  local sales = NextGoldDB.sales.PvP.Item3 eq(sales and sales.sold or 0, 0, "nothing sold") eq(sales and sales.expired or 0, 0, "a cancel does not count as unsold")
  G.inbox = { { kind = "letter", id = 3, n = 1 } } G.fire("MAIL_SHOW") C.Run() eq(G.looted, nil, "a letter is left alone")
  G.new() AUCTION_REMOVED_MAIL_SUBJECT = nil C = G.login() G.inbox = { { kind = "expired", id = 3, n = 1 } }
  G.fire("MAIL_SHOW") C.Run() G.deliver() eq(NextGoldDB.sales.PvP.Item3.expired, 1, "works without the text for cancelled auctions")

  -- The item name first: a cancelled mail and an expired one are still told apart.
  G.new() AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_REMOVED_MAIL_SUBJECT = "%s: expired", "%s: cancelled" C = G.login()
  mail({ kind = "cancelled", n = 2 }) eq(NextGoldDB.sales.PvP.Item3, nil, "name first: a cancel is not unsold")
  mail({ kind = "expired", n = 3 }) eq(NextGoldDB.sales.PvP.Item3.expired, 3, "name first: expired is")

  -- Sold auctions count at the Auction House, before their mail. That mail does not count them again.
  local function auctions(...) G.owned = {} G.fire("AUCTION_HOUSE_SHOW") G.second() G.owned = { ... } G.fire("OWNED_AUCTIONS_UPDATED") G.second() G.fire("AUCTION_HOUSE_CLOSED") end
  local function sale(n, total, wait, auction) return { 3, n, sold = true, total = total, wait = wait, auction = auction or 7 } end
  local function units() return NextGoldDB.sales.PvP.Item3 and math.floor(NextGoldDB.sales.PvP.Item3.sold + 0.5) or 0 end
  posted(10, 200) auctions(sale(4, 2000, 3000), { 3, 6 }) earned(1100, "2000 minus the cut and the cost") eq(units(), 4, "four sold")
  auctions(sale(4, 2000, 2990)) earned(1100, "seen again") C = G.login() auctions(sale(4, 2000, 2990)) earned(1100, "after a reload too")
  auctions(sale(4, 2000, 2980), sale(4, 2000, 3500)) earned(2200, "another one just like it") eq(units(), 8, "eight sold")
  G.clock = G.clock + 3550 sold(4, 2000) sold(4, 2000) earned(2200, "both mails were counted") eq(units(), 8, "still eight")
  sold(2, 1000) earned(2800, "a sale only the mail told about") eq(units(), 10, "all ten")
  posted(10, 200) auctions(sale(4, 2000, 60)) G.clock = G.clock + 60 sold(10, 5000) earned(1100 + 1800, "one mail for more: only the rest is new") eq(units(), 10, "each once")
  posted(10, 200) auctions(sale(4, 2000, 60)) G.clock = G.clock + 3600 auctions(sale(4, 2000, 3000)) earned(2200, "the first is paid, so this is another")
  posted(10, 200) local bid = sale(4, 2000, 60) bid.bid = 900 auctions(bid, sale(4, 2000, 0)) earned(nil, "a bid, or mailed already: left to the mail")
  posted(10, 200, 0.25, 1, true) NextGoldFrame:Show() expired(1) NextGoldFrame.log.scripts.OnClick() local note for _, r in ipairs(NextGoldLogFrame.list.rows) do if r.phase == "logTotal" then note = r.note end end has(note, "Earned <red>-1c") -- whole copper
end

---------------------------------------------------------------- the real window on the real steps
-- One click opens the profession and starts the whole batch. The spell opens it before PostClick runs.
do
  C = G.start(true) G.learn("Mining") G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  G.bag, G.professions = { [1] = 20, [2] = 10 }, { "Mining" } NextGoldFrame:Show() G.fire("PLAYER_MONEY")
  local cast, asked, craft = NextGoldCastButton, {}, C_TradeSkillUI.CraftRecipe
  C_TradeSkillUI.CraftRecipe = function(_, n) asked[#asked + 1] = n end
  has(cast.text, "Craft 10 ") eq(cast.attributes.spell, "Smelting", "opens it first")
  local goodbyes = 0 C_PlayerInteractionManager = { ClearInteraction = function() goodbyes = goodbyes + 1 end }
  cast.scripts.PreClick(cast, "LeftButton", true) eq(goodbyes, 0, "not on the press") cast.scripts.PreClick(cast, "LeftButton", false) eq(goodbyes, 1, "ends the talk with a vendor first")
  G.ns.at.ah = true cast.scripts.PreClick(cast, "LeftButton", false) eq(goodbyes, 1, "but keeps the Auction House open") G.ns.at.ah = nil
  cast.scripts.PostClick(cast, "LeftButton", false) eq(#asked, 0, "not when the profession did not open")
  G.profession = "Mining"
  cast.scripts.PostClick(cast, "LeftButton", true) eq(#asked, 0, "not on the press")
  cast.scripts.PostClick(cast, "LeftButton", false) eq(#asked, 1, "one craft order") eq(asked[1], 10, "for the whole batch") eq(cast.shown, false, "no spell left to cast")
  C_TradeSkillUI.CraftRecipe, G.profession = craft, nil
end
G.restored = true C = G.start(true) NextGoldFrame:Show() eq(NextGoldFrame.go.text, "Make a plan", "never empty when the game has put it back") G.restored = nil
C = G.start(true) G.professions = { "Mining" } NextGoldFrame:Show() G.fire("PLAYER_MONEY")
eq(NextGoldCastButton.shown, true, "offers the spell") eq(NextGoldCastButton.attributes.spell, "Smelting", "the right one")
eq(#G.rows, 3, "a title, one profession and the scan") eq(G.rows[1].note, "1 of 2", "scanned before") eq(NextGoldFrame.amount.shown, false, "no planning")
G.learn("Mining") eq(NextGoldCastButton.shown, false, "read, so no spell") eq(NextGoldFrame.go.text, "Make a plan", "next")
eq(#G.rows, 1, "unlocked") eq(G.rows[1].text, "Nothing to do yet", "no plan was made") eq(NextGoldFrame.amount.shown, true, "planning")
G.professions = { "Mining", "Tailoring" } G.fire("SKILL_LINES_CHANGED") eq(NextGoldFrame.amount.shown, false, "a new profession locks it again")
-- Setting up: the professions and the first scan in one list, and the key as an extra.
do
  local function fresh(profs) C = G.start(true) G.professions = profs NextGoldDB.scans.PvP = nil NextGoldFrame:Show() G.fire("PLAYER_MONEY") end
  fresh({ "Mining" }) eq(G.rows[1].note, "0 of 2", "both to do") eq(G.rows[3].text, "Scan prices at the Auction House", "the scan is listed")
  G.learn("Mining") eq(G.rows[1].note, "1 of 2", "one done") eq(NextGoldFrame.go.text, "Go to the Auction House to plan", "then the scan")
  local scan = G.scanner(false) G.fire("AUCTION_HOUSE_SHOW") eq(NextGoldFrame.go.text, "Scan prices", "one click there") C.Run() eq(scan.runs, 1, "scans")
  AUCTIONATOR_SAVEDVARS.TimeOfLastBrowseScan = G.clock G.finish() eq(NextGoldFrame.go.text, "Make a plan", "all done") eq(G.rows[1].text, "Nothing to do yet", "the list is gone")
  fresh({}) eq(#G.rows, 2, "no profession: only the scan") eq(NextGoldFrame.amount.shown, false, "no plan without prices")
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() NextGoldDB.scans.PvP = nil
  NextGoldFrame:Show() eq(C.Setup(), nil, "never hides a plan in progress")

  fresh({ "Mining" }) eq(#G.rows, 3, "has a key: no row for it") G.key = nil G.fire("PLAYER_MONEY")
  local function row() return G.rows[4] end
  local function click() row().row.scripts.OnClick(row().row, "LeftButton") end
  eq(row().note, "Click to set", "offered") eq(G.rows[1].note, "0 of 2", "does not count")
  G.combat = true click() eq(G.options, nil, "not in a fight") G.combat = false
  click() eq(G.options[1], 7, "the game's own page") eq(G.options[2], "AddOns", "at our keys")
  G.key = "G" G.fire("UPDATE_BINDINGS") eq(#G.rows, 3, "set: the row is gone") eq(G.keys.G, "NextGoldCastButton", "and it works for the spell already offered")
end

C = G.start(true)
G.goods = { { id = 5, price = 50, stock = -1 } } G.scan = { ["5"] = 1000 } G.market[5] = { { 1000, 50 } }
G.fire("MERCHANT_SHOW") eq(NextGoldFrame:IsShown(), false, "stays closed without a plan")
C.SetBudget(500000) C.MakePlan()
G.fire("MERCHANT_CLOSED") G.fire("MERCHANT_SHOW") eq(NextGoldFrame:IsShown(), true, "opens where there is something to do")
eq(G.bag[5], 100, "and has bought it")
G.fire("MERCHANT_CLOSED") eq(NextGoldFrame.go.enabled, false, "nothing to click on the way")
G.fire("AUCTION_HOUSE_SHOW") G.results(5) eq(NextGoldFrame.go.text, "Post 100 Item5 at 1000c", "ready to post")
NextGoldFrame.go.scripts.OnClick() eq(#G.posted, 1, "posted from the window") eq(NextGoldFrame.go.text, "Make a plan", "done")

for _, event in ipairs({ "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE" }) do -- a late answer frees the button by itself
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() G.bag[2] = 100
  NextGoldFrame:Show() G.fire("AUCTION_HOUSE_SHOW") G.results(3) G.results(1) NextGoldFrame.go.scripts.OnClick()
  G.clock = G.clock + 10 G.second() G.results(1) eq(NextGoldFrame.go.text, "No answer yet. Reopen the Auction House to buy", "a late answer is still possible")
  G.fire(event, 100, 20000) has(NextGoldFrame.go.text, "Buy 200 Item1") eq(G.confirmed, 0, "nothing bought by a late answer")
end

C = G.start(true) G.learn() -- a throttled lookup is tried again by itself
plan() G.fire("MERCHANT_CLOSED") G.gold = 0 G.fire("MERCHANT_SHOW") NextGoldFrame:Show()
G.fire("PLAYER_MONEY") eq(NextGoldFrame.go.enabled, false, "no gold")
G.gold = 1000000 G.fire("PLAYER_MONEY") eq(NextGoldFrame.go.text, "Buy 100 Item2, 5000c", "gold again") G.fire("MERCHANT_CLOSED") G.bag[2] = 100
G.throttled = true G.fire("AUCTION_HOUSE_SHOW") eq(#G.searches, 0, "throttled") G.throttled = false G.second() eq(#G.searches, 1, "tried again")
G.results(3) G.results(1) NextGoldFrame.go.scripts.OnClick() eq(NextGoldFrame.go.text, "Getting final price for 200 Item1...", "shows the next step at once")
-- Item names the game has not loaded yet.
do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  local missing, requests, name = { [1] = true, [2] = true }, {}, C_Item.GetItemNameByID
  C_Item.GetItemNameByID = function(id) return not missing[id] and name(id) or nil end
  C_Item.RequestLoadItemDataByID = function(id) requests[id] = (requests[id] or 0) + 1 end
  NextGoldFrame:Show() G.fire("PLAYER_MONEY") has(NextGoldFrame.go.text, "Loading...") eq(requests[2], 1, "asked for once")
  missing[2] = nil G.fire("ITEM_DATA_LOAD_RESULT", 999, true) G.frameEnds() has(NextGoldFrame.go.text, "Loading...") -- not ours
  G.fire("ITEM_DATA_LOAD_RESULT", 2, true) G.frameEnds() has(NextGoldFrame.go.text, "Item2")
  G.bag[2] = 100 G.fire("AUCTION_HOUSE_SHOW") G.shopped = nil G.ns.Auction.Shop() eq(G.shopped, nil, "no search for a placeholder") eq(said("still loading"), true, "says why")
  G.ns.Name(1) G.fire("ITEM_DATA_LOAD_RESULT", 1, false) G.frameEnds() eq(G.ns.Name(1), "item 1", "the game does not know it") eq(requests[1], 1, "not asked for ever")
  missing[1] = nil G.ns.Auction.Shop() eq(G.shopped[1].searchString, "Item1", "searched by its real name")
  G.fire("AUCTION_HOUSE_CLOSED") missing[5] = true G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_SHOW")
  eq(text() ~= "Collect 1 auction mail", true, "returned goods without a name wait")
  missing[5] = nil G.fire("ITEM_DATA_LOAD_RESULT", 5, true) G.frameEnds() eq(NextGoldFrame.go.text, "Collect 1 auction mail", "until it is known")
  C.Run() G.deliver() eq(NextGoldDB.sales.PvP.Item5.expired, 4, "recorded by its real name") eq(NextGoldDB.sales.PvP["Loading..."], nil, "never by the placeholder")
end
-- A batch of crafts: which one is being made, and a list that does not flicker between the events of one craft.
for _, first in ipairs({ "cast", "bags" }) do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  G.bag[1], G.bag[2] = 100, 50 G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") NextGoldFrame:Show()
  for _, r in ipairs(G.rows) do if r.phase == "ah" then r.row.scripts.OnClick(r.row, "LeftButton") end end
  local function buy() for _, r in ipairs(G.rows) do if r.id == 1 then return r.note end end end
  local function settled() for _, t in ipairs(G.tickers) do if not t.dead and t.every == 0.5 then t.f(t) end end end
  settled() eq(buy(), "100 of 200", "half of it")
  C_TradeSkillUI.CraftRecipe = function() end
  has(text(), "Craft 50 Item3") C.Run() G.casting, G.spell = "Recipe77", 77 G.fire("UNIT_SPELLCAST_START", "player")
  eq(NextGoldFrame.go.text, "Crafting 1 of 50 Item3...", "the first")
  local function cast() G.casting, G.spell = nil, nil G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77) end
  local function bags() G.bag[1], G.bag[2] = 98, 49 G.add(3, 1) end
  local one, two = cast, bags if first == "bags" then one, two = bags, cast end
  one() G.fire("UNIT_SPELLCAST_STOP", "player") G.fire("PLAYER_MONEY") eq(buy(), "100 of 200", "steady, first: " .. first)
  two() eq(buy(), "100 of 200", "still steady, first: " .. first)
  settled() eq(buy(), "98 of 198", "then right") eq(NextGoldFrame.go.text, "Crafting 2 of 50 Item3...", "the second")
  local row for _, p in ipairs(C.Phases()) do if p.key == "craft" then row = p.items[1] end end
  eq(row.done, 1, "one made") eq(row.qty, 99, "the rest")
  G.fire("UNIT_SPELLCAST_INTERRUPTED", "player") has(text(), "Craft 49 Item3") -- stopped: offered again
  C.Run() has(text(), "Crafting 1 of 49") G.clock = G.clock + 4 has(text(), "Crafting 1 of 49", "the server may be slow")
  G.casting, G.spell = "Recipe77", 77 G.clock = G.clock + 60 has(text(), "Crafting 1 of 49", "however long a craft takes") G.casting, G.spell = nil, nil has(text(), "Crafting 1 of 49", "between two crafts")
  G.clock = G.clock + 5 has(text(), "Craft 49 Item3", "the game dropped it without a word: offered again") C.Run() has(text(), "Crafting 1 of 49", "and asked again")
  for _, event in ipairs({ "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET" }) do
    G.fire(event, "player", "g", 8690) has(text(), "Crafting 1 of 49") G.fire(event, "player", "g", 77) has(text(), "Craft 49 Item3") C.Run() -- refused
  end
  G.fire("UI_ERROR_MESSAGE", 1, "Requires Anvil") has(text(), "Craft 49 Item3")
  C.Run() G.casting, G.spell = "Hearthstone", 8690 eq(text(), "Casting Hearthstone...", "not a craft") G.casting, G.spell = nil, nil
end
-- Scanning with Auctionator's own scan.
do
  C = G.start(true)
  C.Scan() local scan = G.scanner()
  C.Scan() eq(scan.runs, 0, "not away from the Auction House") NextGoldFrame:Show() G.fire("AUCTION_HOUSE_SHOW")
  C.Scan() C.Scan() eq(scan.runs, 1, "once")
  local plan = NextGoldCharDB.plan G.finish()
  eq(NextGoldCharDB.plan, plan, "nothing planned before") C.MakePlan() plan = NextGoldCharDB.plan G.scanned() eq(NextGoldCharDB.plan, plan, "the same prices")
  NextGoldDB.scans.PvP = G.clock + 5 G.clock = G.clock + 10 G.scanned() eq(NextGoldCharDB.plan ~= plan, true, "newer prices: a new plan by itself")
end
-- A long plan is made over many frames: the game goes on, and nothing changes until it is done.
do
  local function slow() flip() G.learn() G.lag = 6 return NextGoldCharDB.plan end
  local function finish() local n = 0 while C.Planning() do n = n + 1 assert(n < 5000, "never ends") G.frameEnds() end return n end
  local old = slow() C.MakePlan() eq(NextGoldCharDB.plan, old, "not in the frame of the click") eq(text(), "Making your plan...", "says so") eq(C.NextStep().run, nil, "waits")
  eq(finish() > 1, true, "over many frames") eq(NextGoldCharDB.plan ~= old, true, "then the plan") eq(#C.Lines(), 1, "the same as at once")
  slow() C.MakePlan() G.frameEnds() C.Reset() for _ = 1, 500 do G.frameEnds() end eq(#C.Lines(), 0, "a reset stops it") eq(C.Planning(), false, "for good")
  slow() C.MakePlan() G.frameEnds() C.MakePlan() finish() local plan = NextGoldCharDB.plan for _ = 1, 500 do G.frameEnds() end eq(NextGoldCharDB.plan, plan, "asked twice: only the last one counts") G.lag = 0
end
-- Between the click and the plan, the window says what it waits for.
do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") NextGoldFrame:Show() G.bind = nil
  C.MakePlan() eq(G.rows[1].text, "Loading your items...", "no empty window") eq(NextGoldFrame.go.text, "Making your plan...", "the button too") eq(NextGoldFrame.go.enabled, false, "waits")
  G.bind = 0 G.retry() eq(#C.Lines() > 0, true, "planned") eq(G.rows[1].text ~= "Loading your items...", true, "then the plan")
end
-- The red circle drops the plan, but never goods that are paid for.
do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() NextGoldFrame:Show()
  eq(NextGoldFrame.reset.shown, true, "with a plan") NextGoldFrame.reset.scripts.OnClick() eq(#C.Lines(), 0, "dropped") eq(NextGoldFrame.reset.shown, false, "nothing to drop") eq(text(), "Make a plan", "ready for another")
  NextGoldDB.scans.PvP = G.clock + 5 G.clock = G.clock + 10 G.scanned() eq(#C.Lines(), 0, "stays dropped with newer prices")
  C.MakePlan() local l = C.Lines()[1] l.toPost = 2 C.Reset() eq(#C.Lines(), 1, "goods to post stay") eq(C.Lines()[1].left, 0, "nothing more to make") eq(C.Lines()[1].unitCost, l.unitCost, "with their cost")
  -- Paid materials are of no use without their plan, so then a click asks first.
  C.MakePlan() NextGoldCharDB.plan.bought = true local click, plan = NextGoldFrame.reset.scripts.OnClick, NextGoldCharDB.plan
  click() eq(NextGoldCharDB.plan, plan, "asks first") eq(G.confirm ~= nil, true, "in the game's own popup")
  G.confirm() eq(NextGoldCharDB.plan ~= plan, true, "dropped once confirmed")
  G.confirm = nil C.MakePlan() NextGoldCharDB.plan.bought = true for _, x in ipairs(C.Lines()) do x.left = 0 end click() eq(G.confirm, nil, "all made: nothing to ask")
end
-- Every price check says what it is for and what it found.
do
  C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() G.fire("AUCTION_HOUSE_SHOW")
  eq(C.NextStep().about, "Does it still sell for enough?", "the product") G.results(3) eq(C.NextStep().about, "Are enough on sale at a good price?", "the material")
  G.throttled = true C.MakePlan() text() local asked = #G.searches G.throttled = false G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") G.ns.Core.NextStep() eq(#G.searches, asked + 1, "asks when the game is ready")
  G.empty = true G.results(3) text() eq(#G.searches, asked + 2, "an empty answer is asked again") G.results(3) G.empty = nil eq(text():find("Item3"), nil, "once")
  C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() G.bag[3], C.Lines()[1].toPost = 2, 2 G.items[3] = true
  G.fire("AUCTION_HOUSE_SHOW") eq(C.NextStep().about, "Looking up what others ask for it now", "before posting, gear too") G.results(3) has(C.NextStep().about, "Cheapest now: ")
  local l = C.Lines()[1] local each = G.ns.Planner.Net(1000) - l.unitCost has(text(), "Post 2 Item3 at 1000c")
  has(C.NextStep().about, ("Estimated profit: %s (%s each)"):format(G.ns.Signed(2 * each, G.ns.Rounded), G.ns.Signed(each, G.ns.Rounded)))
end
-- A scan loads thousands of items: only the button follows it, the list is not drawn again each time.
do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() NextGoldFrame:Show() G.scanner()
  G.throttled = true G.fire("AUCTION_HOUSE_SHOW") has(NextGoldFrame.go.text, "Checking") G.progress(0.1) G.second() local drawn = G.rows
  for i = 11, 90 do G.progress(i / 100) G.fire("ITEM_KEY_ITEM_INFO_RECEIVED", i) G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") end G.second()
  eq(G.rows, drawn, "drawn once") eq(NextGoldFrame.go.text, "Reading prices for your next plan (90%)...", "the button follows")
  G.throttled = false G.finish() eq(G.rows ~= drawn, true, "drawn again when done") has(NextGoldFrame.go.text, "Checking")
end
-- Bag space: what does not fit waits, and one slot stays empty for crafting.
do
  C = G.start() local R = G.ns.Room
  G.stack, G.slots = 20, 3 eq(R(1), 40, "two slots, one stays empty") eq(R(1, true), 60, "for a craft all three") G.bag[1] = 25 eq(R(1), 55, "and a started stack") G.slots = 0 eq(R(1), 15, "only that") G.bag[1] = 40 eq(R(1), 0, "full") G.family[1] = 32 eq(R(1), 700, "herb bags take herbs") G.family[1] = 8 eq(R(1), 0, "and nothing else")
  C_Item.GetItemMaxStackSizeByID = function() end eq(R(1), math.huge, "not loaded: no false alarm")
  C = G.start() G.goods = { { id = 5, price = 50, stock = -1 } } G.scan = { ["5"] = 1000 } G.market[5] = { { 1000, 50 } } plan() G.stack, G.slots = 20, 3
  local step = C.NextStep() has(step.text, "Buy 40 Item5") eq(step.about, "Your bags have room for 40 of 100", "says why") C.Run() G.slots = 1 eq(text(), "Go to the Auction House to post", "the vendor cannot help now")
end
do
  C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() G.stack, G.slots = 20, 1
  local l = C.Lines()[1] NextGoldCharDB.mail[1] = 200
  G.bag[2] = 100 eq(text(), "Free 10 bag slots", "nothing else to do") eq(C.NextStep().about, "No room for 200 Item1", "says for what") eq(C.NextStep().run, nil, "nothing to click")
  l.toPost, G.bag[3] = 5, 5 has(text(), "Auction House to post") G.slots = 11 has(text(), "Collect your purchases")
  -- What the player bought for himself is no part of the plan.
  local function collects() for _, p in ipairs(C.Phases()) do if p.key == "collect" then return p.items[1].id .. "x" .. p.items[1].qty .. "/" .. #p.items end end end
  NextGoldCharDB.mail[1], NextGoldCharDB.mail[4] = 250, 7 eq(collects(), "1x200/1", "only what the plan needs")
  NextGoldCharDB.mail[1], G.bag[1] = nil, 200 eq(collects(), nil, "not in the list") has(text(), "Craft ", "no trip for it") NextGoldCharDB.mail[4], G.bag[1] = nil, 0
  NextGoldCharDB.mail[1], l.toPost, G.bag[3], G.bag[1], G.slots = nil, 0, 0, 200, 0 eq(text(), "Free 1 bag slot", "no place for the craft") G.slots = 1 has(text(), "Craft ")
end
do
  C = G.start() G.stack, G.slots = 20, 2 G.inbox = { { kind = "expired", id = 5, n = 4 }, { kind = "expired", id = 6, n = 60 } } G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.deliver()
  eq(G.bag[5], 4, "takes what fits") eq(#G.inbox, 1, "leaves what does not") eq(text(), "Free 2 bag slots", "and says so")
  G.fire("MAIL_CLOSED") G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() G.bag[2], NextGoldCharDB.mail[1] = 100, 200
  eq(text(), "Free 2 bag slots", "not back to the mailbox before there is room") G.slots = 4 has(text(), "Collect your purchases") G.fire("MAIL_SHOW") has(text(), "Collect 1 auction mail")
end
-- Looting order: money, started stacks, the best craft's materials in balance, goods to sell.
do
  C = G.start() G.stack, G.slots = 20, 6 G.bag[7] = 5
  local function craft(out, a, b) return { key = "r" .. out, kind = "craft", output = out, yield = 1, recipe = out, prof = "X", left = 40, runs = 40, toPost = 0, unitCost = 1, profit = 1, spend = 1, share = 1, inputs = { { id = a, qty = 1, unit = 1, source = "ah" }, { id = b, qty = 1, unit = 1, source = "ah" } } } end
  NextGoldCharDB.plan = { lines = { craft(3, 1, 2), craft(8, 4, 6) }, spend = 1, profit = 1, at = 0 }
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
-- Recipes worth learning. The game lists recipe 90, which makes Item8 from one Item2. QuestieDB knows that Item50 teaches it.
do
  local items, side
  local function advise(change)
    C = G.start() G.scan["8"] = 1000 G.professions = { "Tailoring" } G.requires = "Requires Tailoring (300)"
    items, side = { [50] = { "Pattern: Robe", 9 } }, "H"
    for i = 100, 400 do items[i] = { "Thing " .. i, 0 } end
    local ids = { 50 } for i = 100, 400 do ids[#ids + 1] = i end
    local name, schematic = C_Spell.GetSpellName, C_TradeSkillUI.GetRecipeSchematic
    C_Spell.GetSpellName = function(id) return id == 90 and "Robe" or name(id) end
    C_TradeSkillUI.GetRecipeSchematic = function(id, ...)
      return id == 90 and { outputItemID = 8, quantityMin = 1, reagentSlotSchematics = { { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 2 } } } } } or schematic(id, ...)
    end
    GetLibQuestieDB = function() return { Support = { Get = function() return { private = { areaIdToUiMapIdOverride = "return {}", areaIdToUiMapId = "return { [10] = 11 }" } } end },
      Item = { GetAllIds = function() return ids end, GetRaw = function(id, key) return items[id][key == "name" and 1 or 2] end, vendors = function(id) return id == 50 and { 1 } or nil end },
      Npc = { name = function() return "Ann" end, friendlyToFaction = function() return side end, spawns = function() return { [10] = { { 30, 40 } } } end } } end
    G.list = { 77, 90 }
    if change then change() end
    G.learn("Tailoring") plan() for _ = 1, 3 do G.frameEnds() end C.MakePlan() for _ = 1, 3 do G.frameEnds() end
    local learn = phase("learn") or phase("level")
    return learn and learn[1].learn
  end
  local l = advise() eq(l.from, "vendor", "sold by a vendor") eq(l.cost, 100, "four times what vendors pay") eq(l.about, true, "an estimate")
  eq(l.gain > l.cost, true, "repays its cost") eq(l.skill, nil, "we have the skill") eq(phase("learn")[1].id, 50, "shows the recipe item") eq(C.Lines()[1].output ~= 8, true, "not planned before it is learned")
  C.PinLesson(l) eq(G.pin.x, 0.3, "marks the vendor")
  items[50][1] = "Changed" G.learn("Tailoring") C.MakePlan() G.frameEnds() eq(#phase("learn"), 1, "searched once, also when the profession is opened again")
  G.learned[90] = true eq(phase("learn"), nil, "gone once learned") G.learn("Tailoring") eq(NextGoldCharDB.lessons[90], nil, "forgotten") eq(NextGoldCharDB.recipes[90].output, 8, "and known")
  l = advise(function() NextGoldDB.vendor[50] = { price = 70 } end) eq(l.cost, 70, "the price we saw") eq(l.about, false, "is exact")
  local function soldOut() NextGoldDB.vendor[50] = { price = 70, stock = 0 } end eq(advise(soldOut), nil, "not when the vendor sold out")
  l = advise(function() soldOut() G.scan["50"] = 300 end) eq(l.from, "ah", "then from the Auction House")
  l = advise(function() side = "A" G.scan["50"] = 300 end) eq(l.from, "ah", "the other side's vendor: Auction House") eq(l.cost, 300, "its price there")
  eq(advise(function() side = "A" end), nil, "not for sale")
  eq(advise(function() side = "A" G.scan["50"] = 1e8 end), nil, "does not repay its cost")
  l = advise(function() G.requires = "Requires Tailoring (301)" end) eq(l.skill, 301, "worth more skill") eq(l.prof, "Tailoring", "of this profession") eq(phase("learn"), nil, "not to learn yet")
  eq(advise(function() G.requires = "Requires Cooking (1)" end), nil, "not our profession")
  eq(advise(function() items[50][2] = 0 end), nil, "not a recipe item")
  eq(advise(function() NextGoldDB.never.r90 = true end), nil, "never suggest")
  eq(advise(function() C_TooltipInfo.GetItemByID = function() end end), nil, "still loading") eq(G.ns.Sources.loading, true, "asked again")
  eq(advise(function() items[200] = nil end), nil, "QuestieDB has changed") eq(#C.Lines() > 0, true, "the plan still works")
  eq(advise(function() GetLibQuestieDB = nil end), nil, "not installed") eq(#C.Lines() > 0, true, "nor needed")
end
-- What a material may cost at most, newer prices than the plan, and products never suggested.
do
  materials() G.bag[1] = 0 eq(phase("ah")[1].limit, 110, "the same limit as in Auctionator")
  flip() eq(NextGoldCharDB.plan.why, nil, "nothing to explain") eq(C.Stale(), false, "planned after the scan")
  NextGoldDB.scans.PvP = G.clock + 5 G.clock = G.clock + 10 eq(C.Stale(), true, "scanned after the plan") C.MakePlan() eq(C.Stale(), false, "planned again")
  C.Skip(line(), true) eq(planned(), 0, "never") local p = C.Phases() eq(p[#p].key, "never", "listed") eq(p[#p].items[1].id, 5, "the product")
  C.Never(p[#p].items[1].never) eq(phase("never"), nil, "allowed again") eq(planned(), 1, "and planned")
  C = G.start() G.learn() C.Never("r77", true) p = C.Phases() eq(p[#p].items[1].id, 3, "a recipe shows what it makes") C.Never("r12345", true) p = C.Phases() eq(#p[#p].items, 1, "not one of another character")
end
-- The end of a batch can be heard, the end of a single craft cannot.
do
  bench() open("Leatherworking") text() C.Run() eq(G.sounds, 1, "once for the batch") eq(G.flashes, 1, "and the icon")
  bench() G.bag[1], G.bag[2] = 2, 1 open("Leatherworking") has(text(), "Craft 1 ") C.Run() eq(G.sounds, 0, "not for one craft")
end
-- One click at a vendor buys every stack, and stops as soon as something no longer fits.
do
  flip() G.slow = true C.Run() G.goods[1].price = 56 G.add(5, 20) eq(G.gold, 999000, "dearer: no second stack") eq(C.NextStep().run, nil, "not offered")
  flip() G.slow = true C.Run() G.fire("MERCHANT_CLOSED") G.add(5, 20) eq(G.gold, 999000, "gone: no second stack")
  flip() G.slow = true C.Run() C.MakePlan() G.add(5, 20) eq(G.gold, 999000, "another plan needs another click") has(text(), "Buy 80 Item5")
end
-- The mailbox empties itself once per visit.
do
  C = G.start() G.inbox = { { kind = "expired", id = 5, n = 4 }, { kind = "letter", id = 6, n = 1 } } G.fire("MAIL_SHOW") eq(G.looted, nil, "not before the mail is there")
  G.fire("MAIL_INBOX_UPDATE") eq(G.looted, 1, "by itself") G.deliver() eq(G.bag[5], 4, "collected") eq(#G.inbox, 1, "the letter stays")
  G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_INBOX_UPDATE") eq(G.looted, nil, "once") has(text(), "Collect 1 auction mail")
end
-- Opening the Auction House scans old prices, plans and opens the window. Work in progress is left alone.
do
  local scan
  local function ready(old)
    C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000)
    scan = G.scanner(old)
  end
  local function newer() AUCTIONATOR_SAVEDVARS.TimeOfLastBrowseScan = G.clock + 5 NextGoldDB.scans.PvP = G.clock + 5 G.clock = G.clock + 10 end
  local function leave() G.fire("AUCTION_HOUSE_CLOSED") end
  ready(true) G.fire("AUCTION_HOUSE_SHOW") eq(NextGoldFrame:IsShown(), false, "never used: stays closed") G.second() eq(scan.runs, 1, "scans by itself")
  G.second() eq(scan.runs, 1, "once") NextGoldFrame:Show() eq(NextGoldFrame.go.text, "Reading prices for your next plan (10%)...", "says so") eq(NextGoldFrame.go.enabled, false, "waits")
  newer() G.finish() eq(#C.Lines(), 0, "no plan without an amount") eq(NextGoldFrame.go.text, "Make a plan", "offers one") scan.IsAutoscanReady = function() return false end
  NextGoldFrame.go.scripts.OnClick() eq(G.popup.MoneyInputFrame.copper, 500000, "asks") G.invest(0) eq(G.popup ~= nil, true, "nothing is no amount") G.invest(300000, true) eq(G.popup, nil, "Enter closes it") eq(C.Budget(), 300000, "the amount") eq(#C.Lines(), 1, "planned")
  local made = NextGoldCharDB.plan newer() G.scanned() eq(NextGoldCharDB.plan ~= made, true, "newer prices: planned again") eq(G.popup, nil, "with the same amount, without asking") eq(C.Budget(), 300000, "the same")
  leave() scan.IsAutoscanReady = function() return false end made = NextGoldCharDB.plan G.fire("AUCTION_HOUSE_SHOW") G.second() eq(NextGoldCharDB.plan, made, "the same prices, the same plan")
  scan.IsAutoscanReady = function() return true end made.bought = true leave() G.fire("AUCTION_HOUSE_SHOW") G.second() eq(scan.runs, 1, "no scan after paying for materials")
  made.bought = nil C.Lines()[1].toPost = 1 G.second() eq(scan.runs, 1, "not before posting") C.Lines()[1].toPost = 0 NextGoldFrame:Hide() G.second() eq(scan.runs, 2, "but after it")
  newer() G.finish() eq(NextGoldFrame:IsShown(), true, "opens with the new plan")
  leave() C.Lines()[1].left = 0 NextGoldFrame:Hide() made = NextGoldCharDB.plan G.fire("AUCTION_HOUSE_SHOW") eq(NextGoldFrame:IsShown(), true, "all done: offers the next round")
  G.second() newer() G.finish() eq(NextGoldCharDB.plan, made, "which waits for an amount") eq(NextGoldFrame.go.text, "Make a plan", "asks") NextGoldFrame.go.scripts.OnClick() eq(G.popup.MoneyInputFrame.copper, 300000, "proposes the last one")
  G.popup:Hide() eq(NextGoldCharDB.plan, made, "cancel changes nothing")
  G.progress(0.7) has(text(), "Reading prices for your next plan (70%)") leave() eq(NextGoldFrame.go.text, "Make a plan", "leaving stops the wait")
end
-- Asking for a plan reads old prices first. One click, then the plan follows.
do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") NextGoldFrame:Show() local scan = G.scanner(false)
  local function ask() NextGoldFrame.go.scripts.OnClick() G.invest(300000) end
  G.fire("AUCTION_HOUSE_SHOW") G.second() eq(scan.runs, 0, "new prices: no scan") scan.IsAutoscanReady = function() return true end
  eq(text(), "Make a plan", "one button") ask() eq(scan.runs, 1, "old prices: scans first") eq(#C.Lines(), 0, "no plan on old prices")
  eq(text(), "Reading prices for your next plan (10%)...", "says what for") eq(C.NextStep().about, "Your plan follows by itself", "and what comes")
  scan.IsAutoscanReady = function() return false end G.finish() eq(#C.Lines(), 1, "planned") eq(scan.runs, 1, "one scan")
  G.progress(0.5) eq(C.NextStep().about, "Auctionator is reading all prices", "work left: no word about leaving")
  C.Lines()[1].left = 0 has(C.NextStep().about, "You can leave") C.Lines()[1].toPost = 1 eq(C.NextStep().about:find("leave"), nil, "not with goods to post")
  C.Lines()[1].toPost = 0 G.finish() ask() eq(scan.runs, 1, "new prices: plans at once") eq(#C.Lines(), 1, "planned again")
  C.Lines()[1].left, NextGoldDB.scans.PvP = 0, G.clock - 90000 ask() eq(scan.runs, 2, "over a day old: scans, whatever Auctionator's interval")
  G.finish() C.NewPlan() eq(scan.runs, 2, "a new plan after a failed check: prices are new") scan.IsAutoscanReady = function() return true end
  C.NewPlan() eq(scan.runs, 3, "and scans when they are old")
end
-- A scan stops our own searches, which would spoil it, but not a purchase that waits for the player.
do
  C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() G.scanner()
  G.fire("AUCTION_HOUSE_SHOW") has(text(), "Checking") G.progress(0.3) eq(text(), "Reading prices for your next plan (30%)...", "not checking") eq(C.NextStep().run, nil, "waits")
  local said, log = #G.said, #NextGoldCharDB.log G.clock = G.clock + 60 has(text(), "Reading prices") G.finish() has(text(), "Checking") eq(#G.said + #NextGoldCharDB.log, said + log, "a long scan skips no check")
end
-- The arrow on the map follows the steps by itself, and never replaces a mark of the player.
do
  local function questie()
    local spots = { [1] = { 30, 40 }, [2] = { 50, 50 }, [3] = { 60, 60 }, [4] = { 70, 70 } }
    local from = { name = function(id) return "Place " .. id end, friendlyToFaction = function() return "H" end, spawns = function(id) return { [10] = { { 95, 95 }, spots[id] } } end }
    GetLibQuestieDB = function() return { Item = { vendors = function(id) return id == 2 and { 1 } or nil end }, Npc = from, Object = from,
      Support = { Get = function() return { private = { areaIdToUiMapIdOverride = "return {}", areaIdToUiMapId = "return { [10] = 11 }" } } end } } end
    local folk = {} QuestieLoader = { ImportModule = function(_, name) eq(name, "Townsfolk", "Questie's list") return folk end }
    return function() folk.townsfolk, folk.factionSpecificTownsfolk = { Auctioneer = { 3 }, Banker = { 4 } }, { Horde = { Mailbox = { 2 } }, Alliance = {} } end
  end
  local function at() G.fire("PLAYER_MONEY") return G.pin and G.pin.x end
  C = G.start(true) local started = questie() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  eq(at(), nil, "not before the window is open") NextGoldFrame:Show() eq(at(), 0.3, "the vendor, at the nearest of his spots") eq(G.tracked, true, "with an arrow") eq(said("is marked"), false, "without a word")
  G.pin = nil eq(at(), nil, "removed by the player: stays away") C.Run() eq(at(), 0.3, "a click brings it back")
  G.bag[2] = 100 eq(at(), nil, "done there, and Questie is still starting") started() eq(at(), 0.6, "the auctioneer")
  G.bag[1], G.bank[1] = 0, 200 eq(at(), 0.7, "the bank") G.bank[1], NextGoldCharDB.mail[1] = 0, 200 eq(at(), 0.5, "the mailbox")
  NextGoldFrame:Hide() NextGoldCharDB.mail[1] = nil eq(at(), 0.6, "goes on with the window closed")
  G.pin = { map = 11, x = 0.1, y = 0.1 } NextGoldCharDB.mail[1] = 200 eq(at(), 0.1, "a mark of the player stays") C.Run() eq(at(), 0.5, "until a click")
  C = G.login(true) eq(at(), 0.5, "a reload knows its own mark") NextGoldCharDB.mail[1], G.bag[1] = nil, 200 eq(at(), nil, "and removes it")

  -- In reach of the stop, the next step key is the game's interact key.
  local function reach(guid, event) G.reach = guid G.fire(event or "PLAYER_SOFT_INTERACT_CHANGED") return G.keys.F end
  local function creature(id) return "Creature-0-1-1-1-" .. id .. "-00AB" end
  NextGoldFrame:Show() NextGoldCharDB.mail[1], G.bag[1], G.bank[1], G.bag[2] = 200, 0, 0, 100
  eq(reach("GameObject-0-1-1-1-2-00AB"), "INTERACTTARGET", "the mailbox") eq(NextGoldFrame.go.text, "Press <F> to interact with Place 2", "the button says so")
  eq(reach(creature(2)), nil, "not a creature with the same number") eq(reach("secret"), nil, "nor someone the game hides") eq(reach(nil), nil, "given back when walking away")
  NextGoldCharDB.mail[1], G.bag[1] = nil, 200 G.fire("PLAYER_MONEY") eq(reach(creature(3)), "NextGoldCastButton", "not when the step is a craft")
  G.bag[1] = 0 eq(reach(creature(3)), "INTERACTTARGET", "the auctioneer") eq(reach(creature(4)), nil, "not the banker beside him")
  reach(creature(3)) G.fire("PLAYER_REGEN_DISABLED") eq(G.keys.F, nil, "given back before a fight") G.combat = true reach(creature(3)) G.combat = false eq(reach(creature(3), "PLAYER_REGEN_ENABLED"), "INTERACTTARGET", "back after it")
  NextGoldFrame:Hide() eq(G.keys.F, nil, "given back with the window closed") NextGoldFrame:Show()
  G.bank[1] = 200 eq(reach(creature(4)), "INTERACTTARGET", "the banker") G.fire("BANKFRAME_OPENED") eq(G.keys.F, nil, "not once the bank is open") G.fire("BANKFRAME_CLOSED") eq(G.keys.F, "INTERACTTARGET", "again after it")
  G.bank[1], G.bag[2] = 0, 0 eq(reach(creature(1)), "INTERACTTARGET", "the vendor") local goods = G.goods G.goods = {} G.fire("MERCHANT_SHOW") eq(G.keys.F, nil, "not once his window is open, even when he has nothing for us")
  G.fire("MERCHANT_CLOSED") eq(G.keys.F, "INTERACTTARGET", "again after it") G.goods, G.bank[1], G.bag[2] = goods, 200, 100
  G.key = nil reach(nil) reach(creature(4)) eq(next(G.keys), nil, "no key set: nothing is bound") eq(NextGoldFrame.go.text:find("Press"), nil, "nor said") G.key = "F"
  reach(nil) G.bank[1], G.bag[1] = 0, 200

  -- TomTom gets the same point. As the real one, it returns the point that is already there.
  local points = {}
  local function key(p) return p[1] .. ":" .. p[2] .. ":" .. p[3] .. ":" .. p.title end
  local function tomtom()
    points = {}
    TomTom = { RemoveWaypoint = function(_, p) points[key(p)] = nil end, AddWaypoint = function(_, map, x, y, o)
      local p = { map, x, y, title = o.title, from = o.from }
      points[key(p)] = points[key(p)] or p
      return points[key(p)]
    end }
  end
  local function shown() at() local out = {} for _, p in pairs(points) do out[#out + 1] = p.from .. " " .. p.title .. " " .. p[2] end table.sort(out) return table.concat(out, ", ") end
  tomtom() NextGoldFrame:Show() NextGoldCharDB.mail[1], G.bag[1] = 200, 0 eq(shown(), "NextGold Place 2 0.5", "named after the place")
  NextGoldCharDB.mail[1], G.bank[1] = nil, 200 eq(shown(), "NextGold Place 4 0.7", "one arrow, to the next step")
  points = {} eq(shown(), "", "removed in TomTom: stays away") C.Run() eq(shown(), "NextGold Place 4 0.7", "a click brings it back")
  C = G.login(true) tomtom() NextGoldFrame:Show() eq(shown(), "NextGold Place 4 0.7", "back after a reload")
  local pin = G.pin G.pin = nil eq(shown(), "", "goes with the mark") G.pin = pin eq(shown(), "NextGold Place 4 0.7", "comes back with it")
  G.pin = { map = 11, x = 0.1, y = 0.1 } eq(shown(), "", "not beside a mark of the player")
  points["11:0.7:0.7:Place 4"] = { 11, 0.7, 0.7, title = "Place 4", from = "Player" } C.Run() eq(shown(), "Player Place 4 0.7", "the same point of the player is used")
  G.bank[1], NextGoldCharDB.mail[1] = 0, 200 eq(shown(), "NextGold Place 2 0.5, Player Place 4 0.7", "and never removed")
  NextGoldCharDB.mail[1], G.bag[1] = nil, 200 eq(shown(), "Player Place 4 0.7", "ours goes when we are there")
  TomTom = nil
end
-- What the plan costs and gains follows every change to it.
do
  local function total() text() local p = NextGoldCharDB.plan return p.spend, p.profit end
  local function two()
    C = G.start() G.scan = { ["5"] = 1000, ["6"] = 1000 } G.market[5], G.market[6] = { { 1000, 50 } }, { { 1000, 50 } }
    G.goods = { { id = 5, price = 50, stock = -1 }, { id = 6, price = 50, stock = -1 } } plan()
    return total()
  end
  local spend, profit = two() C.Skip(C.Lines()[1]) local s, p = total() eq(s, spend / 2, "skipped: half the cost") eq(p, profit / 2, "and half the gain")
  two() G.goods[1].stock = 0 G.fire("MERCHANT_UPDATE") s, p = total() eq(s, spend / 2, "sold out: half the cost") eq(p, profit / 2, "and half the gain")
  -- A new scan while the plan is in progress: the same plan, at the new prices, once.
  two() C.Run() G.fire("MERCHANT_CLOSED") local plan, lines = NextGoldCharDB.plan, #C.Lines()
  G.clock = G.clock + 10 NextGoldDB.scans.PvP = G.clock - 5 G.scan["5"], G.scan["6"] = 500, 500 C.Fresh()
  s, p = total() eq(NextGoldCharDB.plan, plan, "the same plan") eq(#C.Lines(), lines, "the same products") eq(s, spend, "the same cost") eq(p < profit, true, "a smaller gain")
  local before = p G.scan["5"] = 400 C.Fresh() p = select(2, total()) eq(p, before, "once per scan")
end
-- A price that does not come back holds nothing: the last scan counts, then the usual price.
do
  local function goods()
    C = G.start() G.scan = { ["5"] = 1000, ["6"] = 1000 } G.market[5], G.market[6] = { { 1000, 50 } }, { { 1000, 50 } }
    G.goods = { { id = 5, price = 50, stock = -1 }, { id = 6, price = 50, stock = -1 } } plan() G.fire("MERCHANT_CLOSED")
    for _, l in ipairs(C.Lines()) do l.left, l.toPost = 0, 5 G.bag[l.output] = 5 end
  end
  for _, way in ipairs({ "lost", "throttled" }) do
    goods() G.throttled = way == "throttled" G.fire("AUCTION_HOUSE_SHOW") has(text(), "Checking") local first, second = C.Lines()[1], C.Lines()[2]
    if way == "lost" then local n = #G.searches G.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED") text() eq(#G.searches, n + 1, "dropped: asked again at once") end
    local asked = #G.searches G.clock = G.clock + 6 text() if way == "lost" then eq(#G.searches, asked + 1, "asked once more") end
    G.clock = G.clock + 4 G.throttled = false G.scan[tostring(first.output)] = 900
    local name = "Post 5 Item" .. first.output
    has(text(), name .. " at 900c") has(C.NextStep().about, "from the last scan") eq(first.held, nil, "not on hold: " .. way)
    G.clock = G.clock + 1 has(text(), name, "does not go back to checking")
    G.age = 2 has(text(), name .. " at 1000c") has(C.NextStep().about, "usual price") G.age = 0
    G.scan[tostring(first.output)] = 10 has(text(), "Checking Item" .. second.output) eq(first.held ~= nil, true, "never below cost") eq(#G.posted, 0, "nothing posted by itself")
  end
  goods() G.fire("AUCTION_HOUSE_SHOW") text() G.clock = G.clock + 10 local late = C.Lines()[1].output has(text(), "Post 5 Item" .. late)
  G.market[late] = { { 800, 50 } } G.results(late) has(text(), "at 800c") has(C.NextStep().about, "Cheapest now")
  goods() G.thrown = C.Lines()[1].output arrive(G.thrown) has(text(), "Post 5 Item" .. G.thrown) G.thrown = nil -- the fake game refuses the search for gear
end
-- Goods shown in red are tried. Only what the game refuses leaves the plan, or we would be sent back for ever.
do
  local LEVEL = "You must reach level 40 to purchase that item."
  local function red(refused)
    flip() G.goods[1].forbidden, G.goods[1].refused = true, refused
    has(text(), "Buy 100 Item5") C.Run()
  end
  red() eq(G.bag[5] > 0, true, "bought although red") eq(next(NextGoldCharDB.refused), nil, "not refused")
  red(LEVEL) eq(G.gold, 1000000, "nothing paid") has(text(), "Make a plan") eq(line().left, 0, "off the plan")
  eq(logged("changed", "Needs level 40"), true, "says why")
  eq(planned(), 0, "nor in the next plan") C = G.login() eq(planned(), 0, "remembered")
  G.fire("PLAYER_LEVEL_UP") G.goods[1].refused = nil eq(planned() > 0, true, "tried again after a level")
  red("Another reason") text() eq(line().left, 0, "refused without a level") eq(logged("changed", "Vendor refused"), true, "says so")
  red(ERR_INV_FULL) text() eq(line().left, 100, "full bags are no refusal")
  flip() G.goods[1].refused = "Another reason" C.Run() text() eq(line().left, 100, "not red: any other error says nothing")
  materials() G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED")
  G.goods = { { id = 2, price = 50, stock = -1, forbidden = true, refused = LEVEL } } G.fire("MERCHANT_SHOW") text()
  eq(line().left, 0, "a material too")
end
-- The log: what really happened, once, newest first.
do
  local function rows() local out = {} for i, r in ipairs(NextGoldLogFrame.list.rows or {}) do out[i] = (r.lead and r.row.lead.text .. " " or "") .. r.row.text:gsub("|T.-|t ", "") .. " | " .. (r.note or "") end return out end
  local function show() NextGoldLogFrame:Hide() NextGoldFrame:Show() NextGoldFrame.log.scripts.OnClick() return rows() end
  local function count(kind) local n = 0 for _, e in ipairs(NextGoldCharDB.log) do if e.kind == kind then n = n + 1 end end return n end
  C = G.start(true) eq(NextGoldLogFrame.shown, false, "starts closed") eq(show()[1], "Nothing happened yet | ", "says so") eq(#rows(), 1, "in a row, as the main window")
  NextGoldFrame.log.scripts.OnClick() eq(NextGoldLogFrame.shown, false, "a second click closes it")
  show() NextGoldFrame:Hide() eq(NextGoldLogFrame.shown, false, "closes with the main window")
  NextGoldFrame:Show() eq(NextGoldLogFrame.shown, false, "and stays closed") show() eq(NextGoldLogFrame.point, "BOTTOMLEFT", "at the right")
  NextGoldFrame.right = 1900 show() eq(NextGoldLogFrame.point, "BOTTOMRIGHT", "at the left when the screen ends") NextGoldFrame:Hide()
  NextGoldFrame.right = nil show() NextGoldLogFrame:SetSize(600, 500) NextGoldLogFrame.grip.resized(NextGoldLogFrame) eq(NextGoldLogFrame.points.BOTTOMLEFT, nil, "resized: no longer as high as the main window") eq(NextGoldLogFrame.points.TOPLEFT, true, "still beside it")
  eq(NextGoldDB.size, nil, "the main window keeps its own size") NextGoldFrame.right = 1500 show() eq(NextGoldLogFrame.point, "TOPRIGHT", "too wide for the right side now")
  C = G.login(true) eq(NextGoldLogFrame.w, 600, "as wide after a /reload") eq(NextGoldLogFrame.h, 500, "and as high") C = G.start(true)

  bought() eq(count("planned"), 1, "the plan") eq(count("bought"), 1, "five stacks, one row") eq(entry("bought").qty, 100, "all of them") eq(entry("bought").copper, -5000, "what they cost")
  arrive(5) C.Run() eq(entry("posted").qty, 100, "posted") eq(entry("posted").unit, 1000, "for this much") G.fire("AUCTION_HOUSE_CLOSED")

  -- Mail collected by hand counts too, and once.
  local function hand(m, left) G.inbox = { m } G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.looted = nil G.inbox = left or {} G.fire("MAIL_INBOX_UPDATE") G.tick() G.fire("MAIL_INBOX_UPDATE") G.fire("MAIL_CLOSED") G.tick() end
  hand({ kind = "seller", id = 5, n = 60, cash = 60000, bid = 60000 })
  eq(NextGoldCharDB.earned, 57000, "earned") eq(entry("sold").copper, 60000, "received") eq(entry("sold").profit, 57000, "profit") eq(entry("sold").id, 5, "which item") eq(NextGoldDB.sales.PvP.Item5.sold, 60, "once")
  hand({ kind = "seller", id = 5, n = 10, cash = 10000, bid = 10000 }) eq(count("sold"), 1, "the same again adds up") eq(entry("sold").qty, 70, "both")
  eq(NextGoldCharDB.totals[5].gap, 3500, "each earned 950, and the plan expected 900 after the cut")
  hand({ kind = "seller", id = 4, n = 3, cash = 300, bid = 300 }) eq(entry("sold").qty, 70, "not ours") eq(NextGoldDB.sales.PvP.Item4.sold, 3, "but learned")
  NextGoldDB.deposit[5] = 2 hand({ kind = "expired", id = 5, n = 10, stacks = 2 }, { { kind = "expired", id = 5, n = 5 } }) eq(entry("expired").qty, 5, "one attachment out")
  hand({ kind = "expired", id = 5, n = 5 }) eq(entry("expired").qty, 10, "then the other") eq(entry("expired").copper, -20, "the deposit is lost") eq(line().toPost, 10, "to post again")
  local before = NextGoldCharDB.earned
  G.inbox = { { kind = "seller", id = 5, n = 1, cash = 9, bid = 9 } } G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.looted, G.hidden = nil, 9 G.inbox = { { kind = "letter", id = 4, n = 1 } } G.fire("MAIL_INBOX_UPDATE")
  eq(NextGoldCharDB.earned, before, "pushed out of view by new mail: not collected") G.hidden = 0 G.fire("MAIL_CLOSED") G.tick()

  -- What the window shows, after a /reload.
  C = G.login(true) local r = show() eq(r[1], "Current plan | ", "first") eq(r[2], "Spend | 5000c") has(r[3], "Expect | +") has(r[4], "Time | ") has(r[5], "Expect per hour | +") has(r[6], "Status | Earned +") eq(r[7], "Unsold goods | 1000c") eq(r[8], "Items | Earned +66500c", "a section of their own") eq(r[9], "Sold Item5 x70 | +66500c")
  local function click(i) local b = NextGoldLogFrame.list.rows[i].row b.scripts.OnClick(b, "LeftButton") r = rows() end
  for _, i in ipairs({ 2, 3, 4, 5, 7 }) do -- all figures look the same: a label, its value, and nothing else
    local b = NextGoldLogFrame.list.rows[i].row eq(b.font, GameFontHighlight, "one font") eq(b.text:find("|", 1, true), nil, "no icon and no color")
  end
  for _, i in ipairs({ 8, 6, 1 }) do local b = NextGoldLogFrame.list.rows[i].row b.scripts.OnClick(b, "LeftButton") end r = rows() has(r[2], "Status | Earned +") has(r[3], "Items | Earned +") has(r[4], "Today | Earned +") has(r[5], "Expired Item5 x10 | <red>-20c") has(r[6], "Sold Item5 x70 | +66500c") has(r[7], "Posted Item5 x100 | 1000c each") has(r[8], "Bought Item5 x100 | -5000c") has(r[9], "New plan Spend 5000c | Expect +")
  do -- an item looks the same in Items and in a day
    local day = NextGoldLogFrame.list.rows[6].row click(3) local item = NextGoldLogFrame.list.rows[4].row
    eq(item.text, day.text, "icon, colour, name and amount") has(item.text, "|T") eq(item.lead.text, day.lead.text, "and the column before it") click(3)
  end
  local row = NextGoldLogFrame.list.rows[6].row GameTooltip.lines = {} row.scripts.OnEnter(row) has(table.concat(GameTooltip.lines), "Profit") has(table.concat(GameTooltip.lines), "Received")
  -- One row for each product and day, whatever happened in between. A log saved before is put together at login.
  do
    local kept = NextGoldCharDB.log NextGoldCharDB.log = {}
    local function sale(id, qty, copper, profit) return { id = id, name = "Item" .. id, qty = qty, copper = copper, profit = profit } end
    G.ns.Log("sold", sale(5, 2, 900, 800)) G.ns.Log("sold", sale(4, 2, 50, -10)) G.ns.Log("sold", sale(5, 1, 500, 400)) G.ns.Log("sold", { name = "Item5", copper = 900 }) G.ns.Refresh() r = rows()
    eq(#r, 7, "a row each") has(r[5], "Sold Item5 | Received 900c") has(r[6], "Sold Item5 x3 | +1200c") has(r[7], "Sold Item4 x2 | <red>-10c") eq(entry("sold").copper, 900, "the newest last") local b0 = NextGoldLogFrame.list.rows[5].row GameTooltip.lines = {} b0.scripts.OnEnter(b0) has(table.concat(GameTooltip.lines), "Received")
    local now, a, b, c = G.clock, sale(5, 2, 900, 800), sale(4, 2, 50, -10), sale(5, 1, 500, 400) for _, e in ipairs({ a, b, c }) do e.kind, e.at = "sold", now end
    NextGoldCharDB.log = { a, b, c } C = G.login(true) eq(#NextGoldCharDB.log, 2, "put together") eq(NextGoldCharDB.log[2].qty, 3, "nothing lost") eq(NextGoldCharDB.log[2].profit, 1200, "nor its profit")
    NextGoldCharDB.log = kept show() for _, i in ipairs({ 8, 6, 1 }) do local b = NextGoldLogFrame.list.rows[i].row b.scripts.OnClick(b, "LeftButton") end r = rows()
  end
  local drawn = NextGoldLogFrame.list.rows G.ns.Refresh() eq(NextGoldLogFrame.list.rows, drawn, "nothing new: not drawn again")
  -- Sections open and close. All start open. Items has the results of each product.
  local all = #r click(4) eq(#r, 4, "a day closes") has(r[4], "Today | Earned +") click(4) eq(#r, all, "and opens")
  click(1) eq(#r, all + 4, "the plan opens") click(6) eq(#r, all + 5, "Status") click(8) eq(#r, all + 6, "and Items") eq(r[9], "Sold Item5 x70 | +66500c")
  row = NextGoldLogFrame.list.rows[9].row GameTooltip.lines = {} row.scripts.OnEnter(row) has(table.concat(GameTooltip.lines), "Expired") has(table.concat(GameTooltip.lines), "Sales against the plan")
  G.ns.Total(4, 0, 2, -30) NextGoldCharDB.earned = NextGoldCharDB.earned + 470 click(1) click(1)
  eq(r[8], "Earlier sales | +500c", "the last of Status") eq(r[9], "Items | Earned +66500c", "rounded") has(r[11], "Expired Item4 x2 | <red>-30c")
  click(9) click(6) click(1)
  G.clock = G.clock + 24 * 3600 G.ns.Log("crafted", { id = 5, qty = 1 }) G.ns.Refresh() r = rows() has(r[4], "Today | ") has(r[5], "Crafted Item5 x1") has(r[6], "Yesterday | Earned +")
  G.clock = G.clock + 13.5 * 24 * 3600 C = G.login(true) eq(#NextGoldCharDB.log, 1, "older than 14 days is gone") has(show()[12], "/") eq(NextGoldCharDB.totals[5].sold, 70, "but still counted")

  -- Purchases at the Auction House, with the price that was confirmed. One that fails says so.
  purchase() eq(entry("bought").qty, 200, "logged when paid") eq(entry("bought").copper < 0, true, "with the price")
  materials() C_AuctionHouse.StartCommoditiesPurchase(1, 10) G.fire("COMMODITY_PRICE_UPDATED", 90, 900) C_AuctionHouse.ConfirmCommoditiesPurchase(1, 10) eq(entry("bought").copper, -900, "by hand too")
  G.fire("COMMODITY_PURCHASE_FAILED") eq(entry("failed").qty, 10, "failed")
end
-- Bulk goods go in one auction, however small those of others are: it is paid part by part as it sells.
do
  bought() G.stack, G.market[5] = 20, { { 1000, 50, 0, 5 } } arrive(5) has(text(), "Post 100 Item5") C.Run() eq(#G.posted, 1, "one click") eq(line().toPost, 0, "all of it")
end
-- Full bags: no trip to buy what does not fit, and posting first when that makes room.
do
  C = G.start() G.stack = 20 G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  local l, from = C.Lines()[1], nil
  G.bag[2] = 1000 has(text(), "Auction House to buy")
  for _, s in ipairs(C.Phases()) do if s.key == "ah" then from = s end end assert(from, "only the Auction House is left")
  G.slots = 1 has(text(), "Free ") eq(C.NextStep().run, nil, "no trip for what does not fit")
  l.toPost, G.bag[3] = 5, 5 has(text(), "Auction House to post")
  G.slots = 2 has(text(), "Auction House to post") l.held = 4 has(text(), "Auction House to buy") l.held = nil
  G.slots = 1000 has(text(), "Auction House to buy")
end
-- Tools a recipe needs, such as Flint and Tinder: Item9 here, sold by Ann.
do
  local function start(vendor, needs)
    C = G.start(true) G.needs = needs or { { "Item9", 1 } }
    GetLibQuestieDB = function() return { Support = { Get = function() return { private = { areaIdToUiMapIdOverride = "return {}", areaIdToUiMapId = "return { [10] = 11 }" } } end },
      Item = { vendors = function(id) return id == 9 and vendor and { 1 } or nil end, IdsByName = function(n) return n == "Item9" and { 9 } or nil end, BuildNameIndexAsync = function() coroutine.yield() end },
      Object = { IdsByName = function(n) return n == "Anvil" and { 5 } or nil end, BuildNameIndexAsync = function() coroutine.yield() end, name = function() return "The Anvil" end, spawns = function() return { [10] = { { 60, 60 } } } end },
      Npc = { name = function() return "Ann" end, friendlyToFaction = function() return "H" end, spawns = function() return { [10] = { { 30, 40 } } } end } } end
    G.goods = { { id = 9, price = 18, stock = -1 }, { id = 2, price = 50, stock = -1 } }
    G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() for _ = 1, 3 do G.second() G.retry() end
  end
  local function crafting() G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds() return text() end
  start(true) eq(#C.Lines(), 1, "planned: the tool can be bought") G.bag[1], G.bag[2] = 200, 100
  has(crafting(), "Buy 1 Item9 from Ann") G.profession = nil G.fire("TRADE_SKILL_CLOSE")
  local item = phase("vendor")[1] eq(item.id, 9, "in the list") eq(item.tool, true, "as a tool")
  G.bank[9] = 1 has(text(), "Get 1 Item9 from your bank") G.bank[9] = nil
  G.fire("MERCHANT_SHOW") eq(G.bag[9], 1, "bought once") G.fire("MERCHANT_CLOSED")
  eq(C.NextStep().about, "Opens Leatherworking", "then the craft") has(crafting(), "Craft 100 Item3") eq(phase("vendor"), nil, "nothing more to buy")
  start(true) G.goods = { { id = 9, price = 900000, stock = -1 } } G.fire("MERCHANT_SHOW") eq(C.NextStep().run, nil, "not for more than the plan earns") eq(G.bag[9] or 0, 0, "nor by itself")
  start(false) eq(#C.Lines(), 0, "no vendor: not planned") eq(logged("skipped", "Item9"), true, "says why") G.bag[9] = 1 C.MakePlan() for _ = 1, 3 do G.second() G.retry() end eq(#C.Lines(), 1, "planned once we have it")
  start(true) G.bag[1], G.bag[2], G.bag[9] = 200, 100, 1 crafting() G.bag[9] = nil G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds() has(text(), "Buy 1 Item9") -- sold again
  start(true, { { "Anvil", 0 } }) G.bag[1], G.bag[2] = 200, 100 NextGoldFrame:Show() eq(crafting(), "Missing: Anvil", "a place is named") has(C.NextStep().about, "100 Item3")
  C.Run() eq(G.bag[1], 200, "nothing made without it") G.near = "Anvil" G.second() eq(NextGoldFrame.go.text, "Craft 100 Item3", "there: offered by itself") eq(NextGoldFrame.go.enabled, true, "and can be clicked") G.near = nil
  G.second() eq(NextGoldFrame.go.text, "Missing: Anvil", "gone again, like a fire that burned out")
  -- Known before the profession is open, also when it was read beside one, and the arrow leads there.
  G.profession = nil G.fire("TRADE_SKILL_CLOSE") eq(C.NextStep().about, "Opens Leatherworking. Needed nearby: Anvil", "said before") eq(C.NextStep().near.name, "The Anvil", "where it is") eq(C.NextStep().spell, "Leatherworking", "the click still opens it")
  eq(G.pin.x, 0.6, "on the map") has(crafting(), "Missing: Anvil") eq(C.NextStep().near.name, "The Anvil", "and when it is open") eq(C.NextStep().run ~= nil, true, "a click marks it again")
  G.near = "Anvil" G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds() G.near = nil eq(NextGoldCharDB.recipes[77].places[1], "Anvil", "kept when read beside one")
  local first, other = line(), {} for k, v in pairs(first) do other[k] = v end other.recipe = 78 table.insert(C.Lines(), other)
  has(text(), "Craft 100 Item3") C.NextStep().run() eq(G.bag[1], 0, "what needs no place goes first")
end

---------------------------------------------------------------- how long the plan takes
do
  materials() local T = G.ns.Time
  G.cast = 2000
  -- one purchase 15, its mail 3, the way to the mailbox 40, 100 crafts of 2 seconds, back to the Auction House 40, one post 10
  NextGoldCharDB.plan.time = nil eq(T.Left(), 308, "all that is left")
  G.fire("AUCTION_HOUSE_CLOSED") eq(T.Left(), 348, "elsewhere: also the way there")
  G.bag[1] = 200 eq(T.Left(), 250, "nothing to buy or collect") line().left, line().toPost = 50, 50 eq(T.Left(), 150, "less with every craft")
  G.bag[3] = 100 line().left, line().toPost = 0, 100 G.fire("AUCTION_HOUSE_SHOW") eq(T.Left(), 10, "there: only the post") line().toPost = 0 eq(T.Left(), 0, "done") eq(NextGoldCharDB.plan.time, 308, "the time of the whole plan stays")
  -- Polestar: each way from the stop before it, the first from where we stand
  materials() T = G.ns.Time G.cast = 0 G.bag[2] = 0 G.fire("AUCTION_HOUSE_CLOSED")
  local at, asked, busy = { Auctioneer = 1, Mailbox = 2, [2] = 9 }, {}, false
  G.ns.Nearest = function(id) return at[id] and { name = "N" .. at[id], map = at[id], x = 0.5, y = 0.5, continent = 1, at = { x = at[id] * 100, y = 0 } } end
  Polestar = { Nav = { API = { version = 1, Estimate = function(from, _, _, to)
    if busy then return nil, "busy" end
    asked[#asked + 1] = (from or "me") .. ">" .. to
    return 100
  end } } }
  -- vendor 5, purchase 15, mail 3, post 10, and four ways of 100
  busy = true eq(T.Left(), 0, "nothing to show before the planner has answered") busy = false
  eq(T.Left(), 433, "way by way") eq(table.concat(asked, " "), "me>9 9>1 1>2 2>1", "vendor, Auction House, mailbox, Auction House")
  T.Left() eq(#asked, 4, "asked once") G.place = { 500, 0, 0, 1 } T.Left() eq(asked[5], "me>9", "again from elsewhere") eq(#asked, 5, "only the first way")
  local trip = T.Trip(2) eq(trip.seconds, 200, "a product pays for the way to its vendor and back") eq(asked[6], "1>9", "the way back is known") eq(#asked, 6, "so one question")
  G.clock = G.clock + 301 Polestar.Nav.API.Estimate = function() return nil, "unknown" end local walk = T.Left() eq(walk > 193 and walk < 433, true, "no way known: on foot")
  Polestar = nil G.clock = G.clock + 301 eq(T.Left(), walk, "the same without a planner")
  local why = "loading" ShortestPathForever = { API = { version = 2, minor = 18, Estimate = function(from) if why then return nil, why end return from == "player" and 50 or 100 end } }
  eq(T.Left(), walk, "Shortest Path Forever is still loading") why = nil eq(T.Left(), 383, "then its times count")
  ShortestPathForever.API.version = 3 G.clock = G.clock + 301 eq(T.Left(), walk, "not a version we do not know") ShortestPathForever = nil G.place = { 0, 0, 0, 1 }
  -- Two vendors: the nearest first, whatever the order of the list
  do
    local all, near, far = G.ns.Shortages, { id = 4, qty = 1, unit = 1, limit = 1, source = "vendor" }, { id = 2, qty = 1, unit = 1, limit = 1, source = "vendor" }
    at[4] = 5
    G.ns.Shortages = function() return { far, near } end
    local left = T.Left() has(C.NextStep().text, "from N5") eq(C.NextStep().about, nil, "nothing more to say")
    G.ns.Shortages = function() return { near, far } end eq(T.Left(), left, "the time follows the same order")
    G.place = { 900, 0, 0, 1 } has(C.NextStep().text, "from N9")
    G.ns.Shortages, at[4], G.place = all, nil, { 0, 0, 0, 1 }
  end
  -- No other addon: the places are those where the player opened a window
  materials() T, G.map = G.ns.Time, 11
  local function open(x, event, npc) G.place, G.npc = { x, 0, 0, 1 }, npc G.fire(event) end
  open(0, "AUCTION_HOUSE_CLOSED") open(0, "AUCTION_HOUSE_SHOW", "Creature-0-1-2-3-55-0") open(0, "AUCTION_HOUSE_CLOSED") open(560, "MAIL_SHOW") open(560, "MAIL_CLOSED")
  local auctioneer = G.ns.Nearest("Auctioneer") eq(auctioneer.x, 0, "knows where it was") eq(G.ns.Nearest("Mailbox").at.x, 560, "the mailbox too")
  G.reach = "Creature-0-1-2-3-55-9" eq(G.ns.InReach(auctioneer), true, "and who serves there") G.reach, G.npc = nil, nil
  G.place = { 0, 0, 0, 1 } local before = T.Left() eq(before, 268, "purchase 15, mail 3, post 10, the least to the Auction House, and 100 to the mailbox and back")
  G.clock = G.clock + 5000 G.fire("PLAYER_REGEN_DISABLED") G.fire("PLAYER_REGEN_ENABLED") eq(T.Left(), before, "whatever the player did meanwhile")
  C = G.login() eq(G.ns.Nearest("Mailbox").at.x, 560, "kept after a /reload")
end
---------------------------------------------------------------- how far the plan is, and what other addons add
do
  C = G.start(true) G.cast = 2000 G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") NextGoldFrame:Show() eq(NextGoldFrame.title, "Next Gold", "no plan")
  C.SetBudget(500000) C.MakePlan() eq(NextGoldFrame.title, "Next Gold: 0 of 1 done", "nothing done yet")
  -- The plan in the log: its time gets less with each step, but what it earns an hour stays.
  local function stat(name)
    NextGoldLogFrame:Hide() NextGoldFrame.log.scripts.OnClick()
    for _, r in ipairs(NextGoldLogFrame.list.rows) do if r.text == name then return r.note end end
  end
  local plan, ns = NextGoldCharDB.plan, G.ns eq(plan.time > 0, true, "timed while the log was closed")
  local rate = ns.Signed(plan.profit * 3600 / plan.time, ns.Rounded) eq(stat("Time"), plan.time .. "s") eq(stat("Expect per hour"), rate)
  eq(ns.Rounded(40087), "40100c", "no coppers in a sum of gold") eq(ns.Rounded(1234567), "1230000c", "nor silver in a hundred")
  local function head() for _, r in ipairs(G.rows) do if r.phase == "craft" then return r.note end end end
  eq(line().left, 100, "100 crafts of 2 seconds") eq(head(), "1 item, 200s", "the time they take")
  line().left = 31 eq(stat("Time"), G.ns.Time.Left() .. "s") eq(stat("Expect per hour"), rate, "the same") eq(G.ns.Time.Left() < plan.time, true, "less left") G.fire("PLAYER_MONEY") eq(head(), "1 item, 90s", "less with each craft") line().left = 29 G.fire("PLAYER_MONEY") eq(head(), "1 item", "under a minute says nothing")
  line().left, line().toPost = 0, 5 G.fire("PLAYER_MONEY") eq(NextGoldFrame.title, "Next Gold: 0 of 1 done", "not before it is posted")
  line().toPost = 0 G.fire("PLAYER_MONEY") eq(NextGoldFrame.title, "Next Gold: 1 of 1 done", "posted") eq(stat("Time"), nil, "no time left")
  C.MakePlan() G.ns.Planner.Cut(line(), 0) G.fire("PLAYER_MONEY") eq(NextGoldFrame.title, "Next Gold", "what a check took off does not count") G.cast = 0
end
do
  C = G.start(true) eq(said("Questie"), false, "not before the window opens") NextGoldFrame:Show()
  eq(said("Questie: "), true, "what is missing") eq(said("TomTom: "), true, "and what it adds") eq(said("TradeSkillMaster"), true, "all three")
  G.said = {} C = G.login(true) NextGoldFrame:Show() eq(#G.said, 0, "once, ever")
  C = G.start(true) TomTom = {} NextGoldFrame:Show() eq(said("TomTom"), false, "not what is there") eq(said("Questie: "), true, "only the rest") TomTom = nil
end
print("step tests passed")

-- The neutral Auction House has a bigger cut and other prices: nothing is scanned, looked up, bought or posted there.
for _, side in ipairs({ "Alliance", false }) do
  C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() C.Lines()[1].toPost, G.bag[3] = 5, 5
  local scan = G.scanner(true) G.side = side or nil G.fire("AUCTION_HOUSE_SHOW") G.second()
  eq(said("neutral Auction House"), true, "says so") C.Scan() eq(scan.runs, 0, "not scanned")
  eq(#G.searches, 0, "nothing looked up") C.Run() eq(#G.posted + G.started, 0, "nothing posted or bought")
  AUCTIONATOR_SAVEDVARS.TimeOfLastBrowseScan = 990 G.finish() eq(NextGoldDB.scans.PvP, 900, "a scan by hand is not one of our market")
  eq(NextGoldCharDB.spots.Auctioneer, nil, "its place is not learned")
  G.fire("AUCTION_HOUSE_CLOSED") C.Lines()[1].toPost, G.side = 0, "Horde" scan.IsAutoscanReady = function() return false end
  G.fire("AUCTION_HOUSE_SHOW") G.second() eq(scan.runs, 1, "our own is scanned again after it")
  G.finish() eq(NextGoldDB.scans.PvP, 990, "and noted")
end
-- The arrow never leads to a neutral auctioneer, but may lead to a neutral vendor.
do
  G.start() local sides = { [3] = "AH", [5] = "H" }
  local npc = { name = function(id) return "Npc " .. id end, friendlyToFaction = function(id) return sides[id] end, spawns = function(id) return { [10] = { { id * 10, 10 } } } end }
  GetLibQuestieDB = function() return { Item = { vendors = function() return { 3, 5 } end }, Npc = npc,
    Support = { Get = function() return { private = { areaIdToUiMapIdOverride = "return {}", areaIdToUiMapId = "return { [10] = 11 }" } } end } } end
  QuestieLoader = { ImportModule = function() return { townsfolk = { Auctioneer = { 3, 5 } } } end }
  eq(G.ns.Nearest("Auctioneer").name, "Npc 5", "of our side, though farther") eq(G.ns.Nearest(2).name, "Npc 3", "the nearest vendor")
end
-- Sales and scan times of one ruleset and faction say nothing about another.
do
  C = G.start() local S = G.ns.Sources S.AddSales("Item5", 10, 0, 100) eq(S.ScanAge(), 100, "scanned here")
  Auctionator.State.CurrentRealm = "PvE Horde" C = G.login() S = G.ns.Sources
  eq((S.Sales("Item5")), 0, "not sold there") eq(S.ScanAge(), nil, "nor scanned") S.AddSales("Item5", 3, 0, 100)
  Auctionator.State.CurrentRealm = "PvP" C = G.login() eq((G.ns.Sources.Sales("Item5")), 10, "kept apart")
end
