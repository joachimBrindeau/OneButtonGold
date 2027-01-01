-- Exercises what the player is told to do with paid goods the plan does not use.
local G = ...
local eq = G.eq

do -- Mail and vendor selection can ask for the rank of each item many times per visit.
  G.start()
  local ns = G.ns
  local recipe = { key = "r77", output = 3, recipe = 77, yield = 1 }
  local inputs = { { id = 2, qty = 1 }, { id = 4, qty = 1 }, { id = 1, qty = 2 } }
  local line = ns.Planner.NewLine(recipe, inputs, 100, { price = 1000 })
  ns.Planner.Grow(line, 10)
  ns.char.plan, G.bag[1], G.stack = ns.Planner.NewPlan({ line }), 10, 10
  local free, reads = ns.Free, 0
  ns.Free = function(id) reads = reads + 1 return free(id) end
  eq(ns.Rank(1, 10), 1.5, "the first craft is halfway stocked")
  eq(reads, 1, "unrelated inputs do not read our stock again")
  G.bag[1] = 0
  eq(ns.Rank(1, 10), 1, "the next call sees the change without a bag event")
end

do
  local C = G.start()
  local ns = G.ns
  local line = ns.Planner.NewLine({ key = "v5", output = 5, yield = 1 }, { { id = 5, qty = 1, unit = 100 } }, 100, { price = 500 })
  ns.Planner.Grow(line, 1)
  ns.char.plan = ns.Planner.NewPlan({ line })
  G.has(C.NextStep().text, "No current vendor price for Item5")
end

