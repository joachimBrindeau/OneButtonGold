-- Exercises the lifecycle of the active plan.
local G, S = ...
local eq, has = G.eq, G.has
local phase, text, line, said, why = S.phase, S.text, S.line, S.said, S.why
local plan, flip, bought, materials, find = S.plan, S.flip, S.bought, S.materials, S.find
local awaited, craftAndFlip = S.awaited, S.two
local C

do -- The sale list and the intermediate recipes use the same ready recipes.
  C = flip()
  local read, calls = G.ns.Sources.Recipes, 0
  G.ns.Sources.Recipes = function() calls = calls + 1 return read() end
  C.MakePlan()
  eq(calls, 1, "one recipe catalogue per planning attempt")
end

-- A long plan is made over many frames: the game goes on, and nothing changes until it is done.
do
  local function slow() C = flip() G.learn() G.lag = 6 return OneButtonGoldCharDB.plan end
  local function finish() local n = 0 while C.Planning() do n = n + 1 assert(n < 5000, "never ends") G.frameEnds() end return n end
  local old = slow() C.MakePlan() eq(OneButtonGoldCharDB.plan, old, "not in the frame of the click") eq(C.Planning(), true, "says so") eq(C.NextStep().run, nil, "waits")
  eq(finish() > 1, true, "over many frames") eq(OneButtonGoldCharDB.plan ~= old, true, "then the plan") eq(#C.Lines(), 1, "the same as at once")
  slow() C.MakePlan() G.frameEnds() C.MakePlan() finish() local plan = OneButtonGoldCharDB.plan for _ = 1, 500 do G.frameEnds() end eq(OneButtonGoldCharDB.plan, plan, "asked twice: only the last one counts") G.lag = 0
end

do -- While it is made, the button tells what the planner looks at.
  C = S.two() G.lag = 6 C.MakePlan()
  local seen = {}
  for _ = 1, 5000 do if not C.Planning() then break end seen[#seen + 1] = text() G.frameEnds() end
  has(table.concat(seen, "\n"), "Comparing 3 products...") eq(C.Planning(), false, "done") G.lag = 0
end

do -- a paid vendor stack can arrive between two frames of planning
  C = flip() G.slow = true C.Run() G.fire("MERCHANT_CLOSED")
  local read, atHand = false, G.ns.PlanAtHand
  G.ns.PlanAtHand = function(id)
    if id == 5 and coroutine.running() then read = true end
    return atHand(id)
  end
  G.lag = 6 C.MakePlan()
  for _ = 1, 50 do if read then break end G.frameEnds() end
  eq(read and C.Planning(), true, "the plan read the bags but is still being made")
  G.add(5, 20) G.gold = G.gold - 10000 G.fire("PLAYER_MONEY")
  eq(OneButtonGoldCharDB.paid[5], 50, "the late stack was paid for")
  for _ = 1, 500 do if not C.Planning() then break end G.frameEnds() end
  eq(C.Planning(), false, "the new plan finishes")
  C = G.login()
  eq(OneButtonGoldCharDB.paid[5], 50, "the paid cost survives planning and reload")
  eq(OneButtonGoldCharDB.plan.budget, C.Budget(), "the restart counts the gold still on hand")
  eq(find(5).left, 80, "the new plan does not buy the stack again")
  eq(find(5).toPost, 20, "the new plan still posts the stack")
end

do -- Closing a window during logout can refresh before its saved variables are written.
  for _, planning in ipairs({ false, true }) do
    C = S.two(true) G.fire("MERCHANT_CLOSED") OneButtonGoldFrame:Show()
    local char, old = OneButtonGoldCharDB, OneButtonGoldCharDB.plan
    char.paid[5], G.bag[5], S.find(5).toPost = 50, 1, 1
    if planning then G.lag = 6 C.MakePlan() eq(C.Planning(), true, "the replacement is still being made") end
    local slots, counts = C_Container.GetContainerNumSlots, C_Item.GetItemCount
    C_Container.GetContainerNumSlots, C_Item.GetItemCount = function() return 0 end, function() return 0 end
    G.gold, G.professions = 0, {}
    char.scanned, G.clock = G.clock + 1, G.clock + 2 -- the refresh sees newer prices
    G.fire("BANKFRAME_CLOSED")
    for _ = 1, 500 do if not C.Planning() then break end G.frameEnds() end
    eq(char.plan, old, "an unavailable backpack cannot replace the saved plan")
    eq(char.paid[5], 50, "its goods keep the price we paid")
    C_Container.GetContainerNumSlots, C_Item.GetItemCount = slots, counts
  end
end

do -- if goods keep arriving, finish the Auction House visit without replacing the old plan
  C = flip() G.fire("MERCHANT_CLOSED") C.Skip(line())
  local old = OneButtonGoldCharDB.plan
  G.scanner(true)
  G.lag = 6 G.fire("AUCTION_HOUSE_SHOW") G.second() G.fire("OWNED_AUCTIONS_UPDATED") G.second()
  eq(G.scans, 1, "the visit asks for a scan")
  G.finish() eq(C.Planning(), true, "the scan starts the plan")
  for frame = 1, 200 do
    if not C.Planning() then break end
    if frame % 2 == 0 then G.add(5, 1) end
    G.frameEnds()
  end
  eq(C.Planning(), false, "it stops even when goods keep arriving")
  eq(OneButtonGoldCharDB.plan, old, "does not adopt a stale plan")
  eq(C.arrived, nil, "the arrival is done")
  eq(said("Your bags kept changing"), true, "it says why")
  local messages = #G.said
  for _ = 1, 10 do G.second() end
  eq(#G.said, messages, "the visit does not keep retrying")
  eq(C.Planning(), false, "no new automatic attempt")
  eq(text(), "Nothing to do now", "the player can ask again") eq(C.NextStep().run, C.NewPlan, "the button can be clicked")
end

---------------------------------------------------------------- making the plan
C = craftAndFlip()
local items, note = phase("vendor") local auctions, paid = phase("ah")
eq(#items, 2, "a material and a flip") eq(note, 100 * 50 + 100 * 50 + 200 * 100 .. "c", "what all of it costs") eq(#auctions, 1, "the other material") eq(paid, note, "in one section") eq(phase("buy")[3].id, auctions[1].id, "the Auction House last") eq(phase("craft")[1].qty, 100, "to craft") eq(phase("craft")[1].line, find(3), "and can be skipped")
OneButtonGoldCharDB.mail[1], find(5).toPost = 200, 8
eq(phase("ah"), nil, "awaited goods are not bought") eq(#phase("vendor"), 2, "the rest is") eq(phase("collect")[1].qty, 200, "to collect") eq(phase("post")[1].qty, 8, "to post")
eq(phase("collect")[1].use, "craft", "collected for a craft")
do -- Each section of a step names where it happens, and says which first column it has.
  local label, lead = {}, {}
  for _, p in ipairs(C.Phases()) do label[p.key], lead[p.key] = p.label, p.lead end
  eq(label.collect, "Collect from mailbox", "as Get from bank") eq(label.post, "Post at Auction House", "where it is done")
  eq(lead.collect, "use", "what it is collected for") eq(lead.buy, "seller", "who sells it") eq(lead.post, nil, "goods to post need no such column")
end
C.Skip(C.Lines()[2]) eq(#C.Lines(), 1, "one skipped") eq(find(5) ~= nil, true, "the right one") C.MakePlan() eq(#C.Lines(), 2, "back in the next plan")

C = flip() C.SetLimit(5000000) eq(C.Budget(), 1000000, "never more than we own") C.SetLimit(nil) eq(C.Budget(), 500000, "half by default")
do -- most of a small purse where only skill counts, without a jump as it grows
  C = flip()
  local function budget(money, mode) G.gold, OneButtonGoldCharDB.mode = money, mode return C.Budget() end
  eq(budget(3000, "earner"), 1500, "half of a small purse too") eq(budget(3000, "leveler"), 2700, "most of it")
  eq(budget(15000, "leveler"), 10000, "up to a gold") eq(budget(20000, "leveler"), 10000, "then half") eq(budget(50000, "leveler"), 25000, "of a larger one")
  C.SetLimit(1000) eq(budget(3000, "leveler"), 1000, "never above the limit of the player")
end
do -- nothing to do, and the gold of sales is on its way
  C = flip() S.drop() local char = OneButtonGoldCharDB
  char.plan = { lines = {}, at = G.clock }
  char.sold = { { key = "a", name = "Item3", left = 2, due = G.clock + 600, unit = 1000 }, { key = "b", name = "Item3", left = 1, due = G.clock + 60, unit = 1000 } }
  G.gold = 2851 eq(text():find("Waiting for"), nil, "not when we carry more than that")
  G.gold = 2850 has(text(), "from your sales") local at = date("*t", G.clock + 60)
  has(C.NextStep().about, ("%02d:%02d"):format(at.hour, at.min)) eq(C.NextStep().run, C.NewPlan, "the player can still ask for a plan")
  for _, k in ipairs(char.sold) do k.due = G.clock end eq(text():find("Waiting for"), nil, "nor once it has come")
  C = G.start(true) S.drop() OneButtonGoldFrame:Show() G.frameEnds(3)
  local old = { lines = {}, at = G.clock, scanned = G.clock } OneButtonGoldCharDB.plan, OneButtonGoldCharDB.scanned = old, G.clock
  G.openMail() G.closeMail() G.frameEnds(3) eq(OneButtonGoldCharDB.plan ~= old, true, "leaving the mailbox makes the new plan")
end
do -- The 52c ask beats the vendor's 50c price, but its proceeds do not.
  C = flip()
  G.scan["5"] = 52
  C.MakePlan()
  eq(find(5), nil, "a resale that loses after the auction cut is not planned")
  eq(phase("vendor"), nil, "nothing to buy for a losing resale")
end
C = flip() S.drop() G.bag[5] = 1000 C.MakePlan() eq(#C.Lines(), 0, "enough of it to sell") G.bound[5] = true C.MakePlan() eq(#C.Lines(), 1, "what is soulbound is no stock")
C = materials() eq(C.InUse(), true, "paid materials to use") line().left = 0 eq(C.InUse(), nil, "all of them used")
C = flip() G.ns.Sources.Opportunities = function() error("broken") end pcall(C.MakePlan) eq(C.Planning(), false, "an error does not leave it planning for ever")
do -- gold at work: what we can still find, at what it cost
  C = flip() local char = OneButtonGoldCharDB
  char.paid = { [2] = 100 } G.bag[2] = 10 char.mail = { [2] = 5 } char.returning = { [6] = 1 } char.posted = { Item6 = { id = 6, qty = 1, cost = 100, most = 100 } }
  eq(G.ns.AtWork(), 1600, "bags, mail and cancelled auctions, also when a new plan forgot what we paid for them")
  char.listed = { [5] = 4 } char.posted.Item5, char.posted.Item4 = { id = 5, qty = 8, cost = 4000, most = 500 }, { id = 4, qty = 9, cost = 90000, most = 10000 }
  eq(G.ns.AtWork(), 3600, "running auctions at their saved cost, by name, and no record without an auction")
  C.SetLimit(10000) eq(C.Budget(), 6400, "what is left of the limit")
  C.SetLimit(3000) eq(C.Budget(), 0, "never below zero") C.SetLimit(nil) eq(C.Budget(), 500000, "no limit: goods at work do not count")
  C.SetLimit(3000) char.plan = { lines = {}, at = G.clock } has(text(), "Collect your returned goods", "collecting comes first")
  char.returning, char.mail = {}, {} has(text(), "All your gold is at work", "nothing to do") eq(C.NextStep().run, nil, "waits")
  G.login(true) eq(OneButtonGoldCharDB.limit, 3000, "a limit stays")
end
C = bought() C.MakePlan() eq(line().left, 0, "enough of these") eq(line().toPost, 100, "goods kept")
C = flip() G.slow = true C.Run() G.add(5, 20) C.MakePlan() eq(#C.Lines(), 1, "one line") eq(line().left, 80, "the rest") eq(line().toPost, 20, "goods kept")
G.scan = {} C.MakePlan() eq(line().left, 0, "no longer worth buying") eq(line().profit, 0, "no profit promised") eq(line().toPost, 20, "but still to post")

C = materials() -- goods waiting to be posted are not materials
local mine = { output = 1, left = 0, toPost = 200, inputs = {}, unitCost = 1, usual = 100 }
table.insert(C.Lines(), mine) G.bag[1] = 200 C.MakePlan() eq(OneButtonGoldCharDB.plan.spend, 20000, "buys its own")
G.fire("AUCTION_HOUSE_CLOSED") S.open("Leatherworking") eq(C.NextStep().run, nil, "not crafted away")
G.bag[1] = 0 eq(phase("ah")[1].qty, 200, "goods sold by hand do not raise the need")

C = G.login() eq(#C.Lines(), 2, "the plan survives a reload") eq(G.ns.Planner.Product(OneButtonGoldCharDB.recipes[77]), 3, "recipes too")
OneButtonGoldCharDB.mail[1], OneButtonGoldDB.sales["PvP Horde"].a, OneButtonGoldDB.never.b, OneButtonGoldDB.single[4] = 5, 1, 1, 1 G.login()
awaited(5, "awaited mail too") eq(OneButtonGoldDB.vendor[2].price, 50, "vendors too")
eq(OneButtonGoldDB.sales["PvP Horde"].a and OneButtonGoldDB.never.b and OneButtonGoldDB.single[4], 1, "all that was learned")

-- Just after the game starts, items are not loaded: wait for them instead of blaming the prices.
flip() G.bind = nil C = G.login() local old = OneButtonGoldCharDB.plan C.MakePlan() eq(OneButtonGoldCharDB.plan, old, "keeps the plan while loading") eq(text(), "Loading your items...", "says so") eq(C.NextStep().run, nil, "waits")
G.retry() G.bind = 0 G.retry() eq(not C.Planning(), true, "done") eq(OneButtonGoldCharDB.plan ~= old, true, "plans by itself once loaded") eq(#C.Lines(), 1, "with the goods")
flip() G.learn() G.bind = nil C = G.login() C.MakePlan() for _ = 1, 21 do G.retry() end eq(#C.Lines(), 0, "gives up") eq(why("still loading"), true, "asks to try again")
eq(why("Learning prices"), false, "does not blame the prices")
do -- our own search of QuestieDB can take longer than all these looks, and always ends
  flip() G.bind = nil C = G.login() local before, busy = OneButtonGoldCharDB.plan, true
  G.ns.QuestieBusy = function() return busy end
  C.MakePlan() for _ = 1, 60 do G.retry() end
  eq(OneButtonGoldCharDB.plan, before, "does not give up while it runs") eq(text(), "Loading your items...", "and says so")
  busy, G.bind = false, 0 G.retry() eq(#C.Lines(), 1, "plans once it is done")
  -- An item that never comes takes all looks. A search that begins after that is still waited for, or its plan would guess the way.
  flip() G.bind = nil C = G.login() busy = false
  local trip, ready, guessed, gaveUp = G.ns.Time.Trip, false, false, {}
  OneButtonGoldCharDB.plan, OneButtonGoldDB.vendor[6] = nil, { price = 50, stock = -1, who = "Trader Bob" } G.scan["6"] = 1000
  local info = C_Item.GetItemInfo
  C_Item.GetItemInfo = function(id) if id == 6 then return unpack({ [11] = 25, [14] = 0 }, 1, 14) end return info(id) end
  G.ns.QuestieBusy = function() return busy end
  G.ns.Time.Trip = function(id)
    if not ready then busy, G.ns.Sources.loading, G.ns.Sources.awaited = true, true, "names" end
    guessed = not ready
    return trip(id)
  end
  EventRegistry:RegisterCallback("OneButtonGold.GaveUp", function(_, what) gaveUp[#gaveUp + 1] = what end, gaveUp)
  C.MakePlan() for _ = 1, 40 do G.retry() end
  eq(table.concat(gaveUp, ", "), "item 5", "only the item is given up") eq(C.Planning(), true, "the plan waits for the search")
  ready, busy = true, false G.retry() eq(C.Planning(), false, "then it is made") eq(guessed, false, "with the real way")
end
-- An empty plan gives its main reason and one next move, never more.
do
  local function reason(part, move) eq(S.planned(), 0, part) eq(#OneButtonGoldCharDB.plan.why, 2, "two rows") eq(why(part), true, part) eq(why(move), true, move) end
  G.start() reason("Nothing to make or resell yet", "visit a vendor")
  flip() G.scan = {} reason("Not in the last scan 1 of 1", "later scan")
  flip() G.scan["5"] = 51 reason("Not enough profit 1 of 1", "later scan") eq(why("Learning prices"), false, "enough days")
  flip() G.days = 1 reason("Learning prices: day 1 of 5", "Visit the Auction House once a day")
  flip() G.days = G.ns.Planner.MIN_DAYS G.scan["5"] = 51 reason("Not enough profit 1 of 1", "later scan") -- the last day of learning is over
  flip() G.learn() G.scan = { ["3"] = 1 } reason("Not enough profit 1 of 2", "later scan") -- as many are not in the scan
  flip() G.learn() OneButtonGoldDB.vendor[4] = OneButtonGoldDB.vendor[5] G.scan = { ["3"] = 1, ["4"] = 1, ["5"] = 1000 }
  local price = G.ns.Sources.Price
  G.ns.Sources.Price = function(id) local sale = price(id) if sale and id == 5 then sale.days = 1 end return sale end
  reason("Not enough profit 2 of 3", "later scan") -- one that is still learning is not the main reason
end
for _, paid in ipairs({ true, false }) do -- only a craft with paid materials is reported when a new plan drops it
  C = S.bench() G.bag[1], G.bag[2], OneButtonGoldCharDB.paid = 10, 0, { [1] = paid and 100 or nil }
  G.scan["3"] = 1 C.MakePlan() eq(S.entry("changed") ~= nil, paid, paid and "paid" or "never paid")
end
for _, at in ipairs({ -90000, false }) do -- scanned over a day ago, or never
  C = flip() G.learn() G.fire("MERCHANT_CLOSED") C.Lines()[1].left = 0 OneButtonGoldCharDB.scanned = at or nil
  local plan = OneButtonGoldCharDB.plan eq(text(), "Go to the Auction House to plan", "no plan on old prices")
  C.Fresh() C.Replan() eq(OneButtonGoldCharDB.plan, plan, "nor by itself")
end

-- The next plan follows by itself when all is done, and what the player skipped does not come back at once.
do
  C = G.start(true) G.learn() OneButtonGoldFrame:Show() G.fire("MERCHANT_SHOW") eq(#C.Lines(), 0, "nothing seen yet")
  G.fire("MERCHANT_CLOSED") eq(#C.Lines(), 1, "the first plan needs no click")
  local plan = OneButtonGoldCharDB.plan G.meetMerchant() eq(OneButtonGoldCharDB.plan, plan, "one that has work stays")
  line().left = 0 G.fire("PLAYER_MONEY") eq(OneButtonGoldCharDB.plan ~= plan, true, "done: the next one") eq(line().left > 0, true, "with work")
  C.Skip(line()) eq(#C.Lines(), 0, "skipped") G.fire("PLAYER_MONEY") C.Fresh() eq(#C.Lines(), 0, "for this time")
  C.MakePlan() C.Skip(line(), true) eq(#C.Lines(), 0, "never") C.Never("r77") eq(#C.Lines(), 1, "allowed again: planned at once")
  OneButtonGoldCharDB.scanned = G.clock - 90000 plan = OneButtonGoldCharDB.plan line().left = 0 G.fire("PLAYER_MONEY") eq(OneButtonGoldCharDB.plan, plan, "never on old prices")
  -- A craft with paid materials that a new plan drops is told.
  C = G.start() S.planCraft()
  OneButtonGoldCharDB.paid[1], G.bag[1] = 100, 10 eq(phase("keep"), nil, "the plan uses them") G.scan["3"] = 1 C.MakePlan() -- its price fell
  eq(phase("changes")[1].id, 3, "a craft with paid materials is told") eq(phase("keep")[1].id, 1, "and what is left of it")
  S.drop() G.scan["3"] = 1000 C.MakePlan() G.bag[2] = 5 G.scan["3"] = 1 C.MakePlan() eq(phase("changes")[1].why, "Waits for a better price", "with the reason")
end

-- What a material may cost at most, newer prices than the plan, and products never suggested.
do
  materials() G.bag[1] = 0 eq(phase("ah")[1].limit, 110, "with our limit")
  C = flip() eq(OneButtonGoldCharDB.plan.why, nil, "nothing to explain") eq(OneButtonGoldCharDB.plan.today, nil, "a craft is in the plan or it is not: none is listed beside it") eq(C.Stale(), false, "planned after the scan")
  OneButtonGoldCharDB.scanned = G.clock + 5 G.clock = G.clock + 10 eq(C.Stale(), true, "scanned after the plan") C.MakePlan() eq(C.Stale(), false, "planned again")
  C.Skip(line(), true) eq(S.planned(), 0, "never") local p = C.Phases() eq(p[#p].key, "never", "listed") eq(p[#p].items[1].id, 5, "the product")
  C.Never(p[#p].items[1].never) eq(phase("never"), nil, "allowed again") eq(S.planned(), 1, "and planned")
  C = G.start() G.learn() C.Never("r77", true) p = C.Phases() eq(p[#p].items[1].id, 3, "a recipe shows what it makes") C.Never("r12345", true) p = C.Phases() eq(#p[#p].items, 1, "not one of another character")
  -- Each says what it is: a product we make, a recipe to learn, goods sold as they are, a bag, or a delivery, whose key is longer.
  OneButtonGoldCharDB.lessons[91] = { gives = { { key = "i4", qty = 1 } } }
  G.ns.Exchanges.Add({ id = "v9:c1=5::", by = { vendor = { 1 }, item = 9 }, takes = { { { key = "c1", qty = 5 } } }, gives = { { key = "i9", qty = 1 } } })
  for _, key in ipairs({ "r91", "v5", "b6", "v9:c1=5::" }) do OneButtonGoldDB.never[key] = true end
  p = C.Phases() -- a delivery refused for ever must not break the list
  local what = {} for _, i in ipairs(p[#p].items) do what[i.never] = tostring(i.refused) .. " " .. tostring(i.id) end
  eq(what["v9:c1=5::"], "delivery 9", "a delivery, by what it brings") eq(what.r77, "craft 3", "a product of a recipe we know")
  eq(what.r91, "recipe 4", "a recipe to learn, by what it makes") eq(what.v5, "sale 5", "goods") eq(what.b6, "bag 6", "a bag")
  eq(p[#p].lead, "refused", "the section says what each line is")
  for _, key in ipairs({ "r91", "v5", "b6", "v9:c1=5::" }) do OneButtonGoldDB.never[key] = nil end OneButtonGoldCharDB.lessons[91] = nil
end

-- What the plan costs and gains follows every change to it.
do
  local function total() text() local p = OneButtonGoldCharDB.plan return p.spend, p.profit end
  local function two()
    C = G.start() G.scan = { ["5"] = 1000, ["6"] = 1000 } G.market[5], G.market[6] = { { 1000, 50 } }, { { 1000, 50 } }
    G.goods = { { id = 5, price = 50, stock = -1 }, { id = 6, price = 50, stock = -1 } } plan()
    return total()
  end
  local spend, profit = two() C.Skip(C.Lines()[1]) local s, p = total() eq(s, spend / 2, "skipped: half the cost") eq(p, profit / 2, "and half the gain")
  two() G.goods[1].stock = 0 G.fire("MERCHANT_UPDATE") s, p = total() eq(s, spend / 2, "sold out: half the cost") eq(p, profit / 2, "and half the gain")
  -- A new scan while the plan is in progress: the same plan, at the new prices, once.
  two() C.Run() G.fire("MERCHANT_CLOSED") local plan, lines = OneButtonGoldCharDB.plan, #C.Lines()
  G.clock = G.clock + 10 OneButtonGoldCharDB.scanned = G.clock - 5 G.scan["5"], G.scan["6"] = 500, 500 C.Fresh()
  s, p = total() eq(OneButtonGoldCharDB.plan, plan, "the same plan") eq(#C.Lines(), lines, "the same products") eq(s, spend, "the same cost") eq(p < profit, true, "a smaller gain")
  local before = p G.scan["5"] = 400 C.Fresh() p = select(2, total()) eq(p, before, "once per scan")
end

do -- A later scan can find a loss on the copies we have not bought yet.
  C = bought()
  local plan, l = OneButtonGoldCharDB.plan, find(5)
  G.bag[5], l.toPost, l.left = 50, 50, 50 -- half of this round was bought
  local function scan(price)
    G.clock, G.scan["5"] = G.clock + 10, price
    OneButtonGoldCharDB.scanned = G.clock - 5
    C.Fresh()
    eq(OneButtonGoldCharDB.plan, plan, "the started plan stays")
  end
  scan(54)
  eq(#G.ns.ToBuy(), 1, "the known vendor price still makes a gain after the cut")
  scan(52)
  eq(#G.ns.ToBuy(), 0, "do not buy more when only the gross ask beats the vendor price")
  local gold, qty = G.gold, l.toPost
  G.meetMerchant()
  eq(G.gold, gold, "no automatic purchase of the losing resale")
  eq(phase("post")[1].qty, qty, "already bought goods still wait to post")
end

do -- goods skipped this time are posted with the next plan, those never wanted are not
  for _, forever in ipairs({ false, true }) do
    local core = S.bought() core.Skip(S.line(), forever) eq(#core.Lines(), 0, "off this plan")
    core.MakePlan() local l = S.find(5)
    eq(l and l.toPost, not forever and 100 or nil, forever and "never" or "back in the next plan")
  end
end

do -- what we paid for materials that are used up does not make the next ones dearer
  C = G.start() G.learn() G.meetMerchant()
  OneButtonGoldCharDB.paid[1] = 150 C.MakePlan() eq(find(3).unitCost, 250, "none left: today's price")
  OneButtonGoldCharDB.paid[1], G.bag[1] = 150, 10 C.MakePlan() eq(find(3).unitCost > 250, true, "some left: what they cost")
end

do -- gold at work, before the game has loaded a name: the record has the ID
  local name = C_Item.GetItemNameByID
  S.bought() OneButtonGoldCharDB.listed[5], OneButtonGoldCharDB.posted.Item5 = 10, { id = 5, qty = 10, cost = 700, most = 70 } C_Item.GetItemNameByID = function(id) if id ~= 5 then return name(id) end end
  eq(G.ns.AtWork(), 5700, "auctions count at their saved cost while their name still loads") C_Item.GetItemNameByID = name
end

do -- goods we have are no free stock for buying more of the same
  local core = S.bought() core.Skip(S.line(), true) core.Never("v5") G.bag[5] = 60 core.MakePlan()
  local l = S.find(5) eq(l.left, 40, "allowed again: 40 more") eq(l.spend, 2000, "all of them to pay")
end

do -- skipped goods come back as many as there still are
  for _, where in ipairs({ "bag", "bank" }) do -- and are no free materials for more of the same
    local core = S.bought() core.Skip(S.line()) G.bag[5] = 0 G[where][5] = 100
    eq(G.ns.Incoming(5), 0, "skipped goods are no materials, in the " .. where) eq(#G.ns.LeftOver(), 0, "nor left over")
    core.MakePlan() local l = S.find(5) eq(l.left > 0 and l.spend == 0, false, "nothing to buy that the plan calls free")
  end
  local core = S.bought() core.Skip(S.line()) G.bag[5] = 30 core.MakePlan() eq(S.find(5).toPost, 30, "the others were sold by hand")
  core = S.bought() core.Skip(S.line()) G.bag[5] = 0 core.MakePlan() local l = S.find(5) eq(l and l.toPost or 0, 0, "all sold by hand")
  for _, have in ipairs({ 120, 50 }) do -- all of them, or some sold by hand
    core = S.bought() core.Skip(S.line()) OneButtonGoldCharDB.posted.Item5 = { id = 5, qty = 20, cost = 1000, most = 50 }
    G.inbox = { { kind = "expired", id = 5, n = 20 } } G.fire("MAIL_SHOW") core.Run() G.deliver() G.closeMail()
    eq(S.find(5).toPost, 20, "others came back by mail") G.bag[5] = have core.MakePlan() eq(S.find(5).toPost, have, "all we have, counted once")
  end
end

-- A bag has neither a recipe nor a stop, and so does a delivery for goods to resell: they have nothing to do with each other.
do
  C = S.bought()
  local char = OneButtonGoldCharDB
  char.deliveryOwner = { line = "v9" }
  C.SkipItem({ learn = { slots = 4, item = 5, total = 20 } })
  eq(char.deliveryEnd, nil, "skipping a bag leaves the delivery of a resale alone") eq(char.deliveryOwner.line, "v9", "and its owner")
end

do -- what keeps us from buying
  C = S.bought()
  local ns, char = G.ns, OneButtonGoldCharDB
  G.gold, char.limit = 1000, nil
  eq(C.Short(9, 1, 1000), nil, "the last copper may go") eq(C.Short(9, 1, 1001), "gold", "not in the purse")
  char.limit = ns.AtWork() + 500
  eq(C.Short(9, 1, 500), nil, "up to the ceiling") eq(C.Short(9, 1, 501), "cap", "over the ceiling")
  char.paid[9], G.bag[9] = 100, 2
  char.limit = ns.AtWork() + 500
  eq(C.Short(9, 1, 300), "cap", "a dearer one also raises what those we have count for")
end

do -- how many we can buy
  C = S.bought()
  local ns, char = G.ns, OneButtonGoldCharDB
  local function can(n, why, text, ...)
    local got, stop = C.Affordable(9, ...)
    eq(got, n, text) eq(stop, why, text .. ": what stops the next one")
  end
  G.gold, char.limit = 1000, nil
  can(5, nil, "all of them", 5, 150) can(6, "gold", "what the purse holds", 10, 150) can(0, "gold", "not even one", 10, 1001)
  can(3, "gold", "on top of the order", 10, 200, 3, 300) can(0, nil, "none asked", 0, 150) can(8, "gold", "a part of a copper each", 10, 112.5)
  char.limit = ns.AtWork() + 500
  can(5, "cap", "up to the ceiling", 10, 100) can(0, "cap", "no room for one", 10, 501) can(0, "gold", "the purse comes first", 10, 1001)
  char.paid[9], G.bag[9] = 100, 2
  char.limit = ns.AtWork() + 500
  can(2, "cap", "a dearer one also raises what those we have count for", 10, 150)
  for unit = 10, 400, 13 do -- the same answer as asking for each number
    local n, stop = C.Affordable(9, 20, unit, 2, 2 * unit)
    if n > 0 then eq(C.Short(9, 2 + n, (2 + n) * unit), nil, "these fit at " .. unit) end
    eq(n < 20 and C.Short(9, 3 + n, (3 + n) * unit) or nil, stop, "one more does not at " .. unit)
  end
end

do -- goods to post can have the key of the resale that a delivery is for
  C = S.bought()
  local ns, char = G.ns, OneButtonGoldCharDB
  local live = { key = "v9", output = 9, left = 2, toPost = 0, exchange = {} }
  char.plan.lines = { ns.GoodsLine(9, 1, 50), live }
  char.deliveryOwner, char.deliveryEnd = { line = "v9" }, nil
  eq(ns.Deliveries.SkipItem().line, live, "the line that still needs the delivery is skipped")
  ns.Deliveries.Adopted()
  eq(char.deliveryOwner.line, "v9", "and keeps it")
  live.left = 0
  ns.Deliveries.Adopted()
  eq(char.deliveryOwner, nil, "goods to post need none")
end

do -- a plan and a round of quests want the same gold
  local seen
  -- small: what a round for the gold the plan leaves earns. big: one that costs all but one copper.
  local function share(small, big)
    C = flip() seen = {}
    local D, usual = G.ns.Deliveries, C.Budget()
    D.Round = function(_, _, _, _, gold)
      seen[#seen + 1] = gold
      local gain = gold == usual and big or small
      return gain and { steps = {}, buys = {}, gain = gain, cost = gold == usual and usual - 1 or 1, seconds = 0 }
    end
    local set
    D.Set = function(chain, owner) set = owner.round eq(chain.gain, owner.round, "the plan shows what it earns") end
    C.MakePlan()
    return set, OneButtonGoldCharDB.plan, usual
  end
  local set, plan, usual = share(nil, nil)
  eq(set, nil, "no round") eq(plan.budget, usual, "the plan has all the gold")
  local alone = plan.spend
  set, plan = share(nil, 1e9)
  eq(set, 1e9, "a round that earns more goes first")
  eq(plan.budget, 1, "the plan gets the rest")
  eq(plan.spend <= plan.budget, true, "and spends no more")
  set, plan = share(5, 6)
  eq(set, 5, "else the round takes what the plan leaves") eq(plan.spend, alone, "and the plan stays")
  eq(seen[2], usual - alone, "which is what it does not spend")
  C = flip()
  local asked
  G.ns.Deliveries.Round = function() asked = true end
  C.SetProfile("leveler")
  eq(asked, nil, "not for a profile that only wants skill")
  C.SetProfile("earner")
  eq(asked, true, "but for one that wants gold")
end
