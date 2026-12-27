-- Exercises planning around Auctionator scans.
local G, S = ...
local eq, has = G.eq, G.has
local text = S.text
local C

---------------------------------------------------------------- Auctionator still reads the prices
do
  C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") G.fire("AUCTION_HOUSE_SHOW")
  G.scanner() G.progress(0.429)
  C.MakePlan() eq(#C.Lines(), 0, "no plan on old prices") eq(text(), "Reading prices for your next plan (42%)...", "says how far") eq(C.NextStep().run, nil, "waits")
  G.finish() eq(#C.Lines(), 1, "planned by itself")
  local plan = OneButtonGoldCharDB.plan G.scanned() eq(OneButtonGoldCharDB.plan, plan, "only when asked")
  G.progress(0.5, "full_") has(text(), "Reading prices for your next plan (50%)") C.MakePlan() G.fire("AUCTION_HOUSE_CLOSED")
  eq(text():find("Reading prices"), nil, "a failed scan blocks nothing") G.scanned() eq(OneButtonGoldCharDB.plan, plan, "and is forgotten")
end

-- Scanning with Auctionator's own scan.
do
  C = G.start(true)
  C.Scan() local scan = G.scanner()
  C.Scan() eq(scan.runs, 0, "not away from the Auction House") OneButtonGoldFrame:Show() G.fire("AUCTION_HOUSE_SHOW")
  C.Scan() C.Scan() eq(scan.runs, 1, "once")
  local plan = OneButtonGoldCharDB.plan G.finish()
  eq(OneButtonGoldCharDB.plan, plan, "nothing planned before") C.MakePlan() plan = OneButtonGoldCharDB.plan G.scanned() eq(OneButtonGoldCharDB.plan, plan, "the same prices")
  OneButtonGoldDB.scans.PvP = G.clock + 5 G.clock = G.clock + 10 G.scanned() eq(OneButtonGoldCharDB.plan ~= plan, true, "newer prices: a new plan by itself")
end

-- Opening the Auction House scans old prices, plans and opens the window. Work in progress is left alone.
do
  local scan
  local function ready(old)
    C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED")
    scan = G.scanner(old)
  end
  local function newer() AUCTIONATOR_SAVEDVARS.TimeOfLastBrowseScan = G.clock + 5 OneButtonGoldDB.scans.PvP = G.clock + 5 G.clock = G.clock + 10 end
  local function leave() G.fire("AUCTION_HOUSE_CLOSED") end
  ready(true) G.fire("AUCTION_HOUSE_SHOW") eq(OneButtonGoldFrame:IsShown(), false, "never used: stays closed") G.second() eq(scan.runs, 1, "scans by itself")
  G.second() eq(scan.runs, 1, "once") OneButtonGoldFrame:Show() eq(OneButtonGoldFrame.go.text, "Reading prices for your next plan (10%)...", "says so") eq(OneButtonGoldFrame.go.enabled, false, "waits")
  newer() G.finish() eq(#C.Lines(), 0, "no first plan without a click") eq(OneButtonGoldFrame.go.text, "Make a plan", "offers one") scan.IsAutoscanReady = function() return false end
  OneButtonGoldFrame.go.scripts.OnClick() eq(G.popup.MoneyInputFrame.copper, 0, "asks") G.invest(300000, true) eq(G.popup, nil, "Enter closes it") eq(C.Budget(), 300000, "the amount") eq(#C.Lines(), 1, "planned")
  local made = OneButtonGoldCharDB.plan newer() G.scanned() eq(OneButtonGoldCharDB.plan ~= made, true, "newer prices: planned again") eq(G.popup, nil, "with the same limit, without asking") eq(C.Budget(), 300000, "the same")
  leave() scan.IsAutoscanReady = function() return false end made = OneButtonGoldCharDB.plan G.fire("AUCTION_HOUSE_SHOW") G.second() eq(OneButtonGoldCharDB.plan ~= made, true, "a new visit: a new plan, also at the same prices")
  made = OneButtonGoldCharDB.plan G.second() eq(OneButtonGoldCharDB.plan, made, "once per visit")
  scan.IsAutoscanReady = function() return true end made.bought = true leave()
  local output = C.Lines()[1].output
  G.bag[output], C.Lines()[1].toPost = 1, 1 G.fire("AUCTION_HOUSE_SHOW") G.second() eq(scan.runs, 1, "not before posting")
  G.bag[output], C.Lines()[1].toPost = 0, 0 OneButtonGoldFrame:Hide() G.second() eq(scan.runs, 2, "but after it, also with materials paid in an earlier visit")
  newer() G.finish() eq(OneButtonGoldFrame:IsShown(), true, "opens with the new plan") eq(OneButtonGoldCharDB.plan ~= made, true, "which replaces the paid one")
  made = OneButtonGoldCharDB.plan made.bought = true newer() G.scanned() eq(OneButtonGoldCharDB.plan, made, "but not after a purchase in this visit") made.bought = nil
  leave() C.Lines()[1].left = 0 OneButtonGoldFrame:Hide() made = OneButtonGoldCharDB.plan G.fire("AUCTION_HOUSE_SHOW") eq(OneButtonGoldFrame:IsShown(), true, "all done: offers the next round")
  G.second() newer() G.finish() eq(OneButtonGoldCharDB.plan ~= made, true, "which starts by itself") eq(G.popup, nil, "without asking") eq(C.Budget(), 300000, "with the last limit")
  made = OneButtonGoldCharDB.plan C.AskPlan() eq(G.popup.MoneyInputFrame.copper, 300000, "shows the limit")
  G.popup:Hide() eq(OneButtonGoldCharDB.plan, made, "cancel changes nothing")
  G.progress(0.7) has(text(), "Reading prices for your next plan (70%)") leave() eq(OneButtonGoldFrame.go.text:find("Reading prices"), nil, "leaving stops the wait")
end
-- A second visit with half of the crafts left: a new product joins, and paid materials are not bought again.
do
  C = S.purchase() local old, char = OneButtonGoldCharDB.plan, OneButtonGoldCharDB
  char.mail, G.bag[1], G.bag[2] = {}, 100, 50 C.Lines()[1].left = 50
  G.scan["5"], G.market[5], G.goods[2] = 1000, { { 1000, 50 } }, { id = 5, price = 50, stock = -1 }
  G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") G.scanner(false) G.fire("AUCTION_HOUSE_SHOW") G.second()
  eq(char.plan ~= old, true, "planned again") eq(char.plan.bought, nil, "nothing bought for it yet")
  eq(S.find(5) ~= nil, true, "the new product") local craft = S.find(3) eq(craft ~= nil and craft.left >= 50, true, "the crafts go on")
  for _, s in ipairs(G.ns.Shortages()) do
    for _, i in ipairs(craft.inputs) do if i.id == s.id then eq(s.qty, craft.left * i.qty - G.bag[s.id], "only what is missing") end end
  end
  G.fire("AUCTION_HOUSE_CLOSED")
end
-- Vendor goods left to buy: posting a full load does not change the plan.
do
  S.bought() local char = OneButtonGoldCharDB local plan = char.plan
  local function visit() G.scanner(false) G.fire("AUCTION_HOUSE_SHOW") G.second() local same = char.plan == plan G.fire("AUCTION_HOUSE_CLOSED") return same end
  G.bag[5], S.line().toPost, S.line().left = 0, 0, 50
  eq(visit(), true, "the plan goes on") has(text(), "Buy 50 Item5", "back to the vendor")
  plan.counted = nil eq(visit(), false, "a plan not begun is made again")
  S.bought() char = OneButtonGoldCharDB plan = char.plan G.bag[5], S.line().toPost = 0, 0
  eq(visit(), false, "all bought: a new plan")
  S.bought() char = OneButtonGoldCharDB plan = char.plan G.bag[5], S.line().toPost, S.line().left = 0, 0, 50
  plan.at = G.clock - 90000 eq(visit(), false, "over a day old: a new plan")
end
-- After a reset, nothing is planned until the next visit. That one plans by itself.
do
  C = S.purchase() local char = OneButtonGoldCharDB
  G.fire("AUCTION_HOUSE_CLOSED") C.Reset() local reset = char.plan
  G.second() eq(char.plan, reset, "no plan right after a reset")
  G.scanner(false) G.fire("AUCTION_HOUSE_SHOW") G.second()
  eq(char.plan ~= reset, true, "the next visit plans again") eq(char.plan.at ~= nil, true, "a real plan")
  eq(S.find(3) ~= nil, true, "with crafts")
  G.fire("AUCTION_HOUSE_CLOSED")
end
-- The previous visit's checked plan may not buy before this visit has planned again.
for _, banked in ipairs({ false, true }) do
  C = S.purchase()
  local old = OneButtonGoldCharDB.plan
  G.inbox, OneButtonGoldCharDB.mail[1], G.bag[1] = {}, nil, 100 -- some materials left for this visit
  if banked then S.line().toPost, G.bank[3] = 1, 1 end
  G.scanner(false) G.fire("AUCTION_HOUSE_SHOW")
  text() G.results(1)
  eq(C.NextStep().run == nil, true, "no purchase before planning on arrival: " .. text())
  C.Run() eq(G.started, 1, "no new quote before planning")
  G.second() eq(OneButtonGoldCharDB.plan ~= old, true, "planned on this visit, even with goods in the bank")
  if banked then eq(S.find(3).toPost, 1, "banked goods still to post") end
end
-- Asking for a plan reads old prices first. One click, then the plan follows.
do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") OneButtonGoldFrame:Show() local scan = G.scanner(false)
  local function ask() OneButtonGoldFrame.go.scripts.OnClick() G.invest(300000) end
  G.fire("AUCTION_HOUSE_SHOW") G.second() eq(scan.runs, 0, "new prices: no scan") scan.IsAutoscanReady = function() return true end
  eq(text(), "Make a plan", "one button") ask() eq(scan.runs, 1, "old prices: scans first") eq(#C.Lines(), 0, "no plan on old prices")
  eq(text(), "Reading prices for your next plan (10%)...", "says what for") eq(C.NextStep().about, "Your plan follows by itself", "and what comes")
  scan.IsAutoscanReady = function() return false end G.finish() eq(#C.Lines(), 1, "planned") eq(scan.runs, 1, "one scan")
  G.progress(0.5) eq(C.NextStep().about, "Auctionator is reading all prices", "work left: no word about leaving")
  C.Lines()[1].left = 0 has(C.NextStep().about, "You can leave") C.Lines()[1].toPost = 1 eq(C.NextStep().about:find("leave"), nil, "not with goods to post")
  C.Lines()[1].toPost = 0 G.finish() ask() eq(scan.runs, 1, "new prices: plans at once") eq(#C.Lines(), 1, "planned again")
  C.Lines()[1].left, OneButtonGoldDB.scans.PvP = 0, G.clock - 90000 ask() eq(scan.runs, 2, "over a day old: scans, whatever Auctionator's interval")
  G.finish() C.NewPlan() eq(scan.runs, 2, "a new plan after a failed check: prices are new") scan.IsAutoscanReady = function() return true end
  C.NewPlan() eq(scan.runs, 3, "and scans when they are old")
end
-- A scan stops our own searches, which would spoil it, but not a purchase that waits for the player.
do
  C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan() G.scanner()
  G.fire("AUCTION_HOUSE_SHOW") G.second() has(text(), "Checking") G.progress(0.3) eq(text(), "Reading prices for your next plan (30%)...", "not checking") eq(C.NextStep().run, nil, "waits")
  local said, log = #G.said, #OneButtonGoldCharDB.log G.clock = G.clock + 60 has(text(), "Reading prices") G.finish() has(text(), "Checking") eq(#G.said + #OneButtonGoldCharDB.log, said + log, "a long scan skips no check")
end

do -- goods on hold are looked at again after a scan, without leaving the Auction House
  S.bought() G.scanner(false) G.market[5], G.scan["5"] = { { 20, 500 } }, 20
  S.arrive(5) text() eq(S.line().held ~= nil, true, "on hold below cost")
  G.market[5], G.scan["5"] = { { 1000, 50 } }, 1000
  G.clock = G.clock + 60 G.progress(0.5) G.finish() S.lookUp(5)
  has(text(), "Post 100 Item5 at 1000c")
end

do -- the plan of a visit waits for a cancel to be answered: its goods are neither on sale nor on their way back yet
  S.bought() G.scanner(false) G.bag[5] = 0
  local char = OneButtonGoldCharDB
  local old = char.plan
  char.posted.Item5, G.owned = { id = 5, qty = 100, cost = 5000 }, { { 5, 100, total = 1000, auction = 70 } }
  G.fire("AUCTION_HOUSE_SHOW") C_AuctionHouse.CancelAuction(70)
  G.owned = {} G.second() G.fire("OWNED_AUCTIONS_UPDATED") G.second()
  eq(char.plan, old, "waits for the cancel") eq(text(), "Cancelling 100 Item5...", "and says so")
  G.fire("AUCTION_CANCELED", 70) G.second() G.second()
  eq(char.plan ~= old, true, "then plans") eq(char.returning[5], 100, "with the goods on their way back")
end

do -- goods to post hold up the plan of a visit only when they are in the bags
  for _, where in ipairs({ "bag", "bank" }) do
    S.bought() G.scanner(false) G.bag[5] = 0 G[where][5] = 100
    local plan = OneButtonGoldCharDB.plan
    G.fire("AUCTION_HOUSE_SHOW") G.second()
    G.eq(OneButtonGoldCharDB.plan ~= plan, where == "bank", "planned with goods in the " .. where)
  end
end