-- Item1, paid 100 each. w: price in the scan, usual (when it differs), sells (what a vendor pays), and where it is.
local function advice(w)
  G.start() G.learn()
  local char = OneButtonGoldCharDB
  char.paid[1], G.bag[1], G.sells = 100, w.bags or 10, w.sells or 0
  G.bound[1], char.mail[1] = w.bound, w.mail
  if w.unused then char.plan = G.ns.Planner.NewPlan() char.plan.unused = { [1] = w.unused } end
  if w.tool then char.recipes[77].tools = { "Item1" } end
  G.ns.Sources.Price = function() return w.price and { now = w.price, median = w.usual or w.price } or nil end
  local left = G.ns.LeftOver()
  eq(#left, 1, "left over") eq(left[1].id, 1, "this one")
  return left[1].advice, left[1].act, left[1].kept
end

eq(advice({ price = 1000, sells = 20 }), "Your next plan posts it, +850c each", "after the cut and what it cost")
eq(advice({ price = 100, sells = 20 }), "Waits for a better price", "the cut makes it a loss")
eq(advice({ price = 20, sells = 25 }), "Sell for 25c each", "who pays more")
eq(advice({ sells = 25 }), "No price known now", "not sold for little when it may bring more")
eq(advice({ price = 1000, sells = 25, bound = true }), "Soulbound, use it or sell it to a vendor", "the player may wear it")
eq(advice({ price = 1000, bound = true }), "Soulbound, use it or drop it", "and worth nothing")
eq(advice({ price = 1000, tool = true }), "A tool to craft with", "needed again")
eq(advice({ price = 20, sells = 25, unused = "Waits for a better price" }), "Waits for a better price", "its craft waits") eq(advice({ price = 1000, unused = "Waits for a better price" }), "Your next plan posts it, +850c each", "a gain now is better than waiting")
eq(advice({ price = 1000, unused = "Selling it brings more" }), "Your next plan posts it, +850c each", "more than its craft")
eq(advice({ price = 1000, bags = 0, mail = 5 }), "Collect it at a mailbox", "still in the mail")

-- Which step deals with it.
local function act(w) return (select(2, advice(w))) end
eq(act({ price = 1000 }), "post", "sells for more than it cost") eq(act({ price = 20, sells = 25 }), "vendor", "he pays more") eq(act({ price = 1000, bags = 0, mail = 5 }), "collect", "first")
eq(act({ price = 20, usual = 500, sells = 25 }), nil, "only cheap today: no vendor") eq(act({ price = 100, sells = 20 }), nil, "never at a loss") eq(act({ price = 1000, tool = true }), nil, "a tool stays") eq(act({ price = 20, sells = 25, bound = true }), nil, "nor what is worn")

-- What it is kept for, which the window tells in a column of its own.
local function kept(w) return (select(3, advice(w))) end
eq(kept({ price = 1000 }), "sale", "the next plan posts it") eq(kept({ price = 100, sells = 20 }), "sale", "waits for its price") eq(kept({ sells = 25 }), "sale", "until a price is known")
eq(kept({ price = 20, sells = 25, unused = "Waits for a better price" }), "craft", "its craft waits") eq(kept({ price = 1000, unused = "Waits for a better price" }), "sale", "sold instead")
eq(kept({ price = 1000, tool = true }), "tool", "to craft with") eq(kept({ price = 1000, sells = 25, bound = true }), "own", "only the player can use it")

-- The button does it. Item5 is no material: we only know it from a vendor.
local function setup(price, sells)
  G.start() G.learn()
  local char, db = OneButtonGoldCharDB, OneButtonGoldDB
  char.paid[5], G.bag[5], G.sells, G.scan["5"] = 100, 10, sells, price
  db.vendor[5] = { price = 100, stock = 0, who = "Vendor", at = G.clock } -- sold out, so no plan buys more
  G.market[5] = { { price, 50 } }
  return G.ns.Core, char, db
end
local function line() for _, l in ipairs(G.ns.Lines()) do if l.output == 5 then return l end end end
local function left() for _, i in ipairs(G.ns.LeftOver()) do if i.id == 5 then return i end end end

local C = setup(1000, 25)
C.MakePlan() eq(line().toPost, 10, "a new plan posts them") eq(line().unitCost, 100, "with their cost as the floor") eq(left(), nil, "no longer left over")
eq(G.ns.Free(5), 0, "no materials of this plan") eq(G.ns.Spare(5), 10, "but of the next") C.MakePlan() eq(line().toPost, 10, "not twice")
G.fire("AUCTION_HOUSE_SHOW") G.second() G.finish() G.ns.Core.NextStep() G.results(5) G.has(C.NextStep().text, "Post 10 Item5") C.Run() eq(G.posted[1] ~= nil, true, "one click")
local db C, _, db = setup(1000, 25) db.never.v5 = true C.MakePlan() eq(line(), nil, "never suggested") eq(left().act, nil, "stays")
C, _, db = setup(1000, 25) db.vendor[5] = nil C.MakePlan() eq(line(), nil, "maybe bought by the player for himself")
C = setup(1000, 25) C.MakePlan() C.Skip(line()) eq(line(), nil, "skipped this time") C.MakePlan() eq(line().toPost, 10, "back with the next plan")

local char C, char = setup(20, 25) C.MakePlan() eq(line(), nil, "not posted for less than a vendor pays")
G.goods = {} G.fire("MERCHANT_SHOW") eq(#G.vendored, 0, "never by itself")
G.has(C.NextStep().text, "Sell 10 Item5 to this vendor, 250c") eq(C.NextStep().phase, "sell")
do
  local listed = {}
  for _, p in ipairs(C.Phases()) do listed[p.key] = p.items end
  eq(listed.sell[1].id, 5, "an action of its own") eq(listed.keep, nil, "not to keep")
end
 local gold, before = G.gold, char.earned or 0
local step = C.NextStep() C.Run() eq(#G.vendored, 1, "one click") eq(G.gold - gold, 250, "paid") eq(char.earned - before, -750, "an honest loss") eq(left(), nil, "gone")
G.fire("MERCHANT_CLOSED") G.bag[5] = 10 step.run() eq(#G.vendored, 1, "never used away from a vendor")

do -- a vendor who pays nothing is no place to sell
  C = setup(0, 0) C.MakePlan() G.goods = {} G.fire("MERCHANT_SHOW")
  eq(left().act, nil, "nothing to do with it") eq(G.ns.Merchant.SellStep(), nil, "no sale for nothing")
  G.sells = 25 G.has(G.ns.Merchant.SellStep().text, "Sell 10 Item5 to this vendor, 250c", "offered once he pays for it")
  G.fire("MERCHANT_CLOSED")
end

-- The sale counts once the goods leave the bags, however fast the player clicks.
do
  local function counted() local t = char.totals[5] return t and t.sold or 0 end
  C, char = setup(20, 25) G.goods = {} G.fire("MERCHANT_SHOW")
  local use, info, locked = C_Container.UseContainerItem, C_Container.GetContainerItemInfo, {}
  C_Container.UseContainerItem = function(_, s) locked[s] = true end -- the answer comes later
  C_Container.GetContainerItemInfo = function(b, s) if b == 0 and (s == 5 or s == 6) then return { itemID = 5, stackCount = 5, isLocked = locked[s] } end end
  for _ = 1, 2 do G.has(C.NextStep().text, "Sell 5 Item5 to this vendor") C.Run() end
  C_Container.UseContainerItem, C_Container.GetContainerItemInfo = use, info
  G.add(5, -5) eq(counted(), 5, "the first stack") G.add(5, -5) eq(counted(), 10, "and the second") eq(char.earned, -750, "what both lost")
  G.add(5, 10) G.add(5, -10) eq(counted(), 10, "nothing more was sold")

  C, char = setup(20, 25) G.goods = {} G.fire("MERCHANT_SHOW")
  C_Container.UseContainerItem = function() end C.Run() -- refused
  G.fire("MERCHANT_CLOSED") G.clock = G.clock + 60 G.bank[5] = 10 G.add(5, -10)
  eq(counted(), 0, "put in the bank long after a refused sale") eq(char.earned, nil, "no loss")

  local function refusedOnce()
    C, char = setup(20, 25) G.goods = {} G.fire("MERCHANT_SHOW")
    local sell = C_Container.UseContainerItem
    C_Container.UseContainerItem = function() end C.Run() C_Container.UseContainerItem = sell
  end
  refusedOnce() G.fire("MERCHANT_CLOSED") G.fire("MAIL_SHOW") G.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.MailInfo)
  G.fire("MERCHANT_SHOW") C.Run() eq(counted(), 10, "a mailbox in between forgets the refused one, not the next")
  refusedOnce() C.Run() G.add(5, 10) G.add(5, -10) eq(counted(), 10, "the same stack again is one sale")

  C, char = setup(20, 25) G.goods = {} G.fire("MERCHANT_SHOW")
  C_Container.UseContainerItem = function() G.bag[5] = 0 end C.Run() -- the game tells of the bags a little later
  C.MakePlan() eq(char.paid[5], nil, "a new plan forgets the cost of goods that are gone")
  G.fire("BAG_UPDATE_DELAYED") eq(counted(), 10, "still counted") eq(char.earned, -750, "at what they cost")

  for _, replan in ipairs({ false, true }) do -- the player buys back what we sold
    C, char = setup(20, 25) G.goods = {} G.fire("MERCHANT_SHOW") C.Run() eq(char.earned, -750, "sold")
    if replan then C.MakePlan() end
    G.buyback = { { 5, 10 } } BuybackItem(1) eq(char.earned, -750, "not before the goods are back")
    G.add(5, 10) eq(char.earned, 0, "no loss any more") eq(char.totals[5], nil, "nor a sale") eq(char.paid[5], 100, "the cost is known again")
    for _, e in ipairs(char.log) do eq(e.kind == "vendored", false, "not in the log") end
    C.Run() eq(counted(), 10, "sold again: once") eq(char.earned, -750, "one loss")
  end
  C, char = setup(20, 25) G.goods = {} G.fire("MERCHANT_SHOW") C.Run()
  G.buyback = { { 5, 4 } } BuybackItem(1) G.add(5, 4) eq(counted(), 10, "a stack the player sold himself is not ours")
  G.buyback = { { 5, 10 } } BuybackItem(1) G.clock = G.clock + 60 G.add(5, 10) eq(counted(), 10, "refused: later goods are others")

  C, char = setup(20, 25) G.goods, char.own[5] = {}, 4 G.fire("MERCHANT_SHOW") C.Run() -- four of them the player bought for himself
  eq(counted(), 6, "only ours count") eq(char.own[5], nil, "his are gone too") G.buyback = { { 5, 10 } } BuybackItem(1) G.add(5, 10)
  eq(char.own[5], 4, "his are his again") eq(char.totals[5], nil, "ours too") eq(char.earned, 0, "no loss")
  for _, e in ipairs(char.log) do eq(e.kind == "vendored", false, "neither in the log") end

  for _, together in ipairs({ false, true }) do -- two stacks bought back before the first arrives
    C, char = setup(20, 25) G.goods = {} G.fire("MERCHANT_SHOW") C.Run() G.add(5, 10) C.Run() eq(counted(), 20, "two sales")
    G.buyback = { { 5, 10 }, { 5, 10 } } BuybackItem(2) BuybackItem(1)
    if together then G.add(5, 20) else G.add(5, 10) eq(counted(), 10, "the first") G.add(5, 10) end
    eq(char.totals[5], nil, "both are back") eq(char.earned, 0, "no loss")
  end
end

-- Two of three are soulbound: those are left over, and the one that can be sold waits to be posted.
C, char = setup(20, 25) G.bag[5], G.bound[5], G.goods = 3, 2, {}
char.plan = G.ns.Planner.NewPlan({ G.ns.GoodsLine(5, 1, 100) })
G.fire("MERCHANT_SHOW") eq(left().qty, 2, "the soulbound ones") eq(C.NextStep().text:find("^Sell "), nil, "goods to post are not sold to a vendor")
G.bag[5] = 4 line().toPost = 0 G.has(C.NextStep().text, "Sell 2 Item5 to this vendor") -- nothing waits any more
do -- a small stack behind one that is too large to sell
  local info = C_Container.GetContainerItemInfo
  G.bag[5], line().toPost = 25, 20
  C_Container.GetContainerItemInfo = function(bag, slot)
    local n = bag == 0 and ({ 20, 5 })[slot]
    return n and { itemID = 5, stackCount = n } or nil
  end
  G.has(C.NextStep().text, "Sell 5 Item5 to this vendor", "the one that is left over as a whole")
  C_Container.GetContainerItemInfo, G.bag[5], line().toPost = info, 4, 0
end

-- A recipe that starts to pay uses what was going to be posted.
G.start() G.learn() G.meetMerchant() C = G.ns.Core
G.bag[1], G.bag[2], OneButtonGoldCharDB.paid[1], G.scan["1"], G.scan["3"] = 20, 10, 10, 100, 1
C.MakePlan() eq(G.ns.Line(1) and G.ns.Line(1).toPost, 20, "its craft does not pay: posted")
G.scan["3"] = 1000 C.MakePlan() eq(G.ns.Line(1), nil, "used again") eq(G.ns.Line(3).left >= 10, true, "for the craft") eq(G.ns.Free(1), 20, "as materials")

-- Drawing leftovers uses a single live bag walk, not one walk per paid item.
do
  G.start()
  local ns, scans = G.ns, 0
  local slot = C_Container.GetContainerItemInfo
  C_Container.GetContainerItemInfo = function(...) scans = scans + 1 return slot(...) end
  for id = 1, 4 do
    ns.char.paid[id], G.bag[id], ns.db.vendor[id] = 100, 10, { price = 100 }
  end
  ns.Sources.Price = function() return { now = 1000, median = 1000 } end
  G.bound[2], G.locked[4] = true, true
  local rows = ns.LeftOver()
  eq(scans, C_Container.GetContainerNumSlots(0), "one live bag walk for four leftovers")
  eq(rows[1].act, "post", "a free stack is eligible")
  eq(rows[2].act, nil, "a bound stack is not eligible")
  eq(rows[4].act, "post", "a locked stack still counts, but cannot be selected for posting")
  G.bound[1], G.bound[2] = true, false -- no bag update needed
  rows = ns.LeftOver()
  eq(rows[1].act, nil, "the latest binding is observed")
  eq(rows[2].act, "post", "no persistent slot cache")

  -- A mail-only list neither appraises goods already owned nor includes unplanned personal mail.
  local info = C_Item.GetItemInfo
  C_Item.GetItemInfo = function() error("no selling advice when collecting mail") end
  ns.char.mail = { [1] = 5, [3] = 8, [5] = 9, [6] = 4, [7] = 3 }
  ns.char.paid[5], ns.char.paid[6] = 100, 100
  ns.db.vendor[6], ns.db.vendor[7] = { price = 100 }, { price = 100 }
  G.bag[3], G.bank[1], G.bag[1] = nil, 1, nil
  scans = 0
  local collect = ns.ToCollect()
  eq(scans, 0, "mail collection does not scan bag slots for leftovers")
  eq(#collect, 2, "only paid goods we can use and own nowhere else")
  eq(collect[1].id, 3, "leftovers remain sorted")
  eq(collect[1].qty, 8, "the actual mail quantity") eq(collect[1].use, "left", "left over, not for a craft")
  eq(collect[2].id, 6, "the other mail-only item")
  G.bag[3] = 1
  eq(#ns.ToCollect(), 1, "a newly bagged stack counts immediately")
  C_Item.GetItemInfo = info
end

do -- what a vendor pays is not known while the item loads
  G.start() G.learn()
  OneButtonGoldCharDB.paid[1], G.bag[1] = 100, 10
  G.ns.Sources.Price = function() return { now = 1000, median = 1000 } end
  G.ns.Sources.VendorPays = function() end
  local left = G.ns.LeftOver()[1]
  eq(left.advice, G.ns.LOADING, "says so") eq(left.act, nil, "and waits") eq(left.kept, nil, "nobody knows what for yet")
end
