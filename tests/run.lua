-- lua tests/run.lua [folder with ctx.tsv and history.tsv]
local function load(ns, f) assert(loadfile(f))("NextGold", ns) end
local function eq(a, b, what) if a ~= b then error(("%s: expected %s, got %s"):format(what, tostring(b), tostring(a)), 2) end end
local function has(s, part) if not s:find(part, 1, true) then error(("expected %q in %q"):format(part, s), 2) end end

---------------------------------------------------------------- planner
local ns = {}
load(ns, "Planner.lua")
local P = ns.Planner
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
    have = function() return 0 end, sales = function() return 0, 0 end }, 100000).lines
end
eq(plan({ now = 900, low = 300, median = 400, days = 9, listed = 500 }), 1, "good history")
eq(plan({ now = 900, low = 90, median = 100, days = 9, listed = 500 }), 0, "a one-day spike is not trusted")
eq(plan({ now = 900, low = 900, median = 900, days = 4, listed = 500 }), 0, "too little history")
eq(plan({ now = 90, low = 300, median = 400, days = 9, listed = 500 }), 0, "a crash today is respected")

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
        have = function() return 0 end, sales = function() return 0, 0 end }, budget)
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
local bag, gold, clock, events, tickers = {}, 1000000, 1000, nil, {}
local searches, posted, cancelled, inbox = {}, {}, 0, {}
local market = { [1] = { { 100, 5000 } } }
local profession, casting, looted
local function fire(e, ...) events(nil, e, ...) end
local function add(id, n) bag[id] = (bag[id] or 0) + n fire("BAG_UPDATE_DELAYED") end
local function none() end

time = function() return clock end
wipe = function(t) for k in pairs(t) do t[k] = nil end end
GetMoney = function() return gold end
GetMoneyString = function(c) return c .. "c" end
UnitName = function() return "Trader Bob" end
UnitCastingInfo = function() return casting end
CreateFrame = function() return { RegisterEvent = none, SetScript = function(_, _, f) events = f end } end
C_Timer = { NewTicker = function(_, f) local t = { f = f } t.Cancel = function() t.dead = true end tickers[#tickers + 1] = t return t end }
C_Item = { GetItemNameByID = function(id) return "Item" .. id end, GetItemCount = function(id) return bag[id] or 0 end,
  RequestLoadItemDataByID = none, GetItemInfo = function() return table.unpack({ [1] = "x", [14] = 0 }, 1, 14) end }
Enum = { CraftingReagentType = { Basic = 1 }, ItemCommodityStatus = { Commodity = 2 }, AuctionHouseSortOrder = { Price = 0 } }
AUCTIONATOR_SAVEDVARS = { TimeOfLastBrowseScan = 900 }
AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s"
local scan = { ["1"] = 100, ["3"] = 1000 }
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) return scan[tostring(id)] end,
  GetAuctionAgeByItemID = function() return 0 end, GetVendorPriceByItemID = none } },
  Database = { GetPriceHistory = function(_, k) local h = {} for i = 1, 6 do h[i] = { minSeen = scan[k], available = 5000 } end return h end } }
C_TradeSkillUI = { IsTradeSkillReady = function() return profession ~= nil end, IsTradeSkillLinked = none, IsTradeSkillGuild = none,
  GetBaseProfessionInfo = function() return { professionName = profession } end, GetAllRecipeIDs = function() return { 77, 78 } end,
  GetRecipeInfo = function(id) return { learned = id == 77 } end, GetRecipeCooldown = none,
  GetRecipeSchematic = function() return { outputItemID = 3, quantityMin = 1, reagentSlotSchematics = {
    { reagentType = 1, quantityRequired = 2, reagents = { { itemID = 1 } } }, { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 2 } } } } } end,
  CraftRecipe = function(id, n) for _ = 1, n do bag[1], bag[2] = bag[1] - 2, bag[2] - 1 add(3, 1) fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id) end end }
GetMerchantNumItems = function() return 1 end
GetMerchantItemID = function() return 2 end
GetMerchantItemMaxStack = function() return 20 end
C_MerchantFrame = { GetItemInfo = function() return { price = 50, stackCount = 1, numAvailable = -1, isPurchasable = true } end }
BuyMerchantItem = function(_, n) gold = gold - n * 50 add(2, n) end
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 0
C_Container = { GetContainerNumSlots = function() return 3 end,
  GetContainerItemInfo = function(_, s) if (bag[s] or 0) > 0 then return { itemID = s } end end }
