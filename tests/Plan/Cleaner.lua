-- Exercises the profile that sells what the character holds.
local G, S = ...
local eq, has = G.eq, G.has

-- Item5 is loot: nobody paid for it and no recipe needs it. w: bags, bank, price in the scan, sells (what a vendor pays).
local function setup(w)
  G.start()
  local char = OneButtonGoldCharDB
  char.mode, char.banked = "cleaner", {}
  G.bag[5], G.bank[5], G.sells = w.bags or 10, w.bank, w.sells or 25
  G.scan = { ["5"] = w.price }
  G.market[5] = w.price and { { w.price, 50 } } or nil
  G.fire("BAG_UPDATE_DELAYED")
  return G.ns, char
end
local function left() for _, i in ipairs(G.ns.LeftOver()) do if i.id == 5 then return i end end end
local function act() return (left() or {}).act end
local function stays(why)
  for _, i in ipairs(G.ns.Staying()) do if i.id == 5 and i.why == why then return i.qty, i.kept end end
end

-- What brings the most.
setup({ price = 1000 }) eq(act(), "post", "the Auction House pays more")
setup({ price = 20 }) eq(act(), "vendor", "a vendor pays more")
setup({}) eq(act(), nil, "no price known: it stays")
setup({}) G.quality[5] = 0 eq(act(), "vendor", "poor goods need no price")
setup({ price = 1000, sells = 0 }) eq(act(), "post", "a vendor wants none")
do -- few sell, but what comes back can still go to a vendor
  local ns = setup({ price = 1000, sells = 500 })
  ns.Sources.SaleRate, ns.Sources.Deposit = function() return 0.1 end, function() return 10 end
  eq(act(), "post", "worth a try first")
  ns.Sources.Deposit = function() return 100 end
  eq(act(), "vendor", "not when the lost deposits cost more")
end

-- What must stay.
local function kept(why, change, what)
  local ns, char = setup({ price = 1000 })
  change(ns, char)
  ns.LookAgain()
  eq(ns.PlanVendorable(5), 0, why) eq(left(), nil, why) eq(stays(why), 10, why)
  eq(select(2, stays(why)), what or "own", "what it stays for")
end
kept("Quest item", function() G.quest[5] = true end)
kept("In an equipment set", function() G.sets[5] = true end)
kept("Soulbound", function() G.bound[5] = true end)
kept("Has a random suffix", function() G.suffix[5] = " of the Bear" end)
kept("A tool to craft with", function(_, char) char.recipes[77] = { tools = { "Item5" } } end, "tool")
do
  local ns = setup({ price = 1000 })
  ns.Core.Never(ns.VendorKey(5), true)
  eq(ns.PlanBags(5), 0, "refused for ever") eq(stays("Never suggested"), nil, "it has its own list")
  ns.Core.Never(ns.VendorKey(5), nil)
  eq(ns.PlanBags(5), 10, "allowed again")
end
do -- Soulbound goods of poor quality go to a vendor, never to the Auction House.
  local ns = setup({ price = 1000 })
  G.bound[5], G.quality[5] = true, 0
  ns.LookAgain()
  eq(ns.PlanPostable(5), 0, "cannot be posted") eq(ns.PlanVendorable(5), 10, "can be sold")
  local n = 0 ns.EachVendorable(5, function(info) n = n + info.stackCount end) eq(n, 10, "and its stacks are found for him")
  eq(act(), "vendor", "so a vendor")
end

