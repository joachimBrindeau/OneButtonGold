-- lua tests/steps.lua : one fresh fake game per situation the full cycle in run.lua does not meet.
local print = print
local G = dofile("tests/game.lua")
local eq, has = G.eq, G.has
local C
local function text() return C.NextStep().text end
local function line() return C.Lines()[1] end
local function said(part)
  for _, t in ipairs(G.said) do if t:find(part, 1, true) then return true end end
  return false
end

-- A vendor sells Item5 for 50c, players sell it for 1000c.
local function flip(stock)
  C = G.start()
  G.scan = { ["5"] = 1000 }
  G.market[5] = { { 1000, 50 } }
  G.goods = { { id = 5, price = 50, stock = stock or -1 } }
  G.fire("MERCHANT_SHOW")
  C.SetBudget(500000) C.MakePlan()
  eq(#C.Lines(), 1, "one flip planned") eq(line().kind, "vendor", "a vendor flip")
end
local function bought()
  flip()
  for _ = 1, 5 do C.Run() end
  G.fire("MERCHANT_CLOSED")
  eq(line().toPost, 100, "everything bought is to be posted")
end
local function lookUp(id) text() G.results(id) end

-- A plan that needs Item1 from the Auction House. Item2 is already in the bags.
local function materials()
  C = G.start()
  G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") G.profession = nil G.fire("TRADE_SKILL_CLOSE")
  G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED")
  C.SetBudget(500000) C.MakePlan()
  G.bag[2] = 100
  G.fire("AUCTION_HOUSE_SHOW") lookUp(1)
  has(text(), "Buy 200 Item1, 20000c")
end
local function purchase()
  materials()
  C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) C.Run()
  G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("AUCTION_HOUSE_CLOSED")
  eq(NextGoldCharDB.mail[1], 200, "the purchase is awaited")
end

---------------------------------------------------------------- vendor flips
flip()
for i = 1, 5 do
  has(text(), "Buy 20 Item5, 1000c") C.Run()
  eq(line().left, 100 - 20 * i, "left to buy") eq(line().toPost, 20 * i, "bought goods are to be posted")
end
eq(G.gold, 995000, "paid the vendor price")
has(text(), "Auction House to post") G.fire("MERCHANT_CLOSED")
G.fire("AUCTION_HOUSE_SHOW") lookUp(5)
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
G.goods[1].price = 55 G.fire("MERCHANT_UPDATE") has(text(), "Buy 20 Item5, 1100c")

flip() -- gold for three only
G.gold = 170 has(text(), "Buy 3 Item5, 150c")

flip() -- goods that leave the bags are not a purchase
C.Run() G.add(5, -4) eq(line().toPost, 20, "using some changes nothing") eq(line().left, 80, "still to buy")
G.add(5, 4) eq(line().toPost, 20, "getting them back changes nothing")

---------------------------------------------------------------- posting
bought() -- not a commodity
G.items[5] = true G.market[5] = { { 900, 1 }, { 800, 1 }, { 950, 1 } }
G.fire("AUCTION_HOUSE_SHOW") has(text(), "Checking Item5") G.results(5)
has(text(), "Post 100 Item5 at 800c") C.Run()
eq(G.posted[1].how, "item", "posted as an item") eq(G.posted[1][3], 800, "at the lowest buyout") eq(line().toPost, 0, "all posted")

for _, how in ipairs({ "commodity", "item" }) do -- Blizzard asks to confirm the post
  bought()
  G.items[5], G.asks = how == "item" or nil, true
  G.fire("AUCTION_HOUSE_SHOW") lookUp(5) C.Run()
  eq(G.cached[how], 1, "handed to Blizzard's " .. how .. " frame") eq(line().toPost, 100, "not posted until it leaves the bags")
  G.add(5, -100) eq(line().toPost, 0, "posted once confirmed")
end

