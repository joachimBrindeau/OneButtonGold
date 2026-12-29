local G = ...
local eq = G.eq
do
  local ns = { Exchanges = {}, Planner = {} }
  assert(loadfile(G.path("src/Data/Exchanges/Quotes.lua")))("OneButtonGold", ns)
  ns.Sources = { Have = function() return 7 end }
  local _, have = ns.Exchanges.Quote(0)
  eq(have("c1"), 7, "balance reads wait for sources to load")
end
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
  local quotes, pauses, run, pause = 0, 0, P.Earn, G.ns.Pause
  P.Earn = function(...) quotes = quotes + 1 return run(...) end
  G.ns.Pause = function() pauses = pauses + 1 return pause() end
  local earn, have = X.Quote(0)
  local first = { id = 1, benefit = 100, way = { cost = 0, costs = { { key = "c1", qty = 5 } } } }
  local second = { id = 2, way = { cost = 0, costs = { { key = "c2", qty = 1 } } } }
  assert(P.PriceWay(second.way, have, earn), "the source can use the starting balance")
  P.ShareBalances({ first, second }, { have = have }, function(c, left)
    local priced = P.PriceWay(c.way, left, earn)
    if c == second then eq(priced, nil, "a cached quote cannot spend the points already allocated") end
    return priced
  end)
  second.benefit = 100
  first.benefit = 1
  local used = P.ShareBalances({ first, second }, { have = have }, function(c, left)
    local priced = P.PriceWay(c.way, left, earn)
    if c == first then eq(priced, nil, "the chain already uses the held points") end
    return priced
  end)
  eq(used.c1, 5, "reserve the chain's starting stock")
  eq(used.c2, 0, "the chain's reward is not starting stock")
  eq(quotes, 4, "quote each changed balance and the now-unfunded direct price once")
  local before = pauses
  assert(P.PriceWay(second.way, have, earn))
  eq(quotes, 4, "a repeated quote reuses the saved chain and its claims")
  eq(pauses, before, "reusing the saved chain does not search for steps again")
  P.Earn, G.ns.Pause = run, pause
  local priced, why = P.PriceWay({ cost = 0, costs = { { key = "c4", qty = 1 } } }, have, earn)
  eq(priced, nil, "a recursive quote cannot replace an unreported balance")
  eq(why, "Unknown balance for currency 3", "the quote describes the unreported input")
  X.Clear()
  C_CurrencyInfo.GetCurrencyInfo = currency
end

do
  G.start()
  local ns = G.ns
  ns.Exchanges.Ready, ns.Exchanges.Missing = function() return true end, function() end
  local line = { key = "v5", left = 1, exchange = { claimed = { i7 = 1, c1 = 2 } } }
  local plan = ns.Planner.NewPlan({ line })
  ns.char.plan = plan
  G.bag[7] = 2
  ns.Exchanges.Add({ id = "u7", by = { use = 7 }, takes = { { { key = "i7", qty = 1 } } }, gives = {} })
  assert(ns.Deliveries.Set({ steps = { { id = "u7", alt = 1, runs = 1 } }, buys = {} }, { line = line.key }))
  eq(ns.KeptAside(7), 1, "the resale delivery already holds one item")
  local stock, currency
  ns.Worthwhile.Options = function(_, _, _, _, have, claims)
    stock = ns.PaymentView({ costs = { { key = "i7", qty = 1 } } }, have, claims)("i7")
    currency = claims.c1
    return {}
  end
  ns.Planner.Learn = function() return {}, {} end
  ns.Worthwhile.Score(plan, {}, { wage = 0 }, 0)
  for _ = 1, 4 do G.frameEnds() end
  eq(stock, 1, "lesson refresh counts the active resale hold only once")
  eq(currency, 2, "the item hold does not cover currency claims")
  ns.Exchanges.Clear()
end

local X = G.ns.Exchanges
S = G.ns.Sources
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

