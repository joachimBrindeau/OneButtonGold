-- Exercises shared supply limits across the plan.
local G, P, F = ...
local eq = G.eq
local sale, recipe, find, chain, plan, follow = F.sale, F.recipe, F.find, F.chain, F.plan, F.follow
local p

-- limits hold for the whole plan
local two = { recipe(3, { 1, 1 }), recipe(4, { 6, 1 }), recipe(1, { 6, 1 }) }
local function shared(w) w.recipes = w.recipes or two w.prices = w.prices or { [3] = sale(1000), [4] = sale(1000), [6] = sale(50, w.ore) } return chain(nil, w) end
p = shared({ ore = 400 })
local casts = 0 for _, l in ipairs(p.lines) do if not l.part then casts = casts + l.left end end
eq(casts, 100, "a quarter of the ore, shared by both products")
eq(#shared({ recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }), recipe(1, { 6, 1 }) } }).lines, 3, "one line for a part that two products need")
eq(shared({ recipes = { recipe(3, { 6, 1 }, 1, 1), recipe(4, { 6, 1 }) }, prices = { [3] = sale(1100), [4] = sale(1000), [6] = sale(50) } }).lines[1].output, 4, "one craft of a better product does not come first")
shared({ budget = 6000 }) shared({ budget = 1000 })
local once = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }), recipe(1, { 6, 1 }, 10, 1) }
p = shared({ recipes = once }) eq(find(p, 1, true).left, 1, "a cooldown is used once")
casts = 0 for _, l in ipairs(p.lines) do if not l.part then casts = casts + l.left end end eq(casts, 10, "by both products together")
p = shared({ recipes = once, prices = { [1] = sale(100), [3] = sale(1000), [4] = sale(1000), [6] = sale(50) } })
assert(not find(p, 1, true) or find(p, 1, true).left <= 1, "a cooldown once, also when the rest can be bought")
eq(find(p, 3).left, 200, "bought instead, so the cooldown does not limit the product") eq(find(p, 4).left, 200, "nor the other one")

-- knowing a recipe that cannot make enough does not make the plan worse
local function known(r, ore)
  p = chain(nil, { recipes = { recipe(3, { 1, 2 }), r }, prices = { [1] = sale(100), [3] = sale(1000), [6] = sale(90, ore) } })
  return find(p, 3) and find(p, 3).left, find(p, 3) and find(p, 3).spend, p.profit -- what is left of the part may be sold too
end
local n0, spend0, profit0 = known() eq(n0, 200, "without the recipe")
for what, t in pairs({ ["one cast"] = { recipe(1, { 6, 1 }, 1, 1) }, ["one cast of ten"] = { recipe(1, { 6, 1 }, 10, 1) }, ["little ore"] = { recipe(1, { 6, 1 }), 400 } }) do
  local n, spend, profit = known(t[1], t[2])
  eq(n, n0, what .. ": as many") assert(profit >= profit0, what .. ": no less profit") assert(spend <= spend0, what .. ": no more gold")
end

-- what we own is used once
p = chain(90, { free = { [1] = 400 } }) eq(p.spend, 0, "enough of the material") eq(find(p, 1, true), nil, "none to make")
p = chain(90, { free = { [1] = 50 } }) eq(find(p, 1, true).left, 350, "only the rest is made") eq(p.spend, 350 * 90, "and paid")
p = chain(90, { free = { [6] = 50 } }) eq(p.spend, 350 * 90, "own ore")
shared({ free = { [6] = 60 } }) shared({ free = { [1] = 30, [6] = 60 } })

-- a material far below its usual price
local function bargain(now, median, price, w)
  w = w or {} w.recipes = w.recipes or { recipe(3, { 1, 1 }) }
  w.prices = w.prices or { [1] = sale(now, nil, median), [3] = sale(price) }
  return #plan(w).lines
end
eq(bargain(50, 200, 200), 0, "only pays at today's price") eq(bargain(50, 200, 300), 1, "also pays at the usual one")
eq(bargain(50, 60, 200), 1, "a small bargain is fine") eq(bargain(100, 50, 100), 0, "today's higher price counts")
eq(bargain(100, 50, 115), 0, "the gain is counted from today's higher price") eq(bargain(100, 50, 200), 1, "a low usual price is no obstacle")
eq(bargain(nil, nil, nil, { prices = { [1] = sale(100, nil, 900), [3] = sale(200) }, vendor = { [1] = 50 } }), 1, "a vendor's price does not change")
local viaOre = { recipe(3, { 1, 1 }), recipe(1, { 6, 1 }) }
eq(bargain(nil, nil, nil, { recipes = viaOre, prices = { [3] = sale(200), [6] = sale(50, nil, 200) } }), 0, "nor deeper in a chain")
local function tenfold(median) -- one craft of the part makes ten, and we need one
  return bargain(nil, nil, nil, { recipes = { recipe(3, { 1, 1 }), recipe(1, { 6, 1 }, 10) }, prices = { [3] = sale(150, 20), [6] = sale(50, nil, median) } })
