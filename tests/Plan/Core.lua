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
  local old = slow() C.MakePlan() eq(OneButtonGoldCharDB.plan, old, "not in the frame of the click") eq(text(), "Making your plan...", "says so") eq(C.NextStep().run, nil, "waits")
  eq(finish() > 1, true, "over many frames") eq(OneButtonGoldCharDB.plan ~= old, true, "then the plan") eq(#C.Lines(), 1, "the same as at once")
  slow() C.MakePlan() G.frameEnds() C.Reset() for _ = 1, 500 do G.frameEnds() end eq(#C.Lines(), 0, "a reset stops it") eq(C.Planning(), false, "for good")
  slow() C.MakePlan() G.frameEnds() C.MakePlan() finish() local plan = OneButtonGoldCharDB.plan for _ = 1, 500 do G.frameEnds() end eq(OneButtonGoldCharDB.plan, plan, "asked twice: only the last one counts") G.lag = 0
end

do -- a paid vendor stack can arrive between two frames of planning
  C = flip() G.slow = true C.Run() G.fire("MERCHANT_CLOSED")
  local read, owned = false, G.ns.Owned
  G.ns.Owned = function(id)
    if id == 5 and coroutine.running() then read = true end
    return owned(id)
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
  eq(text(), "Make a plan", "the player can ask again") eq(C.NextStep().run, C.AskPlan, "the button can be clicked")
end

---------------------------------------------------------------- making the plan
C = craftAndFlip()
local items, note = phase("vendor") local auctions, paid = phase("ah")
eq(#items, 2, "a material and a flip") eq(note, 100 * 50 + 100 * 50 .. "c", "what the vendor costs") eq(#auctions, 1, "the other material") eq(paid, 200 * 100 .. "c", "what the Auction House costs") eq(phase("craft")[1].qty, 100, "to craft") eq(phase("craft")[1].line, find(3), "and can be skipped")
OneButtonGoldCharDB.mail[1], find(5).toPost = 200, 8
eq(phase("ah"), nil, "awaited goods are not bought") eq(#phase("vendor"), 2, "the rest is") eq(phase("collect")[1].qty, 200, "to collect") eq(phase("post")[1].qty, 8, "to post")
C.Skip(C.Lines()[2]) eq(#C.Lines(), 1, "one skipped") eq(find(5) ~= nil, true, "the right one") C.MakePlan() eq(#C.Lines(), 2, "back in the next plan")

C = flip() C.SetLimit(5000000) eq(C.Budget(), 1000000, "never more than we own") C.SetLimit(nil) eq(C.Budget(), 500000, "half by default")
C = flip() C.Reset() G.bag[5] = 1000 C.MakePlan() eq(#C.Lines(), 0, "enough of it to sell") G.bound[5] = true C.MakePlan() eq(#C.Lines(), 1, "what is soulbound is no stock")
C = materials() eq(C.InUse(), true, "paid materials to use") line().left = 0 eq(C.InUse(), nil, "all of them used")
C = flip() G.ns.Sources.Opportunities = function() error("broken") end pcall(C.MakePlan) eq(C.Planning(), false, "an error does not leave it planning for ever")
do -- gold at work: what we can still find, at what it cost
  C = flip() local char = OneButtonGoldCharDB
  char.paid = { [2] = 100 } G.bag[2] = 10 char.mail = { [2] = 5 } char.returning = { [6] = 1 } char.posted = { Item6 = { qty = 1, cost = 100 } }
  eq(G.ns.AtWork(), 1600, "bags, mail and cancelled auctions, also when a new plan forgot what we paid for them")
  char.listed = { [5] = 4 } char.posted.Item5, char.posted.Item4 = { qty = 8, cost = 4000 }, { qty = 9, cost = 90000 }
  eq(G.ns.AtWork(), 3600, "running auctions at their saved cost, by name, and no record without an auction")
  C.SetLimit(10000) eq(C.Budget(), 6400, "what is left of the limit")
  C.SetLimit(3000) eq(C.Budget(), 0, "never below zero") C.SetLimit(nil) eq(C.Budget(), 500000, "no limit: goods at work do not count")
  C.SetLimit(3000) char.plan = { lines = {}, at = G.clock } has(text(), "Collect your returned goods", "collecting comes first")
  char.returning, char.mail = {}, {} has(text(), "All your gold is at work", "nothing to do") eq(C.NextStep().run, nil, "waits")
  char.budget = 14200 G.login(true) eq(OneButtonGoldCharDB.budget, nil, "an amount from before is cleared") eq(OneButtonGoldCharDB.limit, 3000, "a limit stays")
end
C = bought() C.MakePlan() eq(line().left, 0, "enough of these") eq(line().toPost, 100, "goods kept")
C = flip() G.slow = true C.Run() G.add(5, 20) C.MakePlan() eq(#C.Lines(), 1, "one line") eq(line().left, 80, "the rest") eq(line().toPost, 20, "goods kept")
G.scan = {} C.MakePlan() eq(line().left, 0, "no longer worth buying") eq(line().profit, 0, "no profit promised") eq(line().toPost, 20, "but still to post")

C = materials() -- goods waiting to be posted are not materials
local mine = { kind = "vendor", output = 1, left = 0, toPost = 200, inputs = {}, unitCost = 1, usual = 100 }
table.insert(C.Lines(), mine) G.bag[1] = 200 C.MakePlan() eq(OneButtonGoldCharDB.plan.spend, 20000, "buys its own")
G.fire("AUCTION_HOUSE_CLOSED") G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") eq(C.NextStep().run, nil, "not crafted away")
G.bag[1] = 0 eq(phase("ah")[1].qty, 200, "goods sold by hand do not raise the need")

C = G.login() eq(#C.Lines(), 2, "the plan survives a reload") eq(OneButtonGoldCharDB.recipes[77].output, 3, "recipes too")
OneButtonGoldCharDB.mail[1], OneButtonGoldDB.sales["PvP Horde"].a, OneButtonGoldDB.never.b, OneButtonGoldDB.single[4] = 5, 1, 1, 1 G.login()
awaited(5, "awaited mail too") eq(OneButtonGoldDB.vendor[2].price, 50, "vendors too")
eq(OneButtonGoldDB.sales["PvP Horde"].a and OneButtonGoldDB.never.b and OneButtonGoldDB.single[4], 1, "all that was learned")

-- Just after the game starts, items are not loaded: wait for them instead of blaming the prices.
C = flip() local old = OneButtonGoldCharDB.plan G.bind = nil C.MakePlan() eq(OneButtonGoldCharDB.plan, old, "keeps the plan while loading") eq(text(), "Making your plan...", "says so") eq(C.NextStep().run, nil, "waits")
G.retry() G.bind = 0 G.retry() eq(text() ~= "Making your plan...", true, "done") eq(OneButtonGoldCharDB.plan ~= old, true, "plans by itself once loaded") eq(#C.Lines(), 1, "with the goods")
C = flip() G.learn() G.bind = nil C.MakePlan() for _ = 1, 21 do G.retry() end eq(#C.Lines(), 0, "gives up") eq(why("still loading"), true, "asks to try again")
eq(why("Learning prices"), false, "does not blame the prices")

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
  C.AskPlan() eq(said("too old"), false, "opens, to reset it") G.invest() eq(G.popup ~= nil, true, "but makes no plan") eq(said("too old"), true, "says why") eq(OneButtonGoldCharDB.plan, plan, "the plan stays")
  G.third() eq(#C.Lines(), 0, "dropped, also with old prices") C.AskPlan() eq(G.popup, nil, "nothing to drop: asks for no amount")
end

-- The popup for a plan also drops it, but never goods that are paid for.
do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan() OneButtonGoldFrame:Show()
  local function click() C.AskPlan() G.third() end
  click() eq(#C.Lines(), 0, "dropped") eq(G.popup, nil, "and closed") C.AskPlan() eq(G.popup.info.DisplayButton3(), false, "nothing to drop") G.popup:Hide() eq(text(), "Make a plan", "ready for another")
  OneButtonGoldCharDB.scanned = G.clock + 5 G.clock = G.clock + 10 C.Fresh() eq(#C.Lines(), 0, "stays dropped with newer prices")
  C.MakePlan() local l = C.Lines()[1] l.toPost = 2 C.Reset() eq(#C.Lines(), 1, "goods to post stay") eq(C.Lines()[1].left, 0, "nothing more to make") eq(C.Lines()[1].unitCost, l.unitCost, "with their cost")
  -- Paid materials are of no use without their plan, so then a click asks first.
  C.MakePlan() OneButtonGoldCharDB.paid[1], G.bag[1] = 100, 10 local plan = OneButtonGoldCharDB.plan
  eq(phase("left"), nil, "the plan uses them")
  click() eq(OneButtonGoldCharDB.plan, plan, "asks first") eq(G.confirm ~= nil, true, "in the game's own popup")
  G.confirm() eq(OneButtonGoldCharDB.plan ~= plan, true, "dropped once confirmed")
  eq(phase("left")[1].id, 1, "then listed as left over") eq(phase("left")[1].qty, 10, "all of them") eq(phase("left")[1].why, "Not in this plan", "and why")
  G.confirm = nil C.MakePlan() G.bag[1] = 0 click() eq(G.confirm, nil, "all used: nothing to ask")
  C.MakePlan() OneButtonGoldCharDB.paid[1], G.bag[1] = 100, 10 G.scan["3"] = 1 C.MakePlan() eq(line().left, 0, "its price fell")
  eq(phase("changes")[1].id, 3, "a craft with paid materials is told") eq(phase("left")[1].id, 1, "and what is left of it")
  C.Reset() G.scan["3"] = 1000 C.MakePlan() G.bag[2] = 5 G.scan["3"] = 1 C.MakePlan() eq(phase("changes")[1].why, "Waits for a better price", "with the reason")
end

-- What a material may cost at most, newer prices than the plan, and products never suggested.
do
  materials() G.bag[1] = 0 eq(phase("ah")[1].limit, 110, "with our limit")
  C = flip() eq(OneButtonGoldCharDB.plan.why, nil, "nothing to explain") eq(C.Stale(), false, "planned after the scan")
  OneButtonGoldCharDB.scanned = G.clock + 5 G.clock = G.clock + 10 eq(C.Stale(), true, "scanned after the plan") C.MakePlan() eq(C.Stale(), false, "planned again")
  C.Skip(line(), true) eq(S.planned(), 0, "never") local p = C.Phases() eq(p[#p].key, "never", "listed") eq(p[#p].items[1].id, 5, "the product")
  C.Never(p[#p].items[1].never) eq(phase("never"), nil, "allowed again") eq(S.planned(), 1, "and planned")
  C = G.start() G.learn() C.Never("r77", true) p = C.Phases() eq(p[#p].items[1].id, 3, "a recipe shows what it makes") C.Never("r12345", true) p = C.Phases() eq(#p[#p].items, 1, "not one of another character")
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

do -- goods skipped this time are posted with the next plan, those never wanted are not
  for _, forever in ipairs({ false, true }) do
    local core = S.bought() core.Skip(S.line(), forever) eq(#core.Lines(), 0, "off this plan")
    core.MakePlan() local l = S.find(5)
    eq(l and l.toPost, not forever and 100 or nil, forever and "never" or "back in the next plan")
  end
end

do -- what we paid for materials that are used up does not make the next ones dearer
  C = G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED")
  OneButtonGoldCharDB.paid[1] = 150 C.MakePlan() eq(find(3).unitCost, 250, "none left: today's price")
  OneButtonGoldCharDB.paid[1], G.bag[1] = 150, 10 C.MakePlan() eq(find(3).unitCost > 250, true, "some left: what they cost")
end

do -- gold at work, before the game has loaded a name
  local name = C_Item.GetItemNameByID
  S.bought() OneButtonGoldCharDB.listed[5] = 10 C_Item.GetItemNameByID = function(id) if id ~= 5 then return name(id) end end
  eq(G.ns.AtWork(), 5500, "auctions count at what we paid while their name still loads") C_Item.GetItemNameByID = name
end

do -- a finished product says nothing about what its materials may cost for another
  local function product(left, price)
    return { kind = "craft", output = price, left = left, yield = 1, unitCost = 100, price = price, inputs = { { id = 1, qty = 1, unit = 100, source = "ah" } } }
  end
  local function limit(...) return G.ns.Planner.Shortages({ ... }, function() return 0 end)[1].limit end
  local most = G.ns.Planner.MAX_SLIPPAGE G.ns.Planner.MAX_SLIPPAGE = 2 -- the real one
  eq(limit(product(0, 120), product(1, 1000)), 200, "the limit of the one still to make")
  G.ns.Planner.MAX_SLIPPAGE = most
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
    core = S.bought() core.Skip(S.line()) OneButtonGoldCharDB.posted.Item5 = { id = 5, qty = 20, cost = 1000 }
    G.inbox = { { kind = "expired", id = 5, n = 20 } } G.fire("MAIL_SHOW") core.Run() G.deliver() G.closeMail()
    eq(S.find(5).toPost, 20, "others came back by mail") G.bag[5] = have core.MakePlan() eq(S.find(5).toPost, have, "all we have, counted once")
  end
end
