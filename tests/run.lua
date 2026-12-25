-- lua tests/run.lua [folder with ctx.tsv and history.tsv]
-- Runs everything: the planner, one full cycle, then steps.lua and ui.lua.
local print = print -- the fake game captures the addon's own messages
local G = dofile("tests/game.lua")
local eq, has = G.eq, G.has

---------------------------------------------------------------- planner
G.new()
local P = G.load({}, G.only("Planner.lua")).Planner
assert(P.MIN_RETURN > P.SLIPPAGE - 1, "buying at the price limit must still profit")
eq(P.Target(5000, 0, 0), 100, "2% of listings")
eq(P.Target(63, 0, 0), 1, "thin market starts at one")
eq(P.Target(63, 10, 0), 20, "own sales raise the target")
eq(P.Target(5000, 0, 5), 50, "expired goods lower it")
local low, median = P.History({ 500, 100, 900, 200, 300 })
eq(low, 200, "low end") eq(median, 300, "median")

local function plan(sale)
  return #P.Plan({ { key = "a", kind = "craft", output = 1, yield = 1, inputs = { { 2, 1 } } } }, { skip = {},
    price = function(id) return id == 1 and sale or nil end, vendor = function() return 100 end,
    have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end }, 100000).lines
end
eq(plan({ now = 900, low = 300, median = 400, days = 9, listed = 500 }), 1, "good history")
eq(plan({ now = 900, low = 90, median = 100, days = 9, listed = 500 }), 0, "a one-day spike is not trusted")
eq(plan({ now = 900, low = 900, median = 900, days = 4, listed = 500 }), 0, "too little history")
eq(plan({ now = 90, low = 300, median = 400, days = 9, listed = 500 }), 0, "a crash today is respected")

-- Products a, b, ... make items 101, 102, ... from one Item2, which a vendor sells for 100c.
local function sale(now, listed) return { now = now, low = now, median = now + 1, days = 5, listed = listed or 5000 } end
local function make(count, o)
  local opps, prices = {}, { [2] = o.material }
  for i = 1, count do
    opps[i] = { key = string.char(96 + i), kind = "craft", output = o.same and 101 or 100 + i, yield = o.yield or 1, inputs = { { 2, 1 } } }
    prices[100 + i] = sale(o.now or 900)
  end
  return P.Plan(opps, { skip = {}, price = function(id) return prices[id] end, vendor = function() return not o.noVendor and 100 or nil end,
    have = function() return o.have or 0 end, free = function() return o.free or 0 end, sales = function() return 0, 0 end }, o.budget or 1000000)
