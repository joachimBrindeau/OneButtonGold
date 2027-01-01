-- Exercises planning around scans of the Auction House.
local G, S = ...
local eq, has = G.eq, G.has
local text = S.text
local C

---------------------------------------------------------------- a scan still reads the prices
do
  C = G.start() G.learn() G.meetMerchant() G.fire("AUCTION_HOUSE_SHOW")
  C.Scan()
  C.MakePlan() eq(#C.Lines(), 0, "no plan on old prices") eq(text(), "Reading prices (0 goods)", "says so") eq(C.NextStep().run, nil, "waits")
  G.finish() eq(#C.Lines(), 1, "planned by itself")
  local plan = OneButtonGoldCharDB.plan C.Fresh() eq(OneButtonGoldCharDB.plan, plan, "only when asked")
  C.Scan() has(text(), "Reading prices") C.MakePlan() G.fire("AUCTION_HOUSE_CLOSED")
  eq(text():find("Reading prices"), nil, "a failed scan blocks nothing") C.Fresh() eq(OneButtonGoldCharDB.plan, plan, "and is forgotten")
end

-- Scanning by hand.
do
  C = G.start(true) G.learn()
  C.Scan() eq(G.scans, 0, "not away from the Auction House") OneButtonGoldFrame:Show() G.fire("AUCTION_HOUSE_SHOW")
  C.Scan() C.Scan() eq(G.scans, 1, "once")
  local plan = OneButtonGoldCharDB.plan G.finish()
  eq(OneButtonGoldCharDB.plan ~= plan, true, "the plan follows") plan = OneButtonGoldCharDB.plan
  OneButtonGoldCharDB.scanned = G.clock + 5 G.clock = G.clock + 10 C.Fresh() eq(OneButtonGoldCharDB.plan ~= plan, true, "newer prices: a new plan by itself")
end

-- Opening the Auction House scans old prices, plans and opens the window. Work in progress is left alone.
do
  local function ready(old)
    C = G.start(true) G.learn() G.meetMerchant()
    G.scanner(old)
  end
  local function newer() OneButtonGoldCharDB.scanned = G.clock + 5 G.clock = G.clock + 10 end
  local function leave() G.fire("AUCTION_HOUSE_CLOSED") end
  ready(true) G.fire("AUCTION_HOUSE_SHOW") eq(OneButtonGoldFrame:IsShown(), false, "never used: stays closed") G.second() eq(G.scans, 1, "scans by itself")
  G.second() eq(G.scans, 1, "once") OneButtonGoldFrame:Show() eq(OneButtonGoldFrame.go.text, "Reading prices (0 goods)", "says so") eq(OneButtonGoldFrame.go.enabled, false, "waits")
  newer() G.finish() eq(#C.Lines(), 1, "the first plan needs no click") eq(OneButtonGoldCharDB.plan.counted, nil, "and spends nothing")
  G.askSettings() G.invest(300000) eq(C.Budget(), 300000, "the amount") eq(OneButtonGoldCharDB.plan.budget, 300000, "planned with it")
  local made = OneButtonGoldCharDB.plan newer() C.Fresh() eq(OneButtonGoldCharDB.plan ~= made, true, "newer prices: planned again") eq(G.settings(), nil, "with the same limit, without asking") eq(C.Budget(), 300000, "the same")
  leave() made = OneButtonGoldCharDB.plan G.fire("AUCTION_HOUSE_SHOW") G.second() eq(OneButtonGoldCharDB.plan ~= made, true, "a new visit: a new plan, also at the same prices")
  made = OneButtonGoldCharDB.plan G.second() eq(OneButtonGoldCharDB.plan, made, "once per visit")
  G.lastScan(true) made.bought = true leave()
  local output = C.Lines()[1].output
  G.bag[output], C.Lines()[1].toPost = 1, 1 G.fire("AUCTION_HOUSE_SHOW") G.second() eq(G.scans, 1, "not before posting")
  G.bag[output], C.Lines()[1].toPost = 0, 0 OneButtonGoldFrame:Hide() G.second() eq(G.scans, 2, "but after it, also with materials paid in an earlier visit")
  newer() G.finish() eq(OneButtonGoldFrame:IsShown(), true, "opens with the new plan") eq(OneButtonGoldCharDB.plan ~= made, true, "which replaces the paid one")
  made = OneButtonGoldCharDB.plan made.bought = true newer() C.Fresh() eq(OneButtonGoldCharDB.plan, made, "but not after a purchase in this visit") made.bought = nil
  leave() C.Lines()[1].left = 0 OneButtonGoldFrame:Hide() made = OneButtonGoldCharDB.plan G.fire("AUCTION_HOUSE_SHOW") eq(OneButtonGoldFrame:IsShown(), true, "all done: offers the next round")
  G.second() newer() G.finish() eq(OneButtonGoldCharDB.plan ~= made, true, "which starts by itself") eq(G.settings(), nil, "without asking") eq(C.Budget(), 300000, "with the last limit")
  C.Scan() has(text(), "Reading prices") leave() eq(OneButtonGoldFrame.go.text:find("Reading prices"), nil, "leaving stops the wait")
end
-- A second visit with half of the crafts left: a new product joins, and paid materials are not bought again.
do
  C = S.purchase() local old, char = OneButtonGoldCharDB.plan, OneButtonGoldCharDB
  char.mail, G.bag[1], G.bag[2] = {}, 100, 50 C.Lines()[1].left = 50
  G.scan["5"], G.market[5], G.goods[2] = 1000, { { 1000, 50 } }, { id = 5, price = 50, stock = -1 }
  G.meetMerchant() G.scanner(false) G.fire("AUCTION_HOUSE_SHOW") G.second()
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
  S.bought() char = OneButtonGoldCharDB plan = char.plan G.bag[5], S.line().toPost, S.line().left = 0, 0, 50
  G.gold, OneButtonGoldDB.vendor[5].price = 52, 54 has(text(), "Not enough gold for 1 Item5")
  eq(visit(), false, "the vendor asks more than we have: a new plan")
end
do -- a profile change deferred for old prices still replaces a begun vendor plan on arrival
  C = S.bought()
  local char, old = OneButtonGoldCharDB, OneButtonGoldCharDB.plan
  G.bag[5], S.line().toPost, S.line().left = 0, 0, 50
  G.scanner(true)
  char.scanned = G.clock - G.ns.Sources.OLD - 1
  C.SetProfile("crafter")
  eq(char.plan ~= old, true, "old prices: the plan is cleared all the same") eq(#C.Lines(), 0, "nothing of it is left to do")
  old = char.plan
  G.fire("AUCTION_HOUSE_SHOW") G.second() G.finish()
  eq(char.plan ~= old, true, "the requested refresh takes precedence over continuing the vendor round")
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
-- A new plan reads old prices first, then follows by itself.
do
  C = G.start(true) G.learn() G.meetMerchant() OneButtonGoldFrame:Show() G.scanner(false)
  local function ask() C.NewPlan() end
  G.fire("AUCTION_HOUSE_SHOW") G.second() eq(G.scans, 0, "new prices: no scan") G.lastScan(true)
  S.drop() eq(text(), "Nothing to do now", "says so") C.Run() eq(G.scans, 1, "old prices: scans first") eq(#C.Lines(), 0, "no plan on old prices")
  eq(text(), "Reading prices (0 goods)", "says what for") eq(C.NextStep().about, "Your plan follows by itself", "and what comes")
  G.finish() eq(#C.Lines(), 1, "planned") eq(G.scans, 1, "one scan")
  C.Scan() eq(C.NextStep().about, "All goods on sale", "work left: no word about leaving")
  C.Lines()[1].left = 0 has(C.NextStep().about, "You can leave") C.Lines()[1].toPost = 1 eq(C.NextStep().about:find("leave"), nil, "not with goods to post")
  C.Lines()[1].toPost = 0 G.finish() eq(G.scans, 2, "by hand") ask() eq(G.scans, 2, "new prices: plans at once") eq(#C.Lines(), 1, "planned again")
  C.Lines()[1].left, OneButtonGoldCharDB.scanned, OneButtonGoldCharDB.scan.at = 0, G.clock - 90000, G.clock - 90000 ask() eq(G.scans, 3, "over a day old: scans, always")
  G.finish() C.NewPlan() eq(G.scans, 3, "a new plan after a failed check: prices are new") G.lastScan(true)
  C.NewPlan() eq(G.scans, 4, "and scans when they are old")
end
-- A scan stops our own searches, which would spoil it, but not a purchase that waits for the player.
do
  C = G.start() S.planCraft() G.scanner(false)
  G.fire("AUCTION_HOUSE_SHOW") G.second() has(text(), "(1 of 2)") C.Scan() eq(text(), "Reading prices (0 goods)", "not checking") eq(C.NextStep().run, nil, "waits")
  G.clock = G.clock + 60 has(text(), "Reading prices") G.finish() has(text(), "Checking") eq(S.said("could not check"), false, "a long scan skips no check") eq(S.said("in 60 seconds"), true, "says how long it took")
end

do -- goods on hold are looked at again after a scan, without leaving the Auction House
  S.bought() G.scanner(false) G.market[5], G.scan["5"] = { { 20, 500 } }, 20
  S.arrive(5) text() eq(S.line().held ~= nil, true, "on hold below cost")
  G.market[5], G.scan["5"] = { { 1000, 50 } }, 1000
  G.clock = G.clock + 60 G.ns.Core.Scan() G.finish() S.lookUp(5)
  has(text(), "Post 100 Item5 at 1000c")
end

do -- the plan of a visit waits for a cancel to be answered: its goods are neither on sale nor on their way back yet
  S.bought() G.scanner(false) G.bag[5] = 0
  local char = OneButtonGoldCharDB
  local old = char.plan
  char.posted.Item5, G.owned = { id = 5, qty = 100, cost = 5000, most = 50 }, { { 5, 100, total = 1000, auction = 70 } }
  G.fire("AUCTION_HOUSE_SHOW") C_AuctionHouse.CancelAuction(70)
  G.owned = {} G.second() G.fire("OWNED_AUCTIONS_UPDATED") G.second()
  eq(char.plan, old, "waits for the cancel") eq(text(), "Cancelling 100 Item5...", "and says so")
  G.fire("AUCTION_CANCELED", 70) G.second() G.second()
  eq(char.plan ~= old, true, "then plans") eq(char.returning[5], 100, "with the goods on their way back")
end

do -- which plans a visit keeps
  C = S.materials() OneButtonGoldCharDB.plan.counted = true
  eq(C.GoesOn(), false, "what the Auction House sells needs a new plan at each visit")
  G.bag[1], G.bag[2] = 200, 0 eq(C.GoesOn(), true, "a begun plan that only needs a vendor stays")
  OneButtonGoldCharDB.plan.counted = nil eq(C.GoesOn(), false, "not one that was never begun")
end

do -- newer prices replace a plan by themselves, unless its goods can be posted now
  for _, case in ipairs({ { "in the bags", 100, 0, false }, { "in the bank", 0, 100, true }, { "on hold", 100, 0, true } }) do
    C = S.bought() G.bag[5], G.bank[5] = case[2], case[3]
    if case[1] == "on hold" then S.line().held = 5 end
    local plan = OneButtonGoldCharDB.plan
    OneButtonGoldCharDB.scanned = G.clock + 5 G.clock = G.clock + 10 C.Fresh()
    eq(OneButtonGoldCharDB.plan ~= plan, case[4], "planned again with goods " .. case[1])
  end
end

do -- away from the Auction House a plan with work left is never replaced by itself: the player is told when it matters
  local char
  local function newer(price)
    G.scan["5"] = price or G.scan["5"]
    char.scanned = G.clock + 5 G.clock = G.clock + 10 C.Fresh()
  end
  C = S.flip() G.fire("MERCHANT_CLOSED") char = OneButtonGoldCharDB
  local plan = char.plan
  newer() eq(char.plan, plan, "newer prices keep it, even before it was begun") eq(C.Suggestion(), nil, "the same prices are no news")
  newer(990) eq(C.Suggestion(), nil, "nor is a small change")
  newer(400) eq(char.plan, plan, "a big one keeps it too") has(C.Suggestion(), "Sells for") has(C.Suggestion(), "less now")
  newer(1000) eq(C.Suggestion(), nil, "no reason any more when the price is back")
  newer(400) C.RefreshPlan() eq(char.plan ~= plan, true, "the player asks: a new plan") eq(C.Suggestion(), nil, "which knows the prices")
  plan = char.plan S.line().left = 0 newer() eq(char.plan ~= plan, true, "a plan without work is replaced by itself")

  C = S.flip() G.fire("MERCHANT_CLOSED") char = OneButtonGoldCharDB plan = char.plan
  C.Replan("You learned Item3") eq(char.plan ~= plan, true, "not begun: planned with what was learned")
  plan = char.plan plan.counted = true
  C.Replan("You learned Item3") eq(char.plan, plan, "begun: it stays") eq(C.Suggestion(), "You learned Item3", "and the player is told")
  C.Replan() eq(C.Suggestion(), "You learned Item3", "what is no news does not hide it")
  char.scanned = G.clock - 90000 eq(C.Suggestion(), nil, "not when prices are too old for a new plan")
  char.scanned = G.clock S.line().left = 0 eq(C.Suggestion(), nil, "nor when the next plan follows anyway")
end

do -- prices can be older than the plan, yet newer than those it was made with: the program beside the game tells when they were published
  C = S.flip() G.fire("MERCHANT_CLOSED") local char = OneButtonGoldCharDB
  char.scanned = G.clock - 3600 C.MakePlan() local plan = char.plan
  G.clock = G.clock + 10 G.scan["5"], char.scanned = 400, G.clock - 300 C.Fresh()
  eq(char.plan, plan, "the plan stays") has(C.Suggestion() or "", "less now", "at the new prices")

  C = S.flip() G.fire("MERCHANT_CLOSED") char = OneButtonGoldCharDB
  local trip, waits = G.ns.Time.Trip, true
  G.ns.Time.Trip = function(id) if waits then G.ns.Sources.loading = true end return trip(id) end
  C.MakePlan() G.clock = G.clock + 10 G.scan["5"], char.scanned = 400, G.clock C.Fresh()
  waits = false G.settle(10) eq(C.Planning(), false, "done") eq(S.line().price, 400, "prices that came while it was made count too")
end

do -- a recipe learned unseen, and read while a plan is being made that looked at our recipes before
  C = S.flip() G.fire("MERCHANT_CLOSED") G.learn()
  local char, trip, waits = OneButtonGoldCharDB, G.ns.Time.Trip, true
  G.ns.Time.Trip = function(id) if waits then G.ns.Sources.loading = true end return trip(id) end
  C.MakePlan() eq(C.Planning(), true, "it waits for a way")
  local known, plan = false, G.ns.Planner.Plan
  G.ns.Planner.Plan = function(opps, ...) for _, o in ipairs(opps) do known = known or o.recipe == 78 end return plan(opps, ...) end
  G.learned[78] = true S.open("Leatherworking") G.frameEnds(3) waits = false G.settle(10)
  eq(C.Planning(), false, "done") eq(char.recipes[78] ~= nil, true, "read") eq(known, true, "planned with it") G.learned[78] = nil
end

do -- opening a profession brings the plan up to date, also one that was begun
  local char, plan
  local function begun()
    C = S.flip() G.fire("MERCHANT_CLOSED") G.learn() char = OneButtonGoldCharDB
    plan = char.plan plan.counted = true
  end
  begun() G.learn() eq(char.plan, plan, "nothing changed: it stays")
  C.Replan("You learned Item3") eq(char.plan, plan, "begun: it stays until then")
  G.learn() eq(char.plan ~= plan, true, "opened: a new plan with what was learned") eq(char.plan.news, nil, "which knows it")

  begun() G.learned[78] = true G.learn() eq(char.plan ~= plan, true, "learned while the addon did not see it")
  G.learned[78] = nil

  begun() S.open("Leatherworking") G.frameEnds() C.Replan("You learned Item3")
  G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds() eq(char.plan, plan, "the list comes again while it is open: not an opening")
  G.closeProfession() S.open("Leatherworking") G.frameEnds() eq(char.plan ~= plan, true, "the next opening is") G.closeProfession()

  begun() C.Replan("You learned Item3") G.ns.Craft.Busy = function() return true end
  G.learn() eq(char.plan, plan, "never during a craft") eq(char.plan.news, "You learned Item3", "the news waits")

  begun() C.Replan("You learned Item3") char.scanned = G.clock - 90000
  G.learn() eq(char.plan, plan, "nor with prices that are too old")

  C = G.start(true) G.learn() eq(OneButtonGoldCharDB.plan, nil, "never used: no plan by itself")
end

do -- goods to post hold up the plan of a visit only when they are in the bags
  for _, where in ipairs({ "bag", "bank" }) do
    S.bought() G.scanner(false) G.bag[5] = 0 G[where][5] = 100
    local plan = OneButtonGoldCharDB.plan
    G.fire("AUCTION_HOUSE_SHOW") G.second()
    G.eq(OneButtonGoldCharDB.plan ~= plan, where == "bank", "planned with goods in the " .. where)
  end
end

do -- the scan of another addon asks for page after page: ours waits until it is done, and never replaces its results
  local theirs = { { itemKey = { itemID = 99 }, minPrice = 1, totalQuantity = 1 } }
  local WAITS = "Waiting for another addon to finish..."
  local function page(more, first) -- one answer to the other addon
    G.found, G.more = theirs, more
    if first then G.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") else G.fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", theirs) end
    G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
  end
  local function second(n) G.clock = G.clock + (n or 1) G.second() end
  for _, first in ipairs({ true, false }) do -- it starts before our scan, or during it
    C = G.start() G.learn() G.fire("AUCTION_HOUSE_SHOW")
    if not first then C.Scan() second(5) end
    local ours = first and 0 or 1
    C_AuctionHouse.SendBrowseQuery({}) if first then C.Scan() end
    eq(G.scans, ours, "it goes first") eq(text(), WAITS, "says so") eq(C.NextStep().run, nil, "nothing to click")
    page(true, true)
    for _ = 1, 8 do second(8) C_AuctionHouse.RequestMoreBrowseResults() second() page(true) eq(text(), WAITS, "for as long as it takes") end
    page(false) eq(G.scans, ours, "it may still use what it read") second()
    eq(G.scans, ours + 1, "then ours") has(text(), "Reading prices") second(1) G.finish()
    eq(OneButtonGoldCharDB.scan.ended, "done", "complete") eq(OneButtonGoldCharDB.scan.lost, 0, "nothing got lost") eq(OneButtonGoldCharDB.scan.took <= 7, true, "the wait is no work")
    eq(OneButtonGoldDB.prices["PvP Horde"][99], nil, "its results are not ours")
  end
  C = G.start() G.learn() G.fire("AUCTION_HOUSE_SHOW") C_AuctionHouse.SendBrowseQuery({}) C.Scan()
  page(true, true) second(9) eq(text(), WAITS, "the player looks at the first page") second() eq(G.scans, 1, "but does not hold us up for ever")
  C = G.start() G.learn() G.fire("AUCTION_HOUSE_SHOW") C.Scan() local late = G.wanted C_AuctionHouse.SendBrowseQuery({})
  G.answer() second() eq(text(), WAITS, "a late answer to ours does not end it") eq(#late > 0, true, "it had rows")
  C = G.start() G.learn() G.fire("AUCTION_HOUSE_SHOW") C_AuctionHouse.ReplicateItems() C.Scan() eq(text(), WAITS, "a copy of the whole house")
  G.fire("REPLICATE_ITEM_LIST_UPDATE") second() eq(G.scans, 1, "done")
  C = G.start() G.learn() G.fire("AUCTION_HOUSE_SHOW") C_AuctionHouse.SendBrowseQuery({}) G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") C.Scan()
  eq(G.scans, 1, "leaving ends it")
end

do -- an in-flight purchase comes before posting and scanning
  C = S.quoted()
  local asked = #G.searches
  local product = S.line()
  G.bag[product.output], product.toPost = 1, 1 -- a finished item becomes available while the quote is open
  C.Scan()
  eq(#G.searches, asked, "a scan must not start a posting lookup over the quote")
  eq(G.scans, 0, "the browse request waits too")
  has(text(), "Confirm 200 Item1")
  C.Run()
  eq(G.confirmed, 1, "the quote can still be confirmed")
  G.fire("COMMODITY_PURCHASE_SUCCEEDED")
  G.second()
  has(S.checking(), "Checking Item" .. product.output)
  eq(G.scans, 0, "posting still comes before the scan")
  G.results(product.output)
  C.Run()
  G.second()
  eq(G.scans, 1, "the scan resumes after posting")
end

do -- browse requests must not wake Blizzard's deposit check while a manual sell draft is visible
  C = G.start() G.learn() G.fire("AUCTION_HOUSE_SHOW")
  local sell = AuctionHouseFrame.CommoditiesSellFrame
  local item = { id = 5 }
  AuctionHouseFrame:Show() sell:Show() sell.itemLocation = item
  C.Scan()
  eq(G.scans, 0, "no browse request while preparing a sale")
  has(text(), "Waiting for the Sell form")
  sell.itemLocation = nil G.second()
  eq(G.scans, 1, "an empty Sell form does not hold up the scan")
  sell.itemLocation = item
  G.answer(nil, true)
  eq(G.pages, 0, "no page request while preparing a sale")
  G.clock = G.clock + G.ns.ANSWER * 4 G.second()
  eq(G.pages, 0, "the ticker waits too")
  eq(sell:GetItem(), item, "the player keeps the selected item")
  sell:Hide() G.second()
  eq(G.pages, 1, "leaving the form resumes the next page, not a new scan")
  G.finish()
  eq(OneButtonGoldCharDB.scan.ended, "done", "the scan still completes")
  eq(OneButtonGoldCharDB.scan.lost, 0, "waiting did not lose a request")
end

do -- at the Auction House, goods in the bags are posted before anything else
  local function goods() C = S.bought() G.scanner(false) G.market[5], G.scan["5"] = { { 1000, 50 } }, 1000 S.arrive(5) end
  goods() has(text(), "Post 100 Item5") local asked = G.scans C.Scan() S.lookUp(5)
  has(text(), "Post 100 Item5", "also when a scan was asked for") for _ = 1, 30 do G.clock = G.clock + 1 G.second() end
  eq(G.scans, asked, "which waits") S.lookUp(5) C.Run() G.add(5, -100) eq(#G.posted, 1, "posted") G.clock = G.clock + 1 G.second()
  eq(G.scans, asked + 1, "then it reads the prices") has(text(), "Reading prices") G.finish() eq(OneButtonGoldCharDB.scan.ended, "done", "all of them")
  goods() C_AuctionHouse.SendBrowseQuery({}) C.Scan() S.lookUp(5) has(text(), "Post 100 Item5", "also while another addon searches")
  goods() G.ns.Sources.UnreadProfession = function() return "Alchemy" end has(text(), "Post 100 Item5", "also before a profession is opened")
  G.bag[5] = 0 has(text(), "Open Alchemy", "which comes next")
  goods() G.ns.at.mail, G.inbox = true, { { "Auction House", "Auction successful: Item5", 100 } } has(text(), "Post 100 Item5", "whatever other window did not tell that it closed")
end

---------------------------------------------------------------- the program beside the game brings the prices of the hour
do
  local said, raised, file, loads = {}, { true }, nil, 0
  local function start(installed)
    said, raised, file, loads = {}, { true }, nil, 0
    C = G.start(nil, function()
      C_Log = { LogMessage = function(text) if not text:find("^OBGPAD") then said[#said + 1] = text end end }
      PlaySoundFile = function(path) return raised[tonumber(path:match("Link(%d+)\\ready.wav$"))] or false, 1 end
      StopSound = function() end
      C_AddOns.DoesAddOnExist = function(name) return installed and name:find("^OneButtonGoldLink%d+$") ~= nil end
      C_AddOns.LoadAddOn = function() loads, OneButtonGoldAnswer = loads + 1, file end
    end)
    G.learn()
    return (said[1] or ""):match("^OBG (%S+) 1 hello$")
  end
  local function prices() return OneButtonGoldDB.prices["PvP Horde"] end
  local function answer(n, a) file, raised[n] = a, true G.second() end

  start() G.second() eq(#said, 0, "without its slots nothing is told") eq(loads, 0, "nor loaded")

  local session = start(true)
  eq(#said, 1, "hello, and the question waits") G.second() eq(loads, 0, "a sound file of an older session tells nothing")
  raised[1] = false G.second() eq(said[2], ("OBG %s 1 prices PvP Horde"):format(session), "it heard us: now we ask, and tell which slot is next") eq(loads, 0, "nothing to load yet")
  local char, at = OneButtonGoldCharDB, G.clock - 10
  G.ns.Listed = function(id) return id == 7 and 3 or 0 end
  answer(1, { session = "older", kind = "prices", market = "PvP Horde", at = at, prices = { [5] = { 1, 9 } } })
  eq(loads, 1, "loaded on its sound") eq(char.scanned, 900, "an answer for another session is dropped")
  eq(said[#said], ("OBG %s 2 hello"):format(session), "the program started again: hello, with the slot that is next")
  raised[2] = true G.second() eq(#said, 3, "its sound files are all back, so we wait") eq(loads, 1, "and load nothing") raised[2] = false G.second()
  eq(said[#said], ("OBG %s 2 prices PvP Horde"):format(session), "and ask again once it heard us")
  answer(2, { session = session, kind = "prices", market = "PvE Alliance", at = at, prices = { [5] = { 1, 9 } } }) eq(char.scanned, 900, "and one for another market")
  answer(3, { session = session, kind = "prices", market = "PvP Horde", at = 800, prices = { [5] = { 1, 9 } } }) eq(char.scanned, 900, "and one older than our scan")
  prices()[6] = { now = 40, day = prices()[5] and prices()[5].day or 0, listed = 1, lows = {} }
  answer(4, { session = session, kind = "prices", market = "PvP Horde", at = at, prices = { [5] = { 700, 50 }, [7] = { 90, 3 } } })
  eq(loads, 4, "each slot once") eq(char.scanned, at, "prices as of the hour they were published")
  eq(prices()[5].now, 700, "the price") eq(prices()[5].listed, 50, "and how many are listed") eq(prices()[5].gone, nil, "on sale")
  eq(prices()[7], nil, "only we sell it: no market") eq(prices()[6].gone, true, "what the list leaves out is gone")
  G.second() eq(loads, 4, "the next slot waits for its sound")
  G.fire("PLAYER_LOGOUT") eq(said[#said], ("OBG %s 5 bye"):format(session), "so that the sounds are back for the next start")
end
