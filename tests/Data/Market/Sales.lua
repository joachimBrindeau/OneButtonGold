-- Exercises how sales history affects planning.
local G, S = ...
local eq, has = G.eq, G.has
local text, line, why, plan, flip = S.text, S.line, S.why, S.plan, S.flip
local C

flip() OneButtonGoldDB.sales["PvP Horde"].Item5 = { sold = 0, expired = 10, priced = 0, at = G.clock, since = G.clock } S.planned() eq(line().left, 50, "did not sell")
OneButtonGoldDB.sales["PvP Horde"].Item5 = { sold = 60, expired = 0, priced = 0, at = G.clock, since = G.clock } S.planned() eq(line().left, 120, "sold well")
flip() G.learn() G.days = 4 eq(S.planned(), 0, "too little history") eq(why("Learning prices: day 4 of 5"), true, "says how far") eq(why("Visit the Auction House once a day"), true, "and what to do") eq(why("Scan at"), false, "the scan is recent")

---------------------------------------------------------------- own sales, running auctions and stock elsewhere
do
  local DAY = 24 * 3600
  local function left() C.MakePlan() return line() and line().left end
  local function sales(s) C = flip() C.SetLimit(1000000) s.at = s.at or G.clock OneButtonGoldDB.sales["PvP Horde"].Item5 = s end
  sales({ sold = 80, expired = 0, priced = 0 }) eq(left(), 160, "sold today")
  G.clock = G.clock + 14 * DAY eq(left(), 100, "half after 14 days, so the listings lead") eq(left(), 100, "reading does not fade it again")
  G.clock = G.clock - 7 * DAY eq(left(), 113, "a week fades less")
  sales({ sold = 80, expired = 40, priced = 0 }) left() G.clock = G.clock + 14 * DAY G.fire("MERCHANT_CLOSED")
  G.inbox = { { kind = "seller", id = 5, n = 60 }, { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_SHOW") C.Run() G.deliver()
  eq(OneButtonGoldDB.sales["PvP Horde"].Item5.sold, 100, "a new sale adds to the faded number") eq(OneButtonGoldDB.sales["PvP Horde"].Item5.expired, 24, "so does an expiry")

  sales({ sold = 80, expired = 0, priced = 0 }) OneButtonGoldCharDB.listed[5] = 60 eq(left(), 100, "running auctions are goods we have")
  OneButtonGoldCharDB.listed[5] = 160 eq(left(), nil, "enough on sale")
  for _, where in ipairs({ "bag", "bank", "mail" }) do
    sales({ sold = 80, expired = 0, priced = 0 }) if where == "mail" then OneButtonGoldCharDB.mail[5] = 60 else G[where][5] = 60 end
    eq(left(), 100, "goods we have, wherever they are: " .. where)
  end
  C = flip() C.SetLimit(10000) eq(left(), 68, "a third of the budget") OneButtonGoldCharDB.listed[5] = 20 eq(left(), 48, "goods on sale use up a part of it")

  for where, spend in pairs({ nowhere = 25000, bank = 5000, mail = 5000 }) do
    C = G.start() G.learn() G.meetMerchant()
    if where == "bank" then G.bank[1] = 200 elseif where == "mail" then OneButtonGoldCharDB.mail[1] = 200 end
    C.MakePlan() eq(OneButtonGoldCharDB.plan.spend, spend, "materials: " .. where) eq(line().unitCost, 250, "they still have their value: " .. where)
  end

  C = G.start() G.learn() G.goods = { { id = 1, price = 90, stock = 3 }, { id = 2, price = 50, stock = -1 } } plan() -- a vendor with a few of them
  eq(line().left, 100, "planned at the Auction House") eq(line().inputs[1].source, "ah", "from there") eq(line().inputs[1].unit, 100, "at its price")
  has(text(), "Buy 3 Item1, 270c")
  C = G.start() G.learn() G.goods = { { id = 3, price = 50, stock = 3 }, { id = 2, price = 50, stock = -1 } } plan()
  eq(line().key, "r77", "making many gains more than reselling three") eq(line().left, 100, "all of them")
end

---------------------------------------------------------------- our own sales
do
  -- Item3 costs 200 to make, lists at 1000 today and at 600 on its low days.
  local P = G.planner()
  local function own(sold, expired, unit, now)
    return P.Plan({ { key = "r3", recipe = 1, takes = { { { key = "i" .. 1, qty = 1 } } }, gives = { { key = "i" .. 3, qty = 1 } } } }, G.env({
      sales = function() return sold, expired, unit, unit and sold or 0 end, deposit = function() return 0 end, vendor = function() return 200 end,
      prices = { [3] = { now = now or 1000, low = 600, median = 700, days = 9, listed = 5000 } } }), 1e6).lines[1]
  end
  eq(own(0, 0).price, 600, "no sales: the low days") eq(own(50, 0, 800).price, 800, "proven at 800")
  eq(own(50, 0, 800, 500).price, 500, "never above today's price") eq(own(50, 0, 210), nil, "our real price does not pay")
  local all, some = own(50, 0, 800), own(50, 40, 800)
  assert(some.profit / some.left < all.profit / all.left, "goods that often expire promise less")
  assert(own(0, 0).profit > 0, "no sales yet: nothing held against it")

  C = G.start() G.learn()
  local function sell(n, bid, nocount)
    G.inbox = { { kind = "seller", id = 3, n = n, bid = bid, nocount = nocount, cash = math.floor((bid or 0) * 0.95) } }
    if not bid then G.inbox[1].cash = nil end
    G.fire("MAIL_SHOW") C.Run() G.deliver() G.closeMail()
    return OneButtonGoldDB.sales["PvP Horde"].Item3
  end
  local r = sell(20, 20 * 900) eq(r.sold, 20, "sold") eq(r.unit, 900, "price of one, before the cut")
  eq(sell(20, 20 * 700).unit, 800, "the average") eq(sell(10).unit, 800, "a mail without a price changes nothing")
  eq(sell(20, 18000, true).unit, 800, "no count: the total is not the price of one") eq(next(OneButtonGoldCharDB.paid), nil, "a sale is not a purchase")
  local function price() C.MakePlan() return line().price end
  G.scan["3"] = 850 G.meetMerchant() eq(price(), 800, "the plan uses it")
  OneButtonGoldDB.sales["PvP Horde"].Item3 = { sold = 40, expired = 2, priced = 0, at = G.clock, since = G.clock } eq(price(), 850, "a record from before prices still works")
  OneButtonGoldDB.sales["PvP Horde"].Item3 = { sold = 40, expired = 0, priced = 0, at = G.clock, since = G.clock } eq(sell(1, 700).sold, 41, "all sales count for demand")
  eq(price(), 850, "one sale with a price is not enough") sell(9, 9 * 700) eq(price(), 700, "ten are")
  OneButtonGoldDB.sales["PvP Horde"].Item3 = nil sell(20, 20 * 900) sell(10) eq(sell(10, 10 * 600).unit, 800, "by how many were sold at each price")
  OneButtonGoldDB.sales["PvP Horde"].Item3 = { sold = 10, expired = 0, unit = 700, priced = 10, at = G.clock, since = G.clock } eq(price(), 700, "ten recent ones")
  G.clock = G.clock + 14 * 24 * 3600 eq(price(), 850, "after two weeks they count for five")
  eq(sell(1, 700).since, G.clock - 14 * 24 * 3600, "since the first we know of") eq(sell(1, 700).since, G.clock - 14 * 24 * 3600, "which stays")

  local function viaPart(expired) -- Item3 from Item1, which we make from Item6 at 200
    local l = P.Plan({ { key = "r3", recipe = 1, takes = { { { key = "i" .. 1, qty = 1 } } }, gives = { { key = "i" .. 3, qty = 1 } } } }, G.env({
      recipes = { { { key = "r1", recipe = 1, takes = { { { key = "i" .. 6, qty = 1 } } }, gives = { { key = "i" .. 1, qty = 1 } } } } },
      sales = function() return 49, expired, nil, 0 end, deposit = function() return 0 end, vendor = function(id) return id == 6 and 200 or nil end,
      prices = { [3] = { now = 600, low = 600, median = 600, days = 9, listed = 5000 } } }), 1e6).lines
    eq(#l, 2, "a part and a product") return math.floor(l[2].profit / l[2].left + 0.5)
  end
  eq(viaPart(0), 370, "all sold") eq(viaPart(50), 185, "half sold, with a material we make")
end

---------------------------------------------------------------- the region's sale rate, from TradeSkillMaster
do
  local P = G.planner()
  eq(P.Share(0, 0), 1, "no rate: all sell") eq(P.Share(49, 50), 0.5, "until some expire")
  eq(P.Share(0, 0, 0.3), 0.3, "the rate at first") eq(P.Share(10, 0, 0.5), 0.75, "half ours after ten") assert(P.Share(990, 0, 0.1) > 0.99, "then ours alone")
  -- Where the daily sales are known, the size of the batch decides, and our own past counts for little.
  local function part(qty, sold, expired) return P.Share(sold or 0, expired or 0, 0.5, qty, 100) end
  eq(part(100), 0.5, "a whole day of sales: half") assert(part(10) > 0.9 and part(400) < 0.21, "small batches sell, large ones do not")
  assert(part(100, 5000) < 0.62, "also of goods that sold well before") eq(part(100, 5000), part(100, 50), "however many") assert(part(100, 0, 50) < part(100), "expired goods lower it")
  eq(P.ShareOfMore(0, 100, part), 0.5, "nothing on sale yet") assert(P.ShareOfMore(100, 100, part) < 0.5, "less when some are on sale")
  eq(P.ShareOfMore(0, 1, function(qty) return P.Share(0, 0, 0.5, qty, 0) end), 0, "nothing sells in a day")

  C = G.start() G.learn() G.meetMerchant()
  G.ns.Planner.PROFILES[1].days = nil -- as in the base: this is about the sales, not about the profile
  -- Like the real one: whole numbers, and nothing for zero.
  local rate, asked, daily, lookups = nil, nil, 500, {}
  local function api(source, item)
    asked = item
    if source == "DBRegionMarketAvg" then return rate and 900 end
    if source == "DBRegionSoldPerDay * 1000" then lookups[item] = (lookups[item] or 0) + 1 return daily > 0 and daily * 1000 or nil end
    eq(source, "DBRegionSaleRate * 1000", "in thousandths")
    return rate and rate > 0 and math.floor(rate * 1000 + 0.5) or nil
  end
  local function planned(r, sales)
    rate, OneButtonGoldCharDB.plan, OneButtonGoldDB.sales["PvP Horde"].Item3 = r, nil, sales C.MakePlan()
    local l = line() if l then return l.left, l.profit / l.left end
  end
  C_AuctionHouse.CalculateCommodityDeposit = function() end -- the game does not tell
  local all, each = planned()
  TSM_API = { GetCustomPriceValue = api }
  local n, gain = planned() eq(n, all, "TradeSkillMaster without data changes nothing") eq(gain, each, "nor the gain") has(asked, "i:")
  lookups = {} n, gain = planned(0.5) eq(lookups[asked], 1, "asked once per plan, however many batches are tried")
  eq(n, 100, "a fifth of what sells in a day") eq(math.floor(gain / each * 6 + 0.5), 5, "of which five in six should sell")
  daily = 200 eq(planned(0.5), 40, "fewer when fewer sell, however many are listed") daily = 0 eq(planned(0.5), nil, "none when hardly any sell: the gold would wait too long")
  eq(planned(0.5, { sold = 60, expired = 0, priced = 0, at = G.clock, since = G.clock }), 12, "unless we sell them here: a fifth of a day too")
  eq(planned(0.5, { sold = 60, expired = 0, priced = 0, at = G.clock, since = G.clock - 14 * 24 * 3600 }), 1, "fewer when those took two weeks")
  eq(planned(0), nil, "what never sells is not made") eq(planned(0, { sold = 60, expired = 0, priced = 0, at = G.clock, since = G.clock }), 12, "unless we do sell it") daily = 500
  OneButtonGoldDB.deposit[3] = 50 local _, less = planned(0.5) eq(math.floor((gain - less) * 6 + 0.5), 50, "one in six loses its deposit")
  TSM_API = nil

  -- Without the region's figures: what is usual for so many listings.
  local S = G.ns.Sources
  S.UsualSales = G.usualSales
  local few, fewDaily = S.UsualSales(1) local many, manyDaily = S.UsualSales(5000)
  assert(few < 0.2 and fewDaily < 0.1, "goods with one listing hardly sell") assert(many > few and many < 1 and manyDaily > 500, "goods with many do")
  eq(S.SaleRate(3), many, "from our own scan") eq(S.SoldPerDay(3), manyDaily, "how many a day too") eq(S.SaleRate(999), nil, "unknown without a price") eq(S.SoldPerDay(999), nil, "not none a day")
  TSM_API = { GetCustomPriceValue = api } rate, daily = 0.5, 200
  eq(S.SaleRate(3), 0.5, "the region's rate comes first") eq(S.SoldPerDay(3), 200, "and its daily sales")
  TSM_API = nil
end