end
local function runs(p) local n = 0 for _, l in ipairs(p.lines) do n = n + l.runs end return n end
eq(P.Target(1000000, 0, 0), 200, "never more than 200 without own sales")
eq(#make(1, { now = 125 }).lines, 0, "less than 20% return") eq(#make(1, { now = 127 }).lines, 1, "more than 20%, with 5 days of history")
eq(runs(make(1, { budget = 10000 })), 34, "one product uses a third of the budget")
eq(make(4, { budget = 10000 }).spend, 10000, "all products together stay within the budget")
eq(#make(13, {}).lines, 12, "at most 12 products") eq(#make(2, { same = true }).lines, 1, "one line per product")
eq(#make(1, { budget = 100, now = 200 }).lines, 0, "trifles are skipped")
eq(#make(1, { budget = 400, now = 200 }).lines, 0, "a profit under one silver too") eq(#make(1, { budget = 400, now = 250 }).lines, 1, "but not above")
eq(runs(make(1, { have = 40 })), 60, "goods we already have count")
eq(make(1, { free = 100 }).spend, 0, "own materials cost nothing") eq(make(2, { free = 100 }).spend, 10000, "but are used once")
for count = 1, 2 do eq(runs(make(count, { noVendor = true, material = sale(100, 100) })), 25, "a quarter of the listed materials") end
local cheap, free = make(1, { material = sale(80) }).lines[1].inputs[1], make(1, { material = sale(0) }).lines[1].inputs[1]
eq(cheap.source, "ah", "cheapest source") eq(cheap.unit, 80, "its price") eq(free.source, "vendor", "a price of zero is no price")
local five = make(1, { yield = 5, now = 50 }).lines[1]
eq(five.unitCost, 20, "cost per unit") eq(five.runs, 20, "runs of five") eq(five.usual, 51, "usual price is the median")

local lines = { { kind = "craft", left = 3, runs = 9, inputs = { { id = 2, qty = 2 } } }, { kind = "vendor", left = 7, inputs = { { id = 2, qty = 1 } } },
  { kind = "craft", left = 4, runs = 4, inputs = { { id = 2, qty = 1 } } }, { kind = "craft", left = 5, runs = 5, inputs = { { id = 4, qty = 1 } } } }
local short = P.Shortages(lines, function(id) return id == 2 and 1 or 5 end)
eq(#short, 1, "one material is short") eq(short[1].qty, 9, "for what is left to craft")
P.Shrink(lines, 2, 8)
for i, left in ipairs({ 3, 7, 2, 5 }) do eq(lines[i].left, left, "shrunk line " .. i) end

---------------------------------------------------------------- real data
local dir = arg[1]
if dir then
  local prices, vendor, recipes, known = {}, {}, {}, {}
  for l in io.lines(dir .. "/history.tsv") do
    local id, now, listed, rest = l:match("^(%d+)\t(%d+)\t(%d+)\t(.+)$")
    local lows = {} for v in rest:gmatch("%d+") do lows[#lows + 1] = tonumber(v) end
    local lo, med = P.History(lows)
    prices[tonumber(id)] = { now = tonumber(now), low = lo, median = med, days = #lows, listed = tonumber(listed) }
  end
  for l in io.lines(dir .. "/ctx.tsv") do
    local f = {} for x in (l .. "\t"):gmatch("(.-)\t") do f[#f + 1] = x end
    if f[1] == "V" then vendor[tonumber(f[2])] = tonumber(f[3])
    elseif f[1] == "D" and f[4] ~= "0" then
      local inputs = {} for id, q in f[7]:gmatch("(%d+):(%d+)") do inputs[#inputs + 1] = { tonumber(id), tonumber(q) } end
      if #inputs > 0 then recipes[f[2]] = { key = "r" .. f[2], kind = "craft", output = tonumber(f[4]), yield = math.max(1, math.floor(tonumber(f[5]))), inputs = inputs, stock = tonumber(f[6]) > 60 and 1 or nil } end
    elseif f[1] == "R" then known[f[4]] = true end
  end
  for _, set in ipairs({ "known", "every" }) do
    local opps = {}
    for id, r in pairs(recipes) do if set == "every" or known[id] then opps[#opps + 1] = r end end
    for _, budget in ipairs({ 20000, 500000, 5000000 }) do
      local p = P.Plan(opps, { skip = {}, price = function(id) return prices[id] end, vendor = function(id) return vendor[id] end,
        have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end }, budget)
      assert(#p.lines > 0 and p.spend <= budget, "a plan within budget")
      for _, l in ipairs(p.lines) do
        local r = recipes[l.key:sub(2)]
        assert(not r.stock or l.runs <= 1, "a cooldown recipe is planned once")
        local worst = 0
        for _, i in ipairs(l.inputs) do worst = worst + i.qty * i.unit * P.SLIPPAGE end
        assert(l.price * 0.95 * l.yield > worst, "profitable even at the price limit")
      end
      if set == "every" and budget == 500000 then for _, l in ipairs(p.lines) do
        print(("   item %d x%d, cost %.2fg, planned %.2fg, usual %.2fg, %d days, %d listed"):format(l.output, l.runs * l.yield, l.unitCost / 10000, l.price / 10000, l.usual / 10000, l.days, prices[l.output].listed))
      end end
      print(("%s recipes (%d), budget %dg: %d products, spend %.2fg, expected +%.2fg"):format(set, #opps, budget / 10000, #p.lines, p.spend / 10000, p.profit / 10000))
    end
  end
end

---------------------------------------------------------------- full cycle against a fake game
local C = G.start()
local function text() return C.NextStep().text end
eq(text(), "Make a plan", "starts with a plan")
G.learn()
G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED")
C.SetBudget(500000) C.Run()
eq(#C.Lines(), 1, "only the learned recipe is planned")
eq(C.Lines()[1].left, 100, "batch size")
has(text(), "Buy 100 Item2 from Trader Bob")

G.fire("MERCHANT_SHOW")
for _ = 1, 5 do has(text(), "Buy 20 Item2") C.Run() end
G.fire("MERCHANT_CLOSED") eq(G.bag[2], 100, "vendor materials")
has(text(), "Auction House to buy")

G.fire("AUCTION_HOUSE_SHOW")
has(text(), "Checking Item1") has(text(), "Checking Item1") eq(#G.searches, 1, "one lookup, not one per refresh")
G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1)
has(text(), "Buy 200 Item1, 20000c") C.Run()
has(text(), "Getting final price") G.fire("COMMODITY_PRICE_UPDATED", 200, 40000)
eq(G.cancelled, 1, "a price jump cancels the purchase") eq(#G.inbox, 0, "nothing was bought")
text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1) C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 20000)
has(text(), "Confirm 200 Item1") C.Run() C.Run() eq(#G.inbox, 1, "a double click confirms once")
G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("AUCTION_HOUSE_CLOSED")
has(text(), "mailbox")

G.fire("MAIL_SHOW") C.Run() G.deliver() eq(G.bag[1], 200, "materials collected") eq(next(NextGoldCharDB.mail), nil, "nothing awaited")
G.fire("MAIL_CLOSED") has(text(), "Open Leatherworking")
G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") has(text(), "Craft 100 Item3")
G.casting = "x" has(text(), "Crafting...") G.casting = nil C.Run()
G.profession = nil G.fire("TRADE_SKILL_CLOSE") eq(G.bag[3], 100, "crafted") has(text(), "Auction House to post")

G.market[3] = { { 200, 5 } } G.fire("AUCTION_HOUSE_SHOW") text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3)
C.Run() eq(#G.posted, 0, "never posts below cost") G.fire("AUCTION_HOUSE_CLOSED")
G.market[3] = { { 990, 50 } } G.fire("AUCTION_HOUSE_SHOW") text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3)
has(text(), "Post 100 Item3 at 990c") C.Run()
eq(G.posted[1][2], 100, "posted in one click") eq(C.Lines()[1].toPost, 0, "nothing left to post") G.fire("AUCTION_HOUSE_CLOSED")

G.inbox = { { kind = "seller", id = 3, n = 60 }, { kind = "expired", id = 3, n = 40 } }
G.fire("MAIL_SHOW") C.Run() G.deliver() G.fire("MAIL_CLOSED")
eq(NextGoldDB.sales.Item3.sold, 60, "sales learned") eq(NextGoldDB.sales.Item3.expired, 40, "expiry learned")
eq(C.Lines()[1].toPost, 40, "expired goods are posted again")

-- a material that became too expensive shrinks the plan instead of being bought
G.bag = {} C.Lines()[1].toPost = 0 C.MakePlan() G.bag[2] = 500 G.market[1] = { { 500, 5000 } }
G.fire("AUCTION_HOUSE_SHOW") text() G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1) text()
eq(C.Lines()[1].left, 0, "plan shrank") eq(#G.inbox, 0, "nothing bought at a bad price")
-- a recipe with a long cooldown is planned once, whatever the market could take
G.market[1] = { { 100, 5000 } } G.bag = {}
GetSpellBaseCooldown = function() return 345600000 end
G.learn()
C.SetBudget(100000) C.MakePlan() eq(C.Lines()[1].left, 1, "cooldown recipe planned once")
C.Skip(C.Lines()[1], true) C.MakePlan() eq(#C.Lines(), 0, "never suggest is respected")
dofile("tests/steps.lua")
dofile("tests/ui.lua")
print("all tests passed")