bought() -- nobody else sells it, then one absurd listing, then one just below our floor
G.market[5] = {} G.fire("AUCTION_HOUSE_SHOW") lookUp(5) has(text(), "at 1000c") G.fire("AUCTION_HOUSE_CLOSED")
G.market[5] = { { 99999, 1 } } G.fire("AUCTION_HOUSE_SHOW") lookUp(5) has(text(), "at 1500c") G.fire("AUCTION_HOUSE_CLOSED")
G.market[5] = { { 53, 1 } } G.fire("AUCTION_HOUSE_SHOW") lookUp(5) has(text(), "at 53c") G.fire("AUCTION_HOUSE_CLOSED")
G.market[5] = { { 52, 5 } } G.fire("AUCTION_HOUSE_SHOW") lookUp(5) has(text(), "Make a plan")
eq(line().held, true, "held below cost") eq(said("Holding Item5"), true, "says why") eq(#G.posted, 0, "nothing posted")
G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") eq(line().held, nil, "looks again on the next visit")

bought() -- soulbound goods cannot be posted
G.bound[5] = true G.fire("AUCTION_HOUSE_SHOW") text() eq(#G.searches, 0, "no lookup for bound goods")

bought() -- goods that arrive while a post is on its way do not hide part of it
G.asks = true G.fire("AUCTION_HOUSE_SHOW") lookUp(5) C.Run()
G.add(5, 10) G.add(5, -100)
eq(line().toPost, 0, "all 100 were posted")

bought() -- a new plan while a post is on its way
G.asks = true G.fire("AUCTION_HOUSE_SHOW") lookUp(5) C.Run()
C.MakePlan() G.add(5, -100)
for _, l in ipairs(C.Lines()) do eq(l.toPost, 0, "a new plan does not forget the post") end

bought() -- a second click while the first post is on its way
G.asks = true G.fire("AUCTION_HOUSE_SHOW") lookUp(5) C.Run()
has(text(), "Posting...") C.Run() eq(#G.posted, 1, "posted once")
G.clock = G.clock + 10 has(text(), "Checking Item5") -- no answer: offered again

for _, cheap in ipairs({ { 40, 1 }, { 40, 30, 30 } }) do -- one cheap unit, then our own cheap ones
  bought()
  G.market[5] = { cheap, { 1000, 50 } } G.fire("AUCTION_HOUSE_SHOW") lookUp(5)
  has(text(), "Post 100 Item5 at 1000c")
end

---------------------------------------------------------------- failed purchases
for _, event in ipairs({ "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_FAILED" }) do
  for _, confirmed in ipairs({ false, true }) do
    materials()
    C.Run() has(text(), "Getting final price")
    if confirmed then
      G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) C.Run()
      eq(C.NextStep().wait, true, "waits for the answer")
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
G.gold = 19999 has(text(), "Not enough gold for Item1") C.Run() eq(G.started, 0, "no purchase without the gold")
materials()
C.Run() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") has(text(), "Checking Item1") -- leaving forgets it

materials() -- leaving before the answer to a confirmed purchase
C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) C.Run()
G.fire("AUCTION_HOUSE_CLOSED") eq(NextGoldCharDB.mail[1], 200, "paid goods are awaited")
G.fire("AUCTION_HOUSE_SHOW") has(text(), "mailbox") eq(G.confirmed, 1, "never bought twice")

materials() -- skipping a product drops its quote
C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) C.Skip(line())
eq(G.cancelled, 1, "quote cancelled") has(text(), "Make a plan")

materials() -- a purchase made elsewhere is not ours
C.Run() G.fire("COMMODITY_PURCHASE_SUCCEEDED") eq(next(NextGoldCharDB.mail), nil, "nothing is awaited")

materials() -- the price never comes
C.Run() G.clock = G.clock + 9 has(text(), "Getting final price")
G.clock = G.clock + 1 has(text(), "Checking Item1") eq(G.cancelled, 1, "asked again after 10 seconds")