-- In every other profile the counts are those of the game.
for _, mode in ipairs({ "earner", "crafter", "leveler", "learner" }) do
  local ns, char = setup({ price = 1000, bank = 4 })
  char.mode, G.quest[5] = mode, true
  eq(ns.Core.Cleans(), false, mode) eq(ns.PlanBags(5), 10, mode) eq(ns.PlanBank(5), 4, mode)
  eq(left(), nil, "loot is left alone") eq(#ns.ToVendor(), 0, mode) eq(ns.BankUnread(), false, mode)
end

-- The plan posts loot at no cost, and never for less than a vendor pays.
do
  local ns, char = setup({ price = 1000 })
  ns.Core.MakePlan()
  local l = ns.Line(5)
  eq(l.toPost, 10, "all of it") eq(l.unitCost, 0, "nobody paid")
  eq(char.paid[5], nil, "what a vendor pays is no cost")
  ns.Core.SetProfile("earner")
  eq(ns.Line(5), nil, "leaving the profile drops what nobody paid for")
end

-- No profile posts for less than a vendor pays, whatever the goods cost.
for _, p in ipairs(G.ns.Planner.PROFILES) do
  local ns, char = setup({ price = 50, sells = 100 })
  char.mode, char.paid[5] = p.key, 10
  char.plan = ns.Planner.NewPlan({ ns.GoodsLine(5, 10, 10) })
  G.fire("AUCTION_HOUSE_SHOW") S.text() G.results(5) S.text()
  eq(#G.posted, 0, p.key .. ": not posted") eq(S.text():find("^Post "), nil, p.key .. ": nor offered")
  local line = { unitCost = 10, usual = 50 }
  eq((ns.Auction.MatchPrice(line, 10, { { price = 50, qty = 100 } }, 100)), nil, p.key .. ": a vendor pays more")
  eq((ns.Auction.MatchPrice(line, 10, { { price = 50, qty = 100 } }, 20)), 50, p.key .. ": he pays less")
end

-- The button and the window give one reason when nothing may be sold.
do
  local ns = setup({ price = 1000 })
  ns.Core.SetCleaning(true, true) ns.Core.MakePlan()
  eq(S.text(), ns.WhyNoSale()[1][1], "the same words") eq(ns.Core.NextStep().run, nil, "nothing to click")
end

-- The bank: read once, then counted without it.
do
  local ns, char = setup({ price = 1000, bags = 0, bank = 20 })
  char.banked = nil
  eq(ns.BankUnread(), true, "nobody knows") eq(ns.PlanBank(5), 0, "so nothing is counted")
  local function buys(id) return #select(2, ns.ToBuy({ { id = id, qty = 1, unit = 10, limit = 50, source = "ah" } })) end
  eq(buys(5), 0, "nor bought again while the bank has some") eq(buys(2), 1, "what it has none of is")
  has(S.text(), "Open your bank", "asks for it")
  G.slots = 0 -- no room to take them yet
  G.fire("BANKFRAME_OPENED")
  eq(char.banked[5], 20, "saved") eq(ns.PlanBank(5), 20, "may go")
  G.fire("BANKFRAME_CLOSED")
  eq(ns.PlanBank(5), 20, "also away from it")
  G.bank[5] = 8 eq(ns.PlanBank(5), 8, "never more than the game counts")
  G.slots = 60
  G.fire("BANKFRAME_OPENED")
  eq(G.bag[5], 8, "taken at once when there is room") eq(char.brought[5], 8, "known to come from there") eq(ns.PlanBank(5), 0, "gone from the bank")
end
do
  local ns, char = setup({ price = 1000, bags = 0, bank = 20 })
  G.bankBound[5] = true
  G.fire("BANKFRAME_OPENED")
  eq(char.banked[5], nil, "soulbound goods in the bank stay") eq(ns.PlanBank(5), 0, "not counted")
end

-- Each switch leaves its place alone.
do
  local ns, char = setup({ price = 1000, bank = 20 })
  char.banked[5] = 20
  eq(ns.Core.SetCleaning(true, false), true, "a new plan is needed") eq(ns.PlanBags(5), 0, "bags off") eq(ns.PlanBank(5), 20, "bank on")
  ns.Brought(5, 20) G.bank[5] = nil G.add(5, 20)
  eq(ns.PlanBags(5), 20, "only what came from the bank") eq(#ns.Staying(), 0, "the rest is not listed")
  G.add(5, -20) eq(ns.PlanBags(5), 0, "what leaves is that first")
  eq(ns.Core.SetCleaning(true, false), nil, "nothing changed")
  G.bank[5] = 20
  ns.Core.SetCleaning(false, true) eq(ns.PlanBags(5), 10, "bags on") eq(ns.PlanBank(5), 0, "bank off") eq(ns.BankUnread(), false, "no need to read it")
  ns.Core.SetCleaning(true, true) ns.Core.MakePlan()
  eq(#ns.Lines(), 0, "nothing to plan") eq(S.why("both off"), true, "and why")
end

-- A vendor gets what only he should have, skipped goods stay.
do
  local ns = setup({ price = 20 })
  ns.Core.MakePlan()
  eq(#ns.ToVendor(), 1, "one trip") has(S.text(), "Sell 10 Item5", "goes there by itself")
  G.fire("MERCHANT_SHOW") ns.Core.Run()
  eq(G.bag[5], 0, "sold") eq(G.vendored[1][1], 5, "that item")
  G.fire("MERCHANT_CLOSED")
  has(S.text(), "Nothing left to sell", "the end")
end
do
  local ns = setup({ price = 20 })
  local C = ns.Core
  C.MakePlan()
  eq(ns.Time.Left() > 0, true, "the sale takes time")
  ns.Core.SkipItem(left())
  eq(#ns.ToVendor(), 0, "skipped this time")
  eq(S.text():find("^Sell "), nil, "the button no longer offers the sale")
  eq(ns.Time.Left(), 0, "a skipped sale takes no time")
  local kept = 0
  for _, p in ipairs(C.Phases()) do
    for _, i in ipairs(p.items) do
      if i.id == 5 then
        eq(p.key, "keep", "only in Keep") eq(i.advice, "Skipped", "the list says why") eq(i.kept, "sale", "until another plan")
        kept = kept + 1
      end
    end
  end
  eq(kept, 1, "shown once")
  C.MakePlan()
  has(S.text(), "Sell 10 Item5", "the next plan offers it again")
end
do -- Goods for a vendor are fetched from the bank.
  local ns, char = setup({ price = 20, bags = 0, bank = 12 })
  char.banked[5] = 12
  ns.Core.MakePlan()
  local w = ns.ToWithdraw()
  eq(#w, 1, "one item to fetch") eq(w[1].id, 5, "this one") eq(w[1].qty, 12, "all of it") eq(w[1].use, "vendor", "for a vendor")
end
for _, bags in ipairs({ 0, 3 }) do -- Skipping the bank removes only the goods that cannot be reached.
  local ns, char = setup({ price = 20, bags = bags, bank = 12 })
  local C = ns.Core
  char.banked[5] = 12
  C.MakePlan()
  has(S.text(), "from your bank")
  C.SkipStep(C.NextStep())
  local selling = S.text():find("^Sell ") ~= nil
  eq(selling, bags > 0, "only the goods already in the bags are offered")
  local T = ns.Time
  eq(T.Left(), selling and T.Pace("vendor") + T.Pace("trip") or 0, "no time to sell the bank's goods")
  local sold, kept = 0, 0
  for _, p in ipairs(C.Phases()) do
    for _, i in ipairs(p.items) do
      if i.id == 5 and p.key == "sell" then sold = sold + i.qty end
      if i.id == 5 and p.key == "keep" then kept = kept + i.qty eq(i.advice, "Bank skipped", "a trip is not a skipped sale") end
    end
  end
  eq(sold, bags, "only reachable stock under Sell") eq(kept, 12, "the skipped stock stays in Keep")
end

do -- The stock we paid for still exists when we pass its mailbox.
  local ns, char = setup({ price = 20, bags = 0 })
  char.mail[5], char.paid[5] = 8, 100
  ns.Core.MakePlan()
  eq(S.phase("collect")[1].qty, 8, "the paid leftover can be collected")
  ns.Core.Pass("mail")
  eq(S.phase("collect"), nil, "no trip for the skipped mailbox")
  local kept = 0
  for _, i in ipairs(S.phase("keep") or {}) do
    if i.id == 5 then kept = kept + i.qty eq(i.advice, "Mailbox skipped") end
  end
  eq(kept, 8, "the skipped mail remains visible once under Keep")
end

do -- Full bags: a vendor makes room before the player is asked to. The rest of the bank follows in loads.
  local ns, char = setup({ price = 20, bags = 20, bank = 20 })
  char.banked[5], G.stack, G.slots = 20, 20, 0
  ns.Core.MakePlan()
  has(S.text(), "Sell 20 Item5", "no request to free slots")
  G.fire("MERCHANT_SHOW") ns.Core.Run() G.slots = 2 G.fire("MERCHANT_CLOSED")
  has(S.text(), "from your bank", "then the next load")
end
do -- Goods that keep expiring end at a vendor.
  local ns = setup({ price = 40 })
  eq(act(), "post", "worth a try")
  ns.Sources.Sales = function() return 0, 200 end
  ns.Core.MakePlan()
  eq(ns.Line(5), nil, "not posted again") eq(act(), "vendor", "nobody buys it")
end
do -- Loot is no gold at work, goods of which a part was paid for keep the floor of that.
  setup({ price = 1000 }).Core.MakePlan()
  eq(G.ns.AtWork(), 0, "loot is no gold at work")
  local ns, char = setup({ price = 1000 })
  char.paid[5] = 300 ns.LookAgain() ns.Core.MakePlan()
  eq(ns.Line(5).unitCost, 300, "the price paid counts for all")
end
do -- An item that still loads is not offered, nor what a delivery needs.
  local ns = setup({ price = 1000 })
  G.bind = nil ns.LookAgain()
  eq(ns.PlanVendorable(5), 0, "not known yet")
  G.bind = 0 ns.LookAgain()
  local after = ns.AfterDeliveries
  ns.AfterDeliveries = function(id, n) return math.max(0, n - (id == 5 and 4 or 0)) end
  eq(ns.VendorStock(5), 6, "kept for a delivery") eq(ns.Loose(5), 6, "also from the plan")
  ns.AfterDeliveries = after
end
do -- A reload between fetching and posting changes nothing, also with the bags left alone.
  local ns, char = setup({ price = 1000, bags = 10, bank = 20 })
  char.keepBags, char.banked[5] = true, 20
  ns.LookAgain() ns.Core.MakePlan()
  G.fire("BANKFRAME_OPENED") G.fire("BANKFRAME_CLOSED")
  eq(G.bag[5], 30, "fetched") eq(ns.PlanBags(5), 20, "only the part of the bank") eq(ns.Line(5).toPost, 20, "to post")
  local before = S.text()
  G.login() ns = G.ns
  eq(ns.PlanBags(5), 20, "still known") eq(ns.Line(5).toPost, 20, "still to post") eq(S.text(), before, "the same step")
end
do -- Loot that was sold and bought back is still nobody's purchase.
  local ns, char = setup({ price = 20 })
  ns.Core.MakePlan()
  ns.Ledger.BoughtBack(5, 10, ns.Ledger.Vendored(5, 10, 25, 0), 25, 0)
  eq(char.paid[5], nil, "no price paid")
end

do -- goods that come back while the game does not tell yet what a vendor pays wait for it
  local ns, char = setup({ price = 10 })
  local pays
  ns.Sources.VendorPays = function() return pays end
  char.plan = ns.Planner.NewPlan({ ns.GoodsLine(5, 10, 5) })
  local l = ns.Line(5)
  eq(ns.ReadyToPost(l), false, "not posted for less than a vendor may pay")
  local new = ns.Planner.NewLine({ key = "v5", output = 5, yield = 1 }, {}, 5, { price = 10, usual = 10 })
  ns.Planner.Inherit(new, l)
  eq(ns.ReadyToPost(new), false, "nor by the line that takes them over")
  pays = 25
  eq(ns.ReadyToPost(l), true, "known now")
  eq(ns.ReadyToPost(new), true, "there too")
  pays = nil
  char.plan = ns.Planner.NewPlan({ ns.GoodsLine(5, 10, 5) })
  char.mode = "earner"
  eq(ns.ReadyToPost(ns.Line(5)), false, "the same in every profile")
end

do -- goods in the bank that the game has not loaded yet: the plan waits for them, but not for ever
  local function plan(answers)
    local ns = setup({ price = 1000, bags = 0, bank = 20 })
    OneButtonGoldCharDB.banked[5] = 20
    local info, asked = C_Item.GetItemInfo, 0
    C_Item.GetItemInfo = function(id) if id ~= 5 then return info(id) end end
    C_Item.RequestLoadItemDataByID = function(id)
      if id ~= 5 then return end
      asked = asked + 1
      if answers then C_Item.GetItemInfo = info end
    end
    ns.Core.MakePlan()
    for _ = 1, 100 do G.retry() end
    eq(asked > 0, true, "asked for") eq(ns.Core.Planning(), false, "the plan is made")
    return (ns.Line(5) or {}).toPost
  end
  eq(plan(true), 20, "posted once they are known") eq(plan(false), nil, "left out when no answer comes")
end