end
eq(tenfold(200), 0, "one product must pay for all of a part at its usual price") eq(tenfold(60) > 0, true, "and it can")
eq(bargain(nil, nil, nil, { recipes = viaOre, prices = { [3] = sale(200), [6] = sale(50, nil, 200) }, free = { [1] = 1000 } }), 1, "but what we own and cannot sell is used up")
do -- a chain can still be tried when its usual price does not pay, in case the materials are already owned
  local prices = { [3] = sale(200, 50), [6] = sale(50, nil, 200) }
  local result = plan({ recipes = viaOre, prices = prices, budget = 100000,
    paid = function() error("a purchase refused at the usual price does not need its recorded cost") end })
  eq(#result.lines, 0, "do not buy for a chain that only pays at today's price")
end
do -- materials we own count at what selling them would bring
  -- Ten of Item1 are owned, at this price each.
  local function using(inputs, prices, paid, gold)
    local sales = {}
    for id, price in pairs(prices) do sales[id] = sale(price) end
    return plan({ recipes = { recipe(3, inputs) }, prices = sales, free = { [1] = 10 }, paid = function(id) return id == 1 and paid or nil end, budget = gold })
  end
  local function owned(price, material, paid)
    local p = using({ 1, 1 }, { [1] = material, [3] = price }, paid, 0)
    return p.lines[1] and p.lines[1].left or 0, p
  end
  local n, p = owned(200, 100, 100) eq(n, 10, "only what we own, without gold") eq(p.spend, 0, "nothing bought") eq(math.floor(p.profit + 0.5), 900, "what Earned will count: the price after the cut, less what they cost")
  eq(p.lines[1].unitCost, 100, "at what they cost")
  local _, cheap = owned(200, 100, 40) eq(math.floor(cheap.profit + 0.5), 1500, "bought cheaper than today: what was paid counts, as in Earned")
  eq(cheap.wage, p.wage, "what was paid does not change which plan is best")
  eq(owned(106, 100, 100), 10, "finished with a small gain") eq(owned(200, 220, 100), 0, "selling them brings more")
  eq(#plan({ recipes = { recipe(3, { 1, 1 }) }, prices = { [1] = sale(100), [3] = sale(90) }, vendor = { [1] = 10 }, free = { [1] = 10 }, budget = 0 }).lines, 1,
    "what a vendor sells for less is worth no more than that")
  p = plan({ recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }) }, prices = { [1] = sale(50, nil, 200), [3] = sale(200), [4] = sale(190) }, free = { [1] = 10 } })
  eq(p.spend, 0, "what the first product used up is not bought for the second at a price that will not last")
  eq(owned(150, 100, 180), 0, "paused below what they cost") eq(owned(200, 100, 180), 10, "until the price covers it")
  local function mixed(paid) return using({ 1, 1, 6, 1 }, { [1] = 50, [3] = 200, [6] = 50 }, paid, 1000).lines end -- Item6 must be bought
  local l = mixed(120)[1] eq(l and l.unitCost >= 120 and l.spend > 0, true, "the rest is bought when the price covers all of it, at what we paid")
  eq(#mixed(180), 0, "nothing is bought when it does not cover what we paid")
  -- A smaller batch can use the inexpensive stock without buying a dearer replacement.
  local r = recipe(3, { 1, 1, 6, 1 })
  local function withPaid(opps, recipes, prices, free, paid)
    local env = G.env({ recipes = recipes, unused = {}, prices = prices,
      free = function(id) return free[id] or 0 end, paid = function(id) return paid[id] end })
    return P.Plan(opps, env, 100000), env.unused
  end
  p = withPaid({ r }, nil, { [1] = sale(100), [3] = sale(108), [6] = sale(1) }, { [1] = 1, [6] = 2 }, { [1] = 100 })
  eq(p.lines[1].left, 1, "the already-owned craft still covers its floor") eq(p.spend, 0, "nothing bought for the larger batch")

  p = withPaid({ recipe(3, { 1, 1 }) }, nil, { [1] = sale(100), [3] = sale(1000, 100) }, { [1] = 1 }, { [1] = 180 })
  eq(p.lines[1].left, 2, "one from what we own, one bought") eq(p.lines[1].unitCost, 180, "both count at the dearest, as they look the same")

  -- A dear reagent in a part carries through to the product. A dear copy of the part itself does too.
  local product, part, subpart = recipe(3, { 1, 2 }), recipe(1, { 7, 1 }), recipe(7, { 6, 1 })
  local prices = { [3] = sale(350, 50), [6] = sale(100) }
  local parts = { [1] = { part }, [7] = { subpart } }
  p = withPaid({ product }, parts, prices, { [6] = 1 }, { [6] = 180 })
  eq(#p.lines, 0, "the recorded cost of the innermost reagent carries through both parts")
  p = withPaid({ product }, parts, prices, { [1] = 1 }, { [1] = 180 })
  eq(#p.lines, 0, "the recorded cost of the old part applies to the new part as well")

  -- The net at 385c covers the 350c recorded cost plus 10c of buying headroom,
  -- but not 370c when both copies of Item1 are recorded at the new 110c limit.
  local more = recipe(3, { 1, 2, 6, 1 })
  local same = { [1] = sale(100), [6] = sale(10), [3] = sale(385, 50) }
  p = withPaid({ more }, nil, same, { [1] = 1, [6] = 1 }, { [6] = 150 })
  eq(#p.lines, 0, "buying a dearer copy raises the recorded cost of both copies at the limit")
  same[3] = sale(390, 50)
  p = withPaid({ more }, nil, same, { [1] = 1, [6] = 1 }, { [6] = 150 })
  eq(p.spend, 100, "once both copies are covered, only the shortage costs more gold")

  -- Goods of the product we already have: the price check before buying counts their cost, so a plan must too.
  eq(P.Covers(100, 100, 0), true, "a sale that just covers the cost is no loss") eq(P.Covers(99, 100, 0), false, "one copper less is")
  local again = recipe(3, { 1, 1 })
  local function having(cost) return withPaid({ again }, nil, { [1] = sale(100), [3] = sale(125) }, {}, { [3] = cost }).lines end
  eq(having(105)[1].unitCost, 105, "new ones count at what the dearest cost") eq(#having(115), 0, "none when the price does not cover that")
  local _, reasons = withPaid({ product }, nil, { [1] = sale(100), [3] = sale(150) }, { [1] = 2 }, { [1] = 180 })
  eq(reasons[1], "Waits for a better price", "paid materials are left to wait, with their reason")
  _, reasons = withPaid({ product }, nil, { [1] = sale(110), [3] = sale(150) }, { [1] = 2 }, {})
  eq(reasons[1], "Selling it brings more", "unpaid materials retain their selling reason")
end
eq(bargain(nil, nil, nil, { recipes = viaOre, prices = { [3] = sale(200), [6] = sale(50, nil, 60) } }), 2, "a chain at a fair price")

-- few at the vendor, and goods we already have on sale
local function few(stock, need, ah, vendor)
  local w = { recipes = { recipe(3, { 1, need }) }, prices = { [1] = ah and sale(ah), [3] = sale(1000, 5000) }, vendor = { [1] = vendor or 100 }, stock = { [1] = stock } }
  local l = follow(w, plan(w), "vendor has " .. tostring(stock)).lines[1]
  return l and l.left, l and l.inputs[1].source
end
eq(few(nil, 1), 100, "no limit") eq(few(3, 1), 3, "only three in stock") eq(few(5, 2), 2, "two each") eq(few(0, 1), nil, "none in stock")
eq(select(2, few(nil, 1, 110)), "vendor", "a cheaper vendor without a limit")
do -- two ways to make Item3: the cheap one only once
  local once, often = recipe(3, { 1, 1 }, 1, 1), recipe(3, { 6, 1 })
  often.key, often.recipe = "often", 33
  local l = plan({ recipes = { once, often }, prices = { [3] = sale(1000, 5000) }, vendor = { [1] = 50, [6] = 100 } }).lines[1]
  eq(l.key, "often", "the way that gains more in total") eq(l.left, 100, "as often as the market takes")
end
local left, source = few(3, 1, 110) eq(left, 100, "the Auction House carries the plan") eq(source, "ah", "at its price")
do -- What a vendor has for resale does not add to what an AH check found for crafting.
  local material = sale(100, 500)
  material.supply = 5
  p = plan({ recipes = { recipe(3, { 1, 2 }), F.resale(1, 40) }, prices = { [1] = material, [3] = sale(420, 500) }, vendor = { [1] = 10 }, stock = { [1] = 40 }, budget = 10000 })
  eq(find(p, 3).left, 2, "only two crafts fit the five AH materials")
  eq(P.FromVendor(find(p, 1)), true, "resale counts against the vendor stock instead")
end
for _, t in ipairs({ { 0, 1, 34 }, { 20, 1, 14 }, { 34, 1 }, { 40, 1 }, { 20, 2, 24 } }) do -- a third of the budget, less what is on sale
  local l = plan({ recipes = { recipe(3, { 1, 1 }, t[2]) }, prices = { [3] = sale(1000, 10000) }, vendor = { [1] = 100 }, have = { [3] = t[1] }, budget = 10000 }).lines[1]
  eq(l and l.left, t[3], t[1] .. " on sale, " .. t[2] .. " per craft")
end

-- Making and buying the same material: what runs out is bought, and a dear product must not push out better ones.
do
  local function gain(w, what) local p = plan(w) follow(w, p, what) return p, math.floor(p.profit) end
  local p, profit = gain({ recipes = { recipe(1, { 3, 2 }), recipe(3, { 4, 2 }), recipe(4, { 6, 1 }) }, prices = { [1] = sale(1120, 1800), [4] = sale(80, 1100), [6] = sale(70, 100) } }, "too few to make them all")
  eq(find(p, 1).runs, 36, "bought instead of made") eq(find(p, 4, true), nil, "none of them made") eq(profit, 26784, "gain when bought")
  p, profit = gain({ budget = 100000, recipes = { recipe(3, { 5, 2, 6, 2 }), recipe(5, { 6, 1 }) }, prices = { [3] = sale(1520, 1300), [5] = sale(200, 200), [6] = sale(110, 100) } }, "both need the same material")
  eq(find(p, 3).runs, 12, "buying one leaves more of the other") eq(profit, 9968, "gain when bought, and from what is left")
  p, profit = gain({ budget = 10000, recipes = { recipe(3, { 4, 1, 7, 3 }, 3, 1), recipe(4, { 7, 2, 6, 2 }, 2), recipe(7, { 8, 1 }) },
    prices = { [3] = sale(720, 800), [4] = sale(400, 1800), [6] = sale(180, 400), [7] = sale(160, 300), [8] = sale(120, 600) } }, "one dear product or two")
  eq(find(p, 4) ~= nil, true, "both products fit") assert(profit >= 1892, "the better of the two plans, got " .. profit)
end

do -- a resale that balances pay for costs the way to its vendor, once with other goods from there
  local function far(way, paid, beside)
    local resale = { key = "v5", takes = { {} }, gives = P.Balances(5, 1), stock = 1,
      exchange = { cost = 100, seconds = 0, where = 9, chain = { peak = 100, claimed = {}, stops = { ["at 9"] = paid } } } }
    return find(plan({ recipes = { recipe(3, { 1, 1 }), resale }, prices = { [1] = sale(500), [3] = sale(2000), [5] = sale(30000) },
      vendor = beside and { [1] = 500 } or nil, seconds = function() return 1 end,
      errand = function(todo, kind, id, stops)
        local stop = (kind == "stop" or kind == "vendor") and "at 9"
        if stop and not (stops and stops[stop]) then todo[stop] = way end
      end }), 5)
  end
  eq(far(10) ~= nil, true, "a vendor nearby") eq(far(50000), nil, "too far for one resale")
  eq(far(50000, true) ~= nil, true, "the chain that earns its price goes there already")
  eq(far(50000, false, true) ~= nil, true, "other goods from there share the trip")
end

-- what earning a resale's price takes from our stock is no material for a craft too
local function claiming(held, craftPrice, resalePrice)
  local craft = recipe(3, { 1, 1 }, 1, 1)
  local resale = { key = "v5", takes = { {} }, gives = P.Balances(5, 1), stock = 1,
    exchange = { cost = 0, seconds = 0, costs = { { key = "c1", qty = 5 } }, chain = { peak = 0, claimed = { i1 = 1, c1 = 0 } } } }
  return plan({ recipes = { craft, resale }, prices = { [1] = sale(100), [3] = sale(craftPrice), [5] = sale(resalePrice) }, free = { [1] = held } })
end
for _, t in ipairs({ -- held, the price of the craft and of the resale, then what the plan spends
  { 1, 2000, 3000, 100, "the resale takes the held item and the craft still pays", "so the craft buys its own" },
  { 1, 3000, 2000, 100, "a resale whose input the craft took still pays", "with the price of another one" },
  { 2, 2000, 3000, 0, "enough for both", "and nothing to buy" },
}) do
  p = claiming(t[1], t[2], t[3])
  eq(#p.lines, 2, t[5]) eq(p.spend, t[4], t[6])
end
p = claiming(1, 3000, 110)
eq(#p.lines, 1, "but not when that costs more than it brings")
eq(p.lines[1].output, 3, "the better product keeps it")