materials() -- a material that is not sold in bulk
G.items[1] = true G.fire("AUCTION_HOUSE_SHOW") lookUp(1) text()
eq(said("sold one by one"), true, "says why") C.MakePlan() eq(#C.Lines(), 0, "not planned again")

C = G.start() -- one item both resold and used for crafting
G.scan["2"] = 1000 G.market[2] = { { 1000, 50 } }
G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") G.profession = nil G.fire("TRADE_SKILL_CLOSE")
G.fire("MERCHANT_SHOW") C.SetBudget(500000) C.MakePlan() eq(#C.Lines(), 2, "a craft and a flip")
local need = 0
for _, l in ipairs(C.Lines()) do need = need + l.left end
for _ = 1, 50 do if C.NextStep().run and C.NextStep().phase == "buy" then C.Run() end end
eq(G.bag[2], need, "enough for both")

---------------------------------------------------------------- full bags at the mailbox
purchase()
G.fire("MAIL_SHOW") has(text(), "Collect auction mail") C.Run()
for _ = 1, 20 do G.tick() has(text(), "Collecting...") end
eq(said("bags full"), false, "patient for 20 checks")
G.tick() eq(said("Are your bags full?"), true, "then says so") eq(G.tick(), 0, "and stops checking")
eq(NextGoldCharDB.mail[1], 200, "still awaited") has(text(), "Collect auction mail")
C.Run() G.deliver() eq(G.bag[1], 200, "works after making room") eq(next(NextGoldCharDB.mail), nil, "nothing awaited")

purchase() -- leaving while a mail is on its way
G.inbox[2] = { kind = "expired", id = 3, n = 4 }
G.fire("MAIL_SHOW") C.Run() G.fire("MAIL_CLOSED") G.tick()
eq(G.tick(), 0, "stops checking") eq(NextGoldDB.sales.Item3, nil, "a mail not taken is not recorded")
eq(NextGoldCharDB.mail[1], 200, "still awaited")

flip() -- expired goods collected after buying the same item from a vendor
C.Run() G.fire("MERCHANT_CLOSED")
G.inbox = { { kind = "expired", id = 5, n = 4 } }
G.fire("MAIL_SHOW") C.Run() G.deliver()
eq(line().toPost, 24, "counted once") eq(line().left, 80, "not taken for a purchase")

bought() -- a new mail arrives while a sale is being collected
G.inbox = { { kind = "seller", id = 5, n = 60 } }
G.fire("MAIL_SHOW") C.Run()
G.inbox, G.looted = { { kind = "letter", id = 4, n = 1 } }, nil G.tick()
eq(NextGoldDB.sales.Item5.sold, 60, "the sale is recorded") eq(said("bags full"), false, "no false alarm")

---------------------------------------------------------------- mail collected by hand
local function inboxUpdate() G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") return NextGoldCharDB.mail[1] end
purchase()
G.clock = G.clock + 3600 eq(inboxUpdate(), 200, "still in the mailbox: awaited")
G.inbox, G.hidden = {}, 1 eq(inboxUpdate(), 200, "more mail than shown: awaited")
G.hidden = 0 eq(inboxUpdate(), nil, "gone from the mailbox: collected by hand")
purchase()
G.inbox = {}
G.clock = G.clock + 89 eq(inboxUpdate(), 200, "just bought: the mail may still be on its way")
G.clock = G.clock + 1 eq(inboxUpdate(), nil, "after 90 seconds it is not")

C = G.start() -- only auction mail is taken, and never one that asks for gold
G.inbox = { { kind = "letter", id = 4, n = 1 }, { kind = "buyer", id = 4, n = 1, cod = 500 } }
G.fire("MAIL_SHOW") has(text(), "Make a plan")

---------------------------------------------------------------- the real window on the real steps
C = G.start(true)
G.goods = { { id = 5, price = 50, stock = -1 } } G.scan = { ["5"] = 1000 } G.market[5] = { { 1000, 50 } }
G.fire("MERCHANT_SHOW") eq(NextGoldFrame:IsShown(), false, "stays closed without a plan")
C.SetBudget(500000) C.MakePlan()
G.fire("MERCHANT_CLOSED") G.fire("MERCHANT_SHOW") eq(NextGoldFrame:IsShown(), true, "opens where there is something to do")
eq(NextGoldFrame.go.text, "Buy 20 Item5, 1000c", "the button names the step")
for _ = 1, 5 do NextGoldFrame.go.scripts.OnClick() end
G.fire("MERCHANT_CLOSED") eq(NextGoldFrame.go.enabled, false, "nothing to click on the way")
G.fire("AUCTION_HOUSE_SHOW") G.results(5) eq(NextGoldFrame.go.text, "Post 100 Item5 at 1000c", "ready to post")
NextGoldFrame.go.scripts.OnClick() eq(#G.posted, 1, "posted from the window") eq(NextGoldFrame.go.text, "Make a plan", "done")
print("step tests passed")