do
  local C = G.start()
  local P = G.ns.Planner
  local offer = { recipe = 6, cost = 0, costs = { { key = "c901", qty = 1 } } }
  local learn = assert(P.PriceWay(offer, function() return 1 end))
  learn.worth = 100
  P.Learn = function() return { learn }, {} end
  local reads = 0
  local lessons = C.ShareLessons({}, { { offer = offer, learn = learn } }, {}, 0, nil, function(key)
    eq(key, "c901", "read the selected lesson's payment")
    reads = reads + 1
  end)
  eq(reads, 2, "check the held payment before requoting the lesson")
  eq(#lessons, 0, "an unreported balance cannot fund a previously priced lesson")
end

local function resale(ask, bound, budget, rebate, gone, held)
  local C = G.start()
  X = G.ns.Exchanges
  X.Ready, X.Missing = function() return true end, function() end
  C_CurrencyInfo.GetCurrencyInfo = function() return { quantity = 0, maxQuantity = 0 } end
  G.ns.Nearest = function() return { name = "Seller", continent = 1, at = { x = 0, y = 0 } } end
  local gives = { { key = "c901", qty = 5 } }
  if rebate then gives[2] = { key = "g", qty = rebate } end
  X.Add({ id = "u101", by = { use = 101 }, takes = { { { key = "i101", qty = 1 } } }, gives = gives })
  X.Add({ id = "v105:2", by = { vendor = { 2 }, item = 105 }, place = { 2 }, bound = bound,
    takes = { { { key = "c901", qty = 5 } } }, gives = { { key = "i105", qty = 1 } } })
  G.scan["101"], G.scan["105"] = 100, ask
  if gone then
    local price = G.ns.Sources.Price
    G.ns.Sources.Price = function(id)
      local seen = price(id)
      if id == 101 and seen then seen.supply = 0 end
      return seen
    end
  end
  G.items[105], G.bag[101] = true, held
  if budget then C.Budget = function() return budget end end
  if held then
    G.items[106], G.scan["106"] = true, 110
    G.ns.db.vendor[106] = { price = 100, who = "Seller" }
    local new = G.ns.Planner.NewLine
    G.ns.Planner.NewLine = function(...)
      local l = new(...)
      if not l.exchange then return l end
      local quote = l.exchange
      l.exchange = nil
      return setmetatable(l, {
        __index = function(_, key) if key == "exchange" then return quote end end,
        __newindex = function(t, key, value)
          if key == "exchange" then
            assert(debug.getinfo(2, "S").short_src:match("src/Planner/Lines.lua$"), "only Lines.lua may change the line's quote")
            quote = value
          else rawset(t, key, value) end
        end,
      })
    end
  end
  local adopted, atAdoption
  G.ns.Deliveries.Adopted = function() adopted, atAdoption = true, G.ns.Line(105) end
  C.MakePlan(true)
  for _ = 1, 4 do G.frameEnds() end
  local current = G.ns.Line(105)
  eq(adopted, true, "plan adoption reconciles the delivery owner")
  eq(atAdoption, current, "the new line is installed before reconciling")
  return current
end
local line = resale(1000)
eq(line and line.unitCost, 100, "resale covers the gold for its currency")
eq(line.exchange.claimed.i101, nil, "a bought delivery input was not held")
eq(resale(90), nil, "what sells for less than earning costs stays out")
eq(resale(1000, true), nil, "bound goods stay out even when listed as profitable")
eq(resale(1000, false, nil, nil, true), nil, "an earning chain cannot buy an input the last scan did not find")
eq(resale(1000, false, 50, 90), nil, "a later rebate cannot pay for the first purchase")
line = resale(1000, false, 300, 90)
eq(line and line.unitCost, 10, "with enough cash the resale uses the net cost")
line = resale(1000, false, nil, nil, false, 1)
eq(line and line.exchange.claimed.i101, 1, "an unquoted vendor opportunity does not disrupt the resale's starting claim")
eq(line.exchange.claimed.c901, 0, "the resale does not reserve the points it will earn")

do
  local function named(key) return "Test Mark " .. key end
  local way = { cost = 0, costs = { { key = "c901", qty = 1 } } }
  local priced, why = G.ns.Planner.PriceWay(way, function() end, nil, named)
  eq(priced, nil, "an unknown balance closes the way")
  eq(why, "Unknown balance for Test Mark c901", "and the reason names the balance, as the route shows it")
end

do
  local learns, plans = 0, 0
  local C = G.start(false, function(ns)
    ns.Exchanges.Ready, ns.Exchanges.Missing = function() return true end, function() end
    ns.Worthwhile.Options = function() return {} end
    local plan = ns.Planner.Plan
    ns.Planner.Plan = function(...) plans = plans + 1 return plan(...) end
    ns.Planner.Learn = function() learns = learns + 1 return {}, {} end
  end)
  C.MakePlan(true)
  for _ = 1, 4 do G.frameEnds() end
  eq(plans, 1, "no balance is contested, so there is no rerun")
  eq(learns, 1, "lessons are scored once when neither lessons nor resales ask for balances")
  learns = 0
  C.RefreshLessons()
  for _ = 1, 4 do G.frameEnds() end
  eq(learns, 1, "refresh scores once when nothing asks for balances")
end

local function contested(replace)
  local points = 5
  local ns
  local learns, plans = 0, 0
  local function setup(addon)
    ns = addon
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
    local runPlan = ns.Planner.Plan
    ns.Planner.Plan = function(...) plans = plans + 1 return runPlan(...) end
    ns.Planner.Learn = function(_, options)
      learns = learns + 1
      local learn = options[1] and options[1].learn
      if learn then learn.worth = replace and 10000 or 100 end
      return { learn }, {}
    end
    ns.Sources.Opportunities = function(earn, have)
      local function resaleOption(id, offer)
        return { key = "v" .. id, takes = { {} }, gives = ns.Planner.Balances(id, 1), stock = 1,
          offer = offer, exchange = assert(ns.Planner.PriceWay(offer, have, earn)) }
      end
      local out = { resaleOption(5, sale) }
      if replace then
        out[2] = resaleOption(6, sale)
        out[3] = resaleOption(8, { cost = 0, costs = { { key = "c2", qty = 1 } }, seconds = 0 })
      end
      return out, {}
    end
    if not replace then
      ns.Exchanges.Add({ id = "u7", by = { use = 7 }, takes = { { { key = "i7", qty = 1 } } }, gives = { price } })
    end
  end
  local C = G.start(false, setup)
  G.items[5], G.items[6], G.scan["5"], G.scan["6"], G.scan["7"] = true, true, 2000, 1000, 40
  G.items[8], G.scan["8"] = true, 800
  C.MakePlan(true)
  for _ = 1, 4 do G.frameEnds() end
  assert(learns <= 3, "making one plan scores lessons at most three times")
  if replace then
    eq(ns.Line(5), nil, "the resale cannot reuse the lesson's points")
    eq(ns.Line(6), nil, "the second resale also loses the contested balance")
    assert(ns.Line(8), "the second plan can sell the uncontested third choice")
    eq(plans, 2, "three resale candidates require only one rerun")
    return
  end
  eq(ns.char.learn[1] and ns.char.learn[1].cost, 40, "the resale gets the held balance first")
  local adopted
  ns.Deliveries.Adopted = function(ways) adopted = ways end
  learns = 0
  ns.Worthwhile.Refresh()
  for _ = 1, 4 do G.frameEnds() end
  eq(ns.char.learn[1] and ns.char.learn[1].cost, 40, "the same balance keeps the adopted allocation")
  assert(adopted and adopted == ns.char.learn, "reconcile the lesson owner against the newly scored list")
  assert(learns <= 2, "refresh scores lessons at most twice")
  points = 10
  ns.Worthwhile.Refresh()
  for _ = 1, 4 do G.frameEnds() end
  eq(ns.char.learn[1] and ns.char.learn[1].cost, 0, "new points may pay for the lesson")
  points = 5
  C.RefreshLessons()
  for _ = 1, 4 do G.frameEnds() end
  local before = ns.char.learn[1]
  eq(before and before.cost, 40, "reduced points leave the resale's allocation intact")
  C = G.login(false, setup)
  eq(ns.Line(5).exchange.claimed.c1, 5, "the resale retains its allocation on reload")
  learns = 0
  C.RefreshLessons()
  for _ = 1, 8 do G.frameEnds() end
  local after = ns.char.learn[1]
  eq(after and after.cost, before.cost, "an actual refresh after reload leaves the same lesson price")
  eq(after.recipe, before.recipe, "the same recipe remains worthwhile")
  assert(learns > 0 and learns <= 2, "reload refresh scores lessons at most twice")
end
contested()
contested(true)