ItemLocation = { CreateFromBagAndSlot = function(_, _, s) return { id = s } end }
C_AuctionHouse = { IsThrottledMessageSystemReady = function() return true end, MakeItemKey = function(id) return { itemID = id } end,
  GetItemKeyFromItem = function(l) return { itemID = l.id } end, GetItemKeyInfo = function() return {} end,
  SendSearchQuery = function(k) searches[#searches + 1] = k.itemID end,
  GetNumCommoditySearchResults = function(id) return #market[id] end,
  GetCommoditySearchResultInfo = function(id, i) return { unitPrice = market[id][i][1], quantity = market[id][i][2] } end,
  StartCommoditiesPurchase = none, CancelCommoditiesPurchase = function() cancelled = cancelled + 1 end,
  ConfirmCommoditiesPurchase = function(id, n) inbox[#inbox + 1] = { kind = "buyer", id = id, n = n } end,
  GetAvailablePostCount = function(l) return bag[l.id] end, GetItemCommodityStatus = function() return 2 end,
  PostCommodity = function(l, _, n, unit) posted[#posted + 1] = { l.id, n, unit } add(l.id, -n) end }
GetInboxNumItems = function() return #inbox, #inbox end
GetInboxInvoiceInfo = function(i) local m = inbox[i] if m.kind ~= "expired" then return m.kind, "Item" .. m.id, nil, 0, 0, 0, 0, nil, nil, nil, m.n end end
GetInboxHeaderInfo = function(i) local m = inbox[i] return nil, nil, "AH", m.kind == "expired" and "Auction expired: x" or "x", m.kind == "seller" and 5 or 0, 0, 1, m.kind ~= "seller" and 1 or nil end
GetInboxItem = function(i) local m = inbox[i] if m.kind ~= "seller" then return "Item" .. m.id, m.id, nil, m.n end end
AutoLootMailItem = function(i) looted = i end
local function deliver() -- the server answers after the click
  while looted do
    local m, t = table.remove(inbox, looted), tickers[#tickers]
    looted = nil
    if m.kind ~= "seller" then add(m.id, m.n) end
    t.f(t)
  end
end

local g = {}
load(g, "Planner.lua") load(g, "Core.lua")
local C = g.Core
local function text() return C.NextStep().text end
fire("PLAYER_LOGIN")
eq(text(), "Make a plan", "starts with a plan")
profession = "Leatherworking" fire("TRADE_SKILL_LIST_UPDATE") profession = nil fire("TRADE_SKILL_CLOSE")
fire("MERCHANT_SHOW") fire("MERCHANT_CLOSED")
C.SetBudget(500000) C.Run()
eq(#C.Lines(), 1, "only the learned recipe is planned")
eq(C.Lines()[1].left, 100, "batch size")
has(text(), "Buy 100 Item2 from Trader Bob")

fire("MERCHANT_SHOW")
for _ = 1, 5 do has(text(), "Buy 20 Item2") C.Run() end
fire("MERCHANT_CLOSED") eq(bag[2], 100, "vendor materials")
has(text(), "Auction House to buy")

fire("AUCTION_HOUSE_SHOW")
has(text(), "Checking Item1") has(text(), "Checking Item1") eq(#searches, 1, "one lookup, not one per refresh")
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1)
has(text(), "Buy 200 Item1, 20000c") C.Run()
has(text(), "Getting final price") fire("COMMODITY_PRICE_UPDATED", 200, 40000)
eq(cancelled, 1, "a price jump cancels the purchase") eq(#inbox, 0, "nothing was bought")
text() fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1) C.Run() fire("COMMODITY_PRICE_UPDATED", 100, 20000)
has(text(), "Confirm 200 Item1") C.Run() C.Run() eq(#inbox, 1, "a double click confirms once")
fire("COMMODITY_PURCHASE_SUCCEEDED") fire("AUCTION_HOUSE_CLOSED")
has(text(), "mailbox")

fire("MAIL_SHOW") C.Run() deliver() eq(bag[1], 200, "materials collected") eq(next(NextGoldCharDB.mail), nil, "nothing awaited")
fire("MAIL_CLOSED") has(text(), "Open Leatherworking")
profession = "Leatherworking" fire("TRADE_SKILL_LIST_UPDATE") has(text(), "Craft 100 Item3")
casting = "x" has(text(), "Crafting...") casting = nil C.Run()
profession = nil fire("TRADE_SKILL_CLOSE") eq(bag[3], 100, "crafted") has(text(), "Auction House to post")

market[3] = { { 200, 5 } } fire("AUCTION_HOUSE_SHOW") text() fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3)
C.Run() eq(#posted, 0, "never posts below cost") fire("AUCTION_HOUSE_CLOSED")
market[3] = { { 990, 50 } } fire("AUCTION_HOUSE_SHOW") text() fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3)
has(text(), "Post 100 Item3 at 990c") C.Run()
eq(posted[1][2], 100, "posted in one click") eq(C.Lines()[1].toPost, 0, "nothing left to post") fire("AUCTION_HOUSE_CLOSED")

inbox = { { kind = "seller", id = 3, n = 60 }, { kind = "expired", id = 3, n = 40 } }
fire("MAIL_SHOW") C.Run() deliver() fire("MAIL_CLOSED")
eq(NextGoldDB.sales.Item3.sold, 60, "sales learned") eq(NextGoldDB.sales.Item3.expired, 40, "expiry learned")
eq(C.Lines()[1].toPost, 40, "expired goods are posted again")

-- a material that became too expensive shrinks the plan instead of being bought
bag = {} C.Lines()[1].toPost = 0 C.MakePlan() bag[2] = 500 market[1] = { { 500, 5000 } }
fire("AUCTION_HOUSE_SHOW") text() fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1) text()
eq(C.Lines()[1].left, 0, "plan shrank") eq(#inbox, 0, "nothing bought at a bad price")
-- a recipe with a long cooldown is planned once, whatever the market could take
market[1] = { { 100, 5000 } } bag = {}
GetSpellBaseCooldown = function() return 345600000 end
profession = "Leatherworking" fire("TRADE_SKILL_LIST_UPDATE") profession = nil fire("TRADE_SKILL_CLOSE")
C.SetBudget(100000) C.MakePlan() eq(C.Lines()[1].left, 1, "cooldown recipe planned once")
C.Skip(C.Lines()[1], true) C.MakePlan() eq(#C.Lines(), 0, "never suggest is respected")
print("all tests passed")
