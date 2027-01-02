-- Exercises how available storage changes the next step.
local G, S = ...
local eq, has = G.eq, G.has
local phase, text, materials = S.phase, S.text, S.materials
local C

---------------------------------------------------------------- materials in the bank
C = materials() G.fire("AUCTION_HOUSE_CLOSED") G.bank[1] = 30
has(text(), "Get 30 Item1 from your bank") eq(C.NextStep().run, nil, "nothing to click") eq(C.NextStep().phase, "bank") eq(phase("bank")[1].qty, 30, "in a section of its own") eq(phase("bank")[1].use, "craft", "which says what it is for")
G.locked[1] = true G.fire("BANKFRAME_OPENED") eq(text(), "Take 30 Item1 from your bank", "the bank is open")
C.Run() eq(G.bank[1], 30, "on its way already") G.locked[1] = nil
local shown = C.NextStep() C.Run(shown) eq(G.bag[1], 30, "a click takes it") eq(G.bank[1], nil, "out of the bank")
eq(text():find("your bank"), nil, "and goes on")
G.bag[1], G.bank[1] = 0, 30 G.fire("BAG_UPDATE_DELAYED") eq(G.bank[1], 30, "what the player puts back stays") shown = C.NextStep()
G.fire("BANKFRAME_CLOSED") shown.run() eq(G.bank[1], 30, "nothing is used once the bank is closed")
materials() G.fire("AUCTION_HOUSE_CLOSED") G.bag[2], G.bank[1], G.bank[2] = 0, 30, 40 -- by itself, all that is needed
G.fire("BANKFRAME_OPENED") eq(G.bag[1], 30, "without a click") eq(G.bag[2], 40, "and the next") G.fire("BANKFRAME_CLOSED")
do -- all that fits is asked for before the first arrives, and what the game refuses does not hold up the rest
  local use, asked = C_Container.UseContainerItem, {}
  C_Container.UseContainerItem = function(_, slot) asked[#asked + 1] = slot end
  local function open(stack, slots) asked = {} G.stack, G.slots = stack, slots G.bag[1], G.bag[2], G.bank[1], G.bank[2] = 0, 0, 30, 40 G.fire("BANKFRAME_OPENED") end
  local stack, slots = G.stack, G.slots
  open(40, 3) eq(#asked, 2, "both in one go") has(text(), "and 1 more")
  G.bank[1] = nil G.add(1, 30) eq(#asked, 2, "waits for the other, and asks for nothing twice") eq(G.bank[2], 40, "refused: still in the bank") G.fire("BANKFRAME_CLOSED")
  open(40, 2) eq(#asked, 1, "one slot stays free: only the first") G.fire("BANKFRAME_CLOSED")
  C_Container.UseContainerItem, G.stack, G.slots = use, stack, slots
end
G.bag[1], G.bag[2], G.bank[1], G.bank[2] = 0, 0, 30, nil G.stack, G.slots = 30, 1 G.fire("BANKFRAME_OPENED") eq(G.bank[1], 30, "not without room") G.fire("BANKFRAME_CLOSED")
do -- The native right-click takes the whole stack, not the lesser number the plan needs.
  C = materials() G.fire("AUCTION_HOUSE_CLOSED")
  G.stack, G.slots, G.bank[1], G.bag[1] = 30, 1, 30, 29
  G.fire("BANKFRAME_OPENED")
  eq(G.bank[1], 30, "a stack that eats the last slot is not withdrawn to fill a partial stack")
  has(text(), "Craft 14 Item3", "it goes on with what the bags have")
  G.fire("BANKFRAME_CLOSED") has(text(), "Craft 14 Item3", "and does not lead back to the bank") G.fire("BANKFRAME_OPENED")
  G.slots = 2 C.Run()
  eq(G.bag[1], 59, "once the whole stack fits, it can be withdrawn")
  G.fire("BANKFRAME_CLOSED")
end
materials() G.fire("AUCTION_HOUSE_CLOSED")
G.bank[1] = 900 has(text(), "Get 200 Item1 from your bank") -- no more than needed
G.bank[1], G.bag[1] = 30, 1 has(text(), "Get 30 Item1 from your bank") -- the bags are not the bank
G.bag[1] = 20 has(text(), "Get 30 Item1 from your bank") -- one bank visit, before crafting what the bags allow
G.bank[1] = 0 has(text(), "Craft ") G.bank[1] = 30
G.bag[1], OneButtonGoldCharDB.mail[1] = 20, 80
local item = phase("ah")[1]
eq(item.id, 1, "to buy") eq(item.bags, 20, "in the bags") eq(item.mail, 80, "in the mail") eq(item.qty, 70, "still short, without what the bank has")
G.bank[1] = 0 eq(phase("ah")[1].qty, 100, "an empty bank")
S.bought() G.bag[5], G.bank[5] = 0, 100 has(text(), "Get 100 Item5 from your bank") -- goods to post that the player put there
eq(phase("bank")[1].use, "post", "fetched to post")
G.fire("AUCTION_HOUSE_SHOW") G.second() has(text(), "Get 100 Item5 from your bank") G.fire("AUCTION_HOUSE_CLOSED")
G.bag[5], G.bank[5] = 100, 0 eq(text(), "Go to the Auction House to post")
do -- goods to post are no materials, in the bank either
  S.bought() local ns = G.ns
  for bags, bank in pairs({ [100] = 0, [0] = 100, [40] = 60 }) do G.bag[5], G.bank[5] = bags, bank eq(ns.Incoming(5), 0, bags .. " in the bags") end
  G.bag[5], G.bank[5] = 40, 70 eq(ns.Incoming(5), 10, "only what is not to be posted")
  G.bag[5], G.bank[5], S.line().toPost = 0, 0, 0 local none = ns.Time.Left()
  OneButtonGoldCharDB.returning = { [5] = 100 } local back = ns.Time.Left()
  OneButtonGoldCharDB.returning, G.bag[5], S.line().toPost = {}, 100, 100
  eq(back > ns.Time.Left() and ns.Time.Left() > none, true, "cancelled goods: the time to collect them and to post them again")
  ns.KeptAside = function(id) return id == 5 and 100 or 0, 0 end
  eq(ns.PostingPlace(5), nil, "a delivery keeps them") eq(ns.Time.Left(), none, "so no time to post them, as no step leads there")
end
materials() G.bank[1] = 50 has(text(), "Buy 150 Item1, 15000c") -- never pays for what the bank has

do -- Lack of gold is different from the player's spending ceiling.
  C = materials() G.fire("AUCTION_HOUSE_CLOSED") G.gold = 0
  local step = C.NextStep()
  eq(step.text, "Not enough gold for 1 Item1", "names the first purchase that is blocked")
  eq(step.run, nil, "not clickable")
  eq(step.about, "The plan continues when you have enough gold to buy one.", "says what will unblock it")
  G.gold = 100 has(text(), "Auction House to buy", "one unit is enough to continue")
end

-- Mail can bring the gold that a purchase waits for, and what to post again: it comes before saying what blocks us, in every profile.
for _, mode in ipairs({ "earner", "learner" }) do
  for what, block in pairs({ ["Not enough gold"] = function() G.gold = 0 end, ["No room under"] = function() C.SetLimit(1) end }) do
    C = materials() G.fire("AUCTION_HOUSE_CLOSED") OneButtonGoldCharDB.mode = mode block()
    has(text(), what, mode)
    OneButtonGoldCharDB.posted.Item9 = { id = 9, qty = 1, cost = 10, most = 10 } G.fire("UPDATE_PENDING_MAIL")
    has(text(), "Collect your auction mail", mode .. ": " .. what)
    OneButtonGoldCharDB.news = nil has(text(), what, mode .. ": nothing new in the mail")
  end
end

do -- The live purchase ceiling stops new spending, not work already paid for.
  C = materials()
  C.SetLimit(1) has(text(), "No room under your gold-at-work limit")
  OneButtonGoldCharDB.mail[1] = 50
  has(text(), "Collect your purchases", "paid materials come before a blocked purchase")
end

do
  C = G.start() S.planCraft() G.stack, G.slots = 20, 1
  local l = C.Lines()[1] OneButtonGoldCharDB.mail[1] = 200
  G.bag[2] = 100 eq(text(), "Free 10 bag slots", "nothing else to do") eq(C.NextStep().about, "No room for 200 Item1", "says for what") eq(C.NextStep().run, nil, "nothing to click")
  l.toPost, G.bag[3] = 5, 5 has(text(), "Auction House to post") G.slots = 11 has(text(), "Collect your purchases")
  -- What the player bought for himself is no part of the plan.
  local function collects() for _, p in ipairs(C.Phases()) do if p.key == "collect" then return p.items[1].id .. "x" .. p.items[1].qty .. "/" .. #p.items end end end
  OneButtonGoldCharDB.mail[1], OneButtonGoldCharDB.mail[4] = 250, 7 eq(collects(), "1x200/1", "only what the plan needs")
  OneButtonGoldCharDB.mail[1], G.bag[1] = nil, 200 eq(collects(), nil, "not in the list") has(text(), "Craft ", "no trip for it") OneButtonGoldCharDB.mail[4], G.bag[1] = nil, 0
  OneButtonGoldCharDB.mail[1], l.toPost, G.bag[3], G.bag[1], G.slots = nil, 0, 0, 200, 0 eq(text(), "Free 1 bag slot", "no place for the craft") G.slots = 1 has(text(), "Craft ")
end

do -- returned goods wait in the mail until the bags are posted: one trip for all of them, not one for each few letters
  S.bought() local char = OneButtonGoldCharDB char.returning = { [6] = 1 }
  eq(text(), "Go to the Auction House to post", "what is in the bags first, also when the letter fits")
  char.returning, char.expired = {}, { [6] = 1 } eq(text(), "Go to the Auction House to post", "expired goods too")
  G.fire("AUCTION_HOUSE_SHOW") has(S.checking(), "Checking Item5", "and there") G.fire("AUCTION_HOUSE_CLOSED")
  S.line().held = 4 has(text(), "Collect your returned goods", "goods on hold do not wait") S.line().held = nil
  G.unknownPost = 5 G.fire("AUCTION_HOUSE_SHOW") text() G.clock = G.clock + G.ns.ANSWER G.second()
  has(text(), "Collect your returned goods", "nor what cannot be posted now") G.unknownPost = nil G.fire("AUCTION_HOUSE_CLOSED")
  S.line().toPost, G.bag[5] = 0, 0 has(text(), "Collect your returned goods", "then the mail")
end

-- Full bags: no trip to buy what does not fit, and posting first when that makes room.
do -- all a vendor has to add fits: bought before the trip to post. What does not fit is named in order
  C = G.start() S.planCraft() G.stack, G.slots = 20, 1000
  local l = C.Lines()[1] l.left, l.toPost, G.bag[1], G.bag[2], G.bag[3] = 5, 5, 10, 0, 5
  has(text(), "Buy 5 Item2 from Trader Bob", "less than a stack, but all we need")
  l.left, l.toPost, G.bag[1], G.bag[3], G.slots, OneButtonGoldCharDB.mail[1] = 100, 0, 0, 0, 0, 200
  has(text(), "Free ") eq(C.NextStep().about, "No room for 200 Item1", "the first that does not fit, not the last")
  OneButtonGoldCharDB.mail[1] = nil has(text(), "Free ") eq(C.NextStep().about:find("Item3"), nil, "no room for a craft says nothing while its materials are missing")
end
do
  S.bought() G.stack, G.slots, G.bag[5], G.bank[5] = 20, 0, 0, 100
  eq(text(), "Free 5 bag slots", "goods in the bank cannot be posted before there is room to fetch them")
  G.bank[5] = 0 eq(text(), "Go to the Auction House to post", "found nowhere: the Auction House tells")
end
do -- sold or used by hand while the Auction House is open: it does not lead to where we are
  C = S.bought() G.bag[5] = 100 G.fire("AUCTION_HOUSE_SHOW") G.second()
  local l = S.line() eq(l.toPost, 100, "all are there to post")
  G.add(5, -100)
  eq(text():find("^Go to the Auction House"), nil, "not sent to where we are") eq(l.toPost, 0, "gone: nothing left to post")
end
do
  C = G.start() G.stack = 20 S.planCraft()
  local l = C.Lines()[1]
  G.bag[2] = 1000 has(text(), "Auction House to buy")
  assert(S.phase("ah") and not S.phase("vendor"), "only the Auction House is left")
  G.slots = 1 has(text(), "Free ") eq(C.NextStep().run, nil, "no trip for what does not fit")
  l.toPost, G.bag[3] = 5, 5 has(text(), "Auction House to post")
  G.slots = 2 has(text(), "Auction House to post") l.held = 4 has(text(), "Auction House to buy") l.held = nil
  G.slots = 1000 has(text(), "Auction House to buy")
  C.SkipStep(C.NextStep()) -- pass the trip while there is room, then fill the bags
  eq(C.Passed("ah"), true, "the trip was passed")
  eq(S.phase("ah"), nil, "the list no longer offers the purchase either")
  G.slots = 0
  eq(text(), "Nothing to do now", "no room needed for a purchase on a trip we passed")
  G.gold = 0
  eq(text(), "Nothing to do now", "no gold needed for a purchase on a trip we passed")
end
do -- Already-made goods wait under Keep until the player visits the Auction House anyway.
  C = S.bought()
  eq(phase("post")[1].qty, 100, "ready to post")
  C.SkipStep(C.NextStep())
  eq(phase("post"), nil, "the posting trip is skipped")
  local kept = phase("keep")[1]
  eq(kept.qty, 100, "the goods are still kept") eq(kept.why, "Skipped", "the list says why")
  eq(G.ns.Time.Left(), 0, "no time to post them")
  G.fire("AUCTION_HOUSE_SHOW")
  eq(phase("post")[1].qty, 100, "posting resumes when we visit")
end
do -- Passing the Auction House takes only its own stock off the bank list.
  C = S.two() G.fire("MERCHANT_CLOSED")
  local ns, sale = G.ns, S.find(5)
  sale.left, sale.toPost, G.bank[5] = 0, 100, 100
  G.bag[2], G.bank[1] = 100, 30
  eq(#ns.ToWithdraw(), 2, "the bank has both reagents and goods to post")
  C.Pass("ah")
  local bank = phase("bank")
  eq(#bank, 1, "no withdrawal for skipped posts")
  eq(bank[1].id, 1) eq(bank[1].qty, 30) eq(bank[1].use, "craft")
  has(text(), "Get 30 Item1 from your bank", "the craft still needs its bank stock")
  G.bank[1] = nil
  eq(phase("bank"), nil, "the list no longer needs the bank")
  eq(text(), "Nothing to do now", "no trip just to take stock for a skipped post")
  eq(ns.Time.Left(), 0, "no time to fetch it")
end

do -- a cast time that the game does not tell
  S.bought()
  local ns = G.ns
  local line = ns.Planner.NewLine({ key = "r77", output = 3, recipe = 77, yield = 1 }, {}, 100, { price = 1000 })
  ns.Planner.Grow(line, 2)
  table.insert(ns.Lines(), line)
  ns.Sources.CastTime = function() end
  eq(ns.Time.Left(), nil, "the time left is not known")
  local rate, left = ns.Time.PerHour(ns.char.plan)
  eq(rate, nil, "so no gold per hour") eq(left, 0, "and no time to show")
  for _, p in ipairs(ns.Core.Phases()) do if p.key == "craft" then eq(p.seconds, nil, "nor for the crafts") end end
  line.left = 0
  eq((ns.Time.Left() or 0) > 0, true, "known again once nothing is left to craft")
end

do -- a price we do not know is not counted as nothing
  local C = S.bought()
  local ns = G.ns
  local function note() for _, p in ipairs(C.Phases()) do if p.key == "buy" then return p.note end end end
  local rows = { { id = 1, qty = 2, unit = 50, limit = 50, source = "vendor", tool = true } }
  ns.Purchases = function() return rows, {} end
  eq(note(), ns.Money(100), "what they cost")
  rows[2] = { id = 2, qty = 1, limit = 50, source = "vendor", tool = true }
  eq(note(), nil, "no total without the price of one")
  rows[1], rows[2] = rows[2], rows[1]
  eq(note(), nil, "in any order")
end
