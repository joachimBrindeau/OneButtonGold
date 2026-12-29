local G = ...
local eq = G.eq
G.start()
local S = G.ns.Sources
C_Reputation.GetFactionDataByID = function(id) if id == 7 then return { currentStanding = 3275 } end end
G.gold = 1200
eq(S.Have("f7"), 3275, "the character's absolute standing")
eq(S.Have("f8"), nil, "missing standing stays unknown")
eq(S.Have("g"), 1200, "copper held by the character")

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
