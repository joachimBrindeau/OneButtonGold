local G = ...
local eq = G.eq
G.start()
local S = G.ns.Sources
C_Reputation.GetFactionDataByID = function(id) if id == 7 then return { currentStanding = 3275 } end end
G.gold = 1200
eq(S.Have("f7"), 3275, "the character's absolute standing")
eq(S.Have("f8"), nil, "missing standing stays unknown")
eq(S.Have("g"), 1200, "copper held by the character")
eq(S.Have("c8"), nil, "missing currency stays unknown")

do
  local X, P = G.ns.Exchanges, G.ns.Planner
  X.Ready, X.Missing = function() return true end, function() end
  local currency = C_CurrencyInfo.GetCurrencyInfo
  C_CurrencyInfo.GetCurrencyInfo = function(id)
    if id ~= 3 then return { quantity = id == 1 and 5 or 0, maxQuantity = 0 } end
  end
  X.Add({ id = "u7", by = { use = 7 }, takes = { { { key = "c1", qty = 5 } } }, gives = { { key = "c2", qty = 1 } } })
  X.Add({ id = "u8", by = { use = 8 }, takes = { { { key = "c3", qty = 1 } } }, gives = { { key = "c4", qty = 1 } } })
  X.Add({ id = "u9", by = { use = 9 }, takes = { {} }, gives = { { key = "c3", qty = 1 } } })
  local earn, have = X.Quote(0)
  local first = { id = 1, benefit = 100, way = { cost = 0, costs = { { key = "c1", qty = 5 } } } }
  local second = { id = 2, way = { cost = 0, costs = { { key = "c2", qty = 1 } } } }
  assert(P.PriceWay(second.way, have, earn), "the source can use the starting balance")
  P.ShareBalances({ first, second }, { have = have }, function(c, left)
    local priced = P.PriceWay(c.way, left, earn)
    if c == second then eq(priced, nil, "a cached quote cannot spend the points already allocated") end
    return priced
  end)
  local priced, why = P.PriceWay({ cost = 0, costs = { { key = "c4", qty = 1 } } }, have, earn)
  eq(priced, nil, "a recursive quote cannot replace an unreported balance")
  eq(why, "Unknown balance for c3", "the quote names the unreported input")
  X.Clear()
  C_CurrencyInfo.GetCurrencyInfo = currency
end

local X = G.ns.Exchanges
X.Add({ id = "u101", by = { use = 101 }, takes = { { { key = "i101", qty = 1 }, { key = "i102", qty = 20 } },
  { { key = "i101", qty = 1 }, { key = "i103", qty = 10 } } }, gives = { { key = "i104", qty = 1 } }, limits = {} })
X.Add({ id = "v105:2", by = { vendor = { 2 }, item = 105 }, takes = { { { key = "c901", qty = 5 } } },
  gives = { { key = "i105", qty = 1 } }, limits = {} })
X.Add({ id = "v106:2", by = { vendor = { 2 }, item = 106 }, takes = { { { key = "c901", qty = 5 } } },
  gives = { { key = "i106", qty = 1 } }, limits = {}, bound = true })
local found = {}
for _, item in ipairs(S.Wanted({})) do found[item] = (found[item] or 0) + 1 end
for id = 101, 105 do eq(found[id], 1, "scan each known exchange item once") end
eq(found[106], nil, "skip bound goods bought with currency")
eq(found[901], nil, "a currency is not an auction item")

local function resale(ask, bound)
  local C = G.start()
  X = G.ns.Exchanges
  X.Ready, X.Missing = function() return true end, function() end
  C_CurrencyInfo.GetCurrencyInfo = function() return { quantity = 0, maxQuantity = 0 } end
  G.ns.Nearest = function() return { name = "Seller", continent = 1, at = { x = 0, y = 0 } } end
  X.Add({ id = "u101", by = { use = 101 }, takes = { { { key = "i101", qty = 1 } } },
    gives = { { key = "c901", qty = 5 } } })
  X.Add({ id = "v105:2", by = { vendor = { 2 }, item = 105 }, place = { 2 }, bound = bound,
    takes = { { { key = "c901", qty = 5 } } }, gives = { { key = "i105", qty = 1 } } })
  G.scan["101"], G.scan["105"] = 100, ask
  G.items[105] = true
  C.MakePlan(true)
  for _ = 1, 4 do G.frameEnds() end
  return G.ns.Line(105)
end
local line = resale(1000)
eq(line and line.unitCost, 100, "resale covers the gold for its currency")
eq(resale(90), nil, "what sells for less than earning costs stays out")
eq(resale(1000, true), nil, "bound goods stay out even when listed as profitable")

local function contested(replace)
  local C = G.start()
  local ns = G.ns
  local points = 5
  ns.Exchanges.Ready, ns.Exchanges.Missing = function() return true end, function() end
  ns.Sources.Have = function(key) return key == "c1" and points or key == "c2" and 1 or 0 end
  C_CurrencyInfo.GetCurrencyInfo = function() return { quantity = points, maxQuantity = 0 } end
  local price = { key = "c1", qty = 5 }
  local sale = { cost = 0, costs = { price }, seconds = 0 }
  local lesson = { recipe = 50, cost = 0, costs = { price }, seconds = 0 }
  ns.Worthwhile.Options = function(_, _, _, earn, have)
    local learn = ns.Planner.PriceWay(lesson, have, earn)
    return learn and { { offer = lesson, learn = learn } } or {}
  end
  ns.Planner.Learn = function(_, options)
    local learn = options[1] and options[1].learn
    if learn then learn.worth = replace and 10000 or 100 end
    return { learn }
  end
  ns.Sources.Opportunities = function(earn, have)
    local function resaleOption(id, offer)
      return { key = "v" .. id, kind = "exchange", output = id, yield = 1, stock = 1, inputs = {},
        offer = offer, exchange = assert(ns.Planner.PriceWay(offer, have, earn)) }
    end
    local out = { resaleOption(5, sale) }
    if replace then out[2] = resaleOption(6, { cost = 0, costs = { { key = "c2", qty = 1 } }, seconds = 0 }) end
    return out, {}
  end
  if not replace then
    ns.Exchanges.Add({ id = "u7", by = { use = 7 }, takes = { { { key = "i7", qty = 1 } } }, gives = { price } })
  end
  G.items[5], G.items[6], G.scan["5"], G.scan["6"], G.scan["7"] = true, true, 2000, 1000, 40
  C.MakePlan(true)
  for _ = 1, 4 do G.frameEnds() end
  if replace then
    eq(ns.Line(5), nil, "the resale cannot reuse the lesson's points")
    assert(ns.Line(6), "the second plan can sell the uncontested runner-up")
    return
  end
  eq(ns.char.learn[1] and ns.char.learn[1].cost, 40, "the resale gets the held balance first")
  ns.Worthwhile.Refresh()
  for _ = 1, 4 do G.frameEnds() end
  eq(ns.char.learn[1] and ns.char.learn[1].cost, 40, "the same balance keeps the adopted allocation")
  points = 10
  ns.Worthwhile.Refresh()
  for _ = 1, 4 do G.frameEnds() end
  eq(ns.char.learn[1] and ns.char.learn[1].cost, 0, "new points may pay for the lesson")
end
contested()
contested(true)
