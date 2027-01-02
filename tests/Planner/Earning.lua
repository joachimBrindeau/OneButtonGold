local G, P = ...
local eq = G.eq

local function amount(key, qty) return { key = key, qty = qty } end
local function earn(key, qty, records, prices, change)
  local env = {
    giving = function(balance)
      local out = {}
      for _, r in ipairs(records) do
        for _, g in ipairs(r.gives) do if g.key == balance then out[#out + 1] = r break end end
      end
      return out
    end,
    have = function() return 0 end,
    price = function(id)
      local unit = prices[id]
      if unit then return { now = unit, median = unit, listed = 100000 } end
    end,
    recipes = {}, skip = {}, vendor = function() end, seconds = function() end,
    open = function() return true end,
    left = function() return math.huge end,
    room = function() return math.huge end,
    exchangeTime = function() return 10 end,
    pause = function() end,
    wage = 1,
    depth = 2,
  }
  for k, v in pairs(change or {}) do env[k] = v end
  return P.Earn(type(key) == "table" and key or { amount(key, qty) }, env)
end

-- No chain, for a reason that names all of this. what, tells: what each of the two checks is about.
local function refuses(what, parts, tells, ...)
  local chain, why = earn(...)
  eq(chain, nil, what)
  local named = why ~= nil
  for _, part in ipairs(parts) do named = named and why:find(part, 1, true) ~= nil end
  assert(named, tells)
end

local delivery = { id = "q1", takes = { { amount("i1", 3) } }, gives = { amount("c1", 5) } }

do -- the way to a place counts once, however many runs and exchanges are done there
  local other = { id = "q2", takes = { { amount("i2", 1) } }, gives = { amount("c2", 1) } }
  local function at(stops) return { exchangeTime = function(r) return 10, 400, stops[r.id] end } end
  local function both(stops) return assert(earn({ amount("c1", 10), amount("c2", 1) }, nil, { delivery, other }, { [1] = 7, [2] = 7 }, at(stops))) end
  eq(assert(earn("c1", 10, { delivery }, { [1] = 7 }, at({ q1 = "a" }))).seconds, 420, "two runs on one trip")
  eq(both({ q1 = "a", q2 = "a" }).seconds, 430, "two exchanges at one place")
  eq(both({ q1 = "a", q2 = "b" }).seconds, 830, "a trip to each of two places")
  eq(both({ q1 = "a", q2 = "b" }).stops.b, 400, "the chain tells what it paid for the way to each place")
end

local unknown, reason = earn("c1", 5, { delivery }, { [1] = 7 }, {
  have = function(key) if key ~= "i1" then return 0 end end,
})
eq(unknown, nil, "an unreported balance cannot be spent or replaced")
eq(reason, "Unknown balance for i1", "names the unreported balance")

-- Ten points take two deliveries: six goods at 7 copper cost 42, and two trips take 20 seconds.
local chain = assert(earn("c1", 10, { delivery }, { [1] = 7 }))
eq(chain.gold, 42, "gold for the goods")
eq(chain.seconds, 20, "time for both runs")
eq(#chain.steps, 1, "one kind of delivery")
eq(chain.steps[1].id, "q1", "delivery that pays the currency")
eq(chain.steps[1].alt, 1, "the only alternative")
eq(chain.steps[1].runs, 2, "two deliveries")
eq(chain.buys[1].qty, 6, "six goods to buy")
eq(chain.buys[1].unit, 7, "preserves the quoted unit price")

do
  local recipe = { key = "r40", recipe = 40, takes = { { amount("i2", 1) } }, gives = { amount("i1", 2) } }
  local reads = {}
  local function quote(product, material, skip, held, terms)
    reads = {}
    local prices = { product, material }
    return earn("c1", 5, { delivery }, {}, {
      recipes = { [1] = { recipe } }, skip = skip or {}, seconds = function() return 3 end,
      wage = terms and terms.wage or 1, profile = terms and terms.profile,
      have = function(key) return key == "i2" and (held or 0) or 0 end,
      vendor = function() end,
      price = function(id)
        reads[id] = (reads[id] or 0) + 1
        local n = prices[id]
        if type(n) == "table" then return n end
        if n then return { now = n, median = n, listed = 100 } end
      end,
    })
  end
  -- Three goods take two casts. The two reagents cost 8 copper, versus 21 for three finished goods.
  local made = assert(quote(7, 4))
  eq(made.gold, 8, "making the delivery input costs less")
  eq(made.peak, 8, "the reagents must be paid for up front")
  eq(made.seconds, 16, "two crafts add six seconds to the delivery")
  eq(made.makes[1].qty, 4, "two whole casts make four goods")
  eq(made.makes[1].recipe, recipe.recipe, "saves the recipe ID, not the live recipe table")
  eq(made.makes[1].units[1].recipe, nil, "bought reagents have no saved recipe tree")
  eq(made.buys[1], nil, "does not also buy the finished goods")
  eq(made.buys[2].qty, 2, "buys two reagents for the casts")
  eq(made.buys[2].unit, 4, "keeps the reagent price")
  eq(made.buys[2].source, "ah", "keeps the reagent source")
  eq(reads[1], 1, "reads the finished price once")
  eq(reads[2], 1, "reads the reagent price once")
  local bought = assert(quote(3, 5))
  eq(bought.gold, 9, "buying can cost less than two whole casts")
  eq(bought.makes[1], nil, "does not schedule the dearer craft")
  eq(quote(nil, nil), nil, "cannot make with an unpriced reagent or buy with no price")
  eq(quote(nil, 4, { [recipe.key] = true }), nil, "never suggests an excluded recipe")
  eq(assert(quote(3, 5, nil, 2)).makes[1], nil, "held reagents keep their value when comparing with buying")
  local held = assert(quote(7, 4, nil, 2))
  eq(held.gold, 0, "held reagents need no new gold when making is cheaper")
  eq(held.makes[1].qty, 4, "the craft still uses the cheaper held reagents")
  local unavailable = { now = 1, median = 1, supply = 0 }
  eq(quote(unavailable, nil), nil, "an auction with zero supply cannot carry a purchase")
  eq(assert(quote(unavailable, 4)).makes[1].qty, 4, "a recipe supplies the good when the market has none")
  eq(assert(quote({ now = 1, median = 1, single = true, listed = 3 }, nil)).buys[1].qty, 3, "a delivery can buy goods that are sold one by one")
  eq(quote({ now = 1, median = 1, single = true, listed = 2 }, nil), nil, "but no more than are listed")
  eq(assert(quote(3, 4)).makes[1], nil, "saving one copper does not pay for six seconds of crafting")
  local weighted = assert(quote(7, 4, nil, 0, { wage = 1, profile = { craft = 2 } }))
  eq(weighted.seconds, 22, "delivery craft time uses the same profile factor as plan craft time")
  recipe.stock = 1
  local single = { id = "q2", takes = { { amount("i1", 1) } }, gives = { amount("c1", 5) } }
  eq(earn("c1", 5, { single }, { [2] = 4 }, { recipes = { [1] = { recipe } }, seconds = function() return 3 end }),
    nil, "never plans a cast-limited recipe for a delivery, even for one cast")
end

local both = { id = "q12", takes = { { amount("i1", 3) } }, gives = { amount("c1", 5), amount("f1", 10) } }
chain = assert(earn({ amount("c1", 5), amount("f1", 10) }, nil, { both }, { [1] = 7 }, { left = function() return 1 end }))
eq(chain.gold, 21, "one purchase supplies both goals")
eq(#chain.steps, 1, "the once-only quest is not charged twice")

local spendsGoal = { id = "q13", takes = { { amount("c1", 5) } }, gives = { amount("f1", 20) } }
local unavailable = earn({ amount("c1", 5), amount("f1", 20) }, nil, { both, spendsGoal }, { [1] = 7 }, { left = function() return 1 end })
eq(unavailable, nil, "the second target cannot spend the points promised to the first")

local choice = { id = "q2", takes = { { amount("i1", 3) }, { amount("i2", 2) } }, gives = { amount("c1", 5) } }
-- Three goods at 7 cost 21, but the second alternative costs only 16 for two goods at 8.
chain = assert(earn("c1", 5, { choice }, { [1] = 7, [2] = 8 }))
eq(chain.steps[1].alt, 2, "cheaper alternative")
eq(chain.gold, 16, "gold for the second alternative")

local first = { id = "q20", takes = { { amount("i1", 1) } }, gives = { amount("c1", 1) } }
local second = { id = "q21", takes = { { amount("i1", 1) }, { amount("i2", 1) } }, gives = { amount("c1", 1) } }
local oneHeld = function(key) return key == "i1" and 1 or 0 end
chain = assert(earn("c1", 2, { first, second }, { [2] = 10 }, { have = oneHeld, left = function() return 1 end }))
eq(chain.steps[1].id, first.id, "the first exchange uses the held input")
eq(chain.steps[2].alt, 2, "the second exchange can switch to its other input")
eq(chain.gold, 10, "only the new input must be bought")

local remainder = { id = second.id, takes = { second.takes[2] }, gives = second.gives }
chain = assert(earn("c1", 4, { first, remainder }, { [2] = 10 }, {
  have = function(key) return key == "i1" and 3 or 0 end,
  left = function(r) return r == first and 4 or 1 end,
}))
eq(chain.steps[1].runs, 3, "take all three affordable runs of the cheaper exchange")
eq(chain.steps[2].id, remainder.id, "the other exchange supplies the rest")
eq(chain.gold, 10, "only the last point costs gold")

do
  local runs, depth, pauses = 50, 3, 0
  local a = { id = "a", takes = { { amount("c2", 1) } }, gives = { amount("c1", 1) } }
  local b = { id = "b", takes = { { amount("c3", 1) } }, gives = { amount("c2", 1) } }
  local c = { id = "c", takes = { { amount("i1", 1) } }, gives = { amount("c3", 1) } }
  local function quote(n, prices, change)
    pauses = 0
    change.depth, change.pause = depth, function() pauses = pauses + 1 end
    eq(earn("c1", n, { a, b, c }, prices, change), nil, "the deep chain cannot pay the requested runs")
    return pauses
  end
  local closed = { open = function(r) return r ~= c end }
  eq(quote(runs, {}, closed), quote(1, {}, closed), "a closed prerequisite needs no smaller quotes")
  local unknown = { have = function(key) if key ~= "i1" then return 0 end end }
  eq(quote(runs, {}, unknown), quote(1, {}, unknown), "an unknown balance needs no smaller quotes")
  assert(quote(runs, { [1] = 1 }, { room = function(key) return key == "i1" and 1 or math.huge end })
    < 16 * runs * depth, "nested count-dependent retries stay within the pause bound")
end

-- At 2 copper per second, the first route costs 41 (21 + 20) and the other costs 76 (16 + 60).
chain = assert(earn("c1", 5, { choice, delivery }, { [1] = 7, [2] = 8 }, {
  wage = 2, exchangeTime = function(r) return r == choice and 30 or 10 end,
}))
eq(chain.steps[1].id, "q1", "takes the faster exchange")
eq(chain.gold, 21, "the faster exchange costs more gold")

-- Three goods are needed, two already held, so only one at 7 copper is bought.
chain = assert(earn("c1", 5, { delivery }, { [1] = 7 }, { have = function(key) return key == "i1" and 2 or 0 end }))
eq(chain.buys[1].qty, 1, "uses the goods already held")
eq(chain.gold, 7, "held goods cost nothing")

local fill = { id = "u3", takes = { { amount("i3", 1), amount("i2", 2) } }, gives = { amount("i1", 3) } }
-- Fill with one held item and two goods at 8, then deliver. That costs 16 copper and 20 seconds.
chain = assert(earn("c1", 5, { delivery, fill }, { [2] = 8 }, { have = function(key) return key == "i3" and 1 or 0 end }))
eq(chain.gold, 16, "buys the filling goods")
eq(chain.seconds, 20, "time to fill and deliver")
eq(#chain.steps, 2, "both exchanges")
eq(chain.steps[1].id, "u3", "fill first")
eq(chain.steps[2].id, "q1", "deliver second")
eq(chain.buys[2].qty, 2, "two goods for the first step")
eq(chain.buys[2].unit, 8, "preserves the first step's quoted unit price")
eq(chain.buys[1], nil, "the first step gives the item to deliver")

-- The same fill and delivery take two links, so one is not enough.
refuses("cannot fill and deliver within one link", { "depth" }, "explains the depth limit",
  "c1", 5, { delivery, fill }, { [2] = 8 }, { depth = 1, have = function(key) return key == "i3" and 1 or 0 end })

local closed = { open = function(r) if r == choice then return false, "Standing too low" end return true end }
-- The 16-copper exchange is closed, so one delivery at 21 copper is the only way.
chain = assert(earn("c1", 5, { choice, delivery }, { [1] = 7, [2] = 8 }, closed))
eq(chain.steps[1].id, "q1", "skips the closed exchange")
eq(chain.gold, 21, "pays for the open exchange")
local why
chain, why = earn("c1", 5, { choice }, { [1] = 7, [2] = 8 }, closed)
eq(chain, nil, "no other way when the gate is closed")
eq(why, "Standing too low", "reports the gate reason")

-- To earn 15, one 16-copper exchange and two 21-copper ones cost 58. All three take 30 seconds.
chain = assert(earn("c1", 15, { choice, delivery }, { [1] = 7, [2] = 8 }, {
  depth = 1, left = function(r) return r == choice and 1 or math.huge end,
}))
eq(chain.gold, 58, "uses the cheaper exchange only once")
eq(chain.seconds, 30, "time for all three deliveries")
eq(chain.steps[1].id, "q2", "the once-only delivery")
eq(chain.steps[1].runs, 1, "one permitted run")
eq(chain.steps[2].id, "q1", "the repeatable delivery makes up the rest")
eq(chain.steps[2].runs, 2, "two remaining runs")

-- With only the first alternative priced, all three runs buy the same good: nine at 7 copper cost 63.
chain = assert(earn("c1", 15, { choice, delivery }, { [1] = 7 }, {
  depth = 1, left = function() return 2 end,
}))
eq(chain.buys[1].qty, 9, "combines purchases of the same good across sources")
eq(chain.buys[1].unit, 7, "keeps the price per good, not the total")

-- With a limit of two, the same 15 points take two at 16 copper and one at 21, or 53 copper.
chain = assert(earn("c1", 15, { choice, delivery }, { [1] = 7, [2] = 8 }, {
  left = function(r) return r == choice and 2 or math.huge end,
}))
eq(chain.gold, 53, "uses both allowed runs")
eq(chain.steps[1].runs, 2, "two permitted runs")

local large = { id = "q4", takes = { {} }, gives = { amount("f1", 5) } }
local small = { id = "q5", takes = { { amount("i1", 1) } }, gives = { amount("f1", 3) } }
local nearCap = { room = function(key) return key == "f1" and 3 or math.huge end }
-- There is room for 3 standing. The free 5-point reward would lose two, so pay 7 copper for the exact 3.
chain = assert(earn("f1", 3, { large, small }, { [1] = 7 }, nearCap))
eq(chain.steps[1].id, "q5", "skips the reward that would be discarded")
eq(chain.gold, 7, "buys only what fits")
refuses("no partial payment of the larger reward", { "room" }, "explains the cap", "f1", 3, { large }, {}, nearCap)

-- Neither two rewards of 5 nor three of 3 fit in 8 slots. One of each costs 7 copper and fits exactly.
chain = assert(earn("f1", 8, { large, small }, { [1] = 7 }, { room = function(key) return key == "f1" and 8 or math.huge end }))
eq(chain.gold, 7, "uses one small reward to reach the ceiling")
eq(#chain.steps, 2, "takes one batch of each size")
eq(chain.steps[1].runs, 1, "does not repeat the large reward")
eq(chain.steps[2].runs, 1, "one small reward fits the remaining room")

local capped = { id = "q13", takes = { {} }, gives = { amount("f1", 3) }, limits = { max = { 1, 10 } } }
local uncapped = { id = "q14", takes = { { amount("i1", 1) } }, gives = { amount("f1", 3) } }
chain = assert(earn("f1", 6, { capped, uncapped }, { [1] = 7 }, { have = function(key) return key == "f1" and 6 or 0 end }))
eq(chain.steps[1].runs, 1, "the exchange cannot cross its standing ceiling")
eq(chain.steps[2].id, "q14", "an unrestricted source supplies the rest")
local earlier = { id = "q15", takes = { {} }, gives = { amount("c1", 5), amount("f1", 4) } }
chain = assert(earn({ amount("c1", 5), amount("f1", 7) }, nil, { earlier, capped, uncapped }, { [1] = 7 },
  { have = function(key) return key == "f1" and 6 or 0 end, left = function(r) return r == earlier and 1 or math.huge end }))
eq(chain.steps[2].id, "q14", "earlier rewards can close a capped source")

local joint = { id = "q10", takes = { { amount("c2", 1), amount("i1", 1) } }, gives = { amount("c1", 5) } }
local side = { id = "q11", takes = { {} }, gives = { amount("i1", 1), amount("c2", 1) } }
-- The first step pays into a full currency balance. The second step would spend it, but that is too late.
refuses("a later step cannot make room for an earlier reward", { "room" }, "explains the earlier reward would overflow", "c1", 5, { joint, side }, {}, {
  have = function(key) return key == "c2" and 1 or 0 end,
  room = function(key) return key == "c2" and 0 or math.huge end,
})

-- Both steps give c3. Each reward fits alone, but not the second after the first.
local opener = { id = "q18", takes = { {} }, gives = { amount("c2", 1), amount("c3", 4) } }
local payer = { id = "q19", takes = { { amount("c2", 1) } }, gives = { amount("c1", 5), amount("c3", 4) } }
refuses("an earlier step can fill the room of a later reward", { "room", "c3" }, "names the balance that is full",
  "c1", 5, { payer, opener }, {}, { room = function(key) return key == "c3" and 6 or math.huge end })

do
  local swap = { id = "q16", takes = { { amount("c1", 2) } }, gives = { amount("c1", 2), amount("c2", 1) } }
  local spend = { id = "q17", takes = { { amount("c1", 1) } }, gives = { amount("c3", 1) } }
  local env = { have = function(key) return key == "c1" and 4 or 0 end }
  local function atCap(space, total)
    env.room = function(key)
      if key == "c1" then return space, nil, total end
      return math.huge
    end
  end
  atCap(0, true)
  eq(earn("c2", 1, { swap }, {}, env), nil, "a same-currency payment gives no room under a cap on total earned")
  atCap(0, false)
  eq(assert(earn("c2", 1, { swap }, {}, env)).steps[1].id, swap.id, "a same-currency payment makes room under a balance cap")
  atCap(2, true)
  eq(assert(earn("c2", 1, { swap }, {}, env)).steps[1].id, swap.id, "the whole reward fits once")
  eq(earn("c2", 2, { swap }, {}, env), nil, "two runs need room for both full rewards")
  local wants = { amount("c2", 1), amount("c3", 1), amount("c2", 2) }
  eq(earn(wants, nil, { swap, spend }, {}, env), nil, "a later payment cannot restore room used by a previous reward")
end

local unknownReward = { id = "q6", takes = { {} }, gives = { amount("c1", 5), amount("f1") } }
-- Five currency are certain, but the standing payment is unknown, so there is no usable chain.
refuses("does not use an exchange with an unknown reward", { "reward", "f1" }, "names the unknown reward", "c1", 5, { unknownReward }, {})

local unknownCost = { id = "q7", gives = { amount("c1", 5) } }
-- The five currency are known, but their price in goods is not, so nothing can be planned.
chain, why = earn("c1", 5, { unknownCost }, {})
eq(chain, nil, "missing inputs are not free")
eq(why, "Unknown exchange inputs", "identifies missing inputs without exposing the exchange key")

-- Three goods are needed, none are held, and there is no price or exchange for them.
refuses("goods without a price cannot be bought", { "price", "i1" }, "names the missing item price", "c1", 5, { delivery }, {})

local unknownCount = { id = "q9", takes = { { amount("i1") } }, gives = { amount("c1", 5) } }
-- Even at 7 copper each, the total cannot be known without the number of goods.
refuses("missing input counts are not zero", { "input", "i1" }, "names the input with an unknown count", "c1", 5, { unknownCount }, { [1] = 7 })

local rebate = { id = "q8", takes = delivery.takes, gives = { amount("c1", 5), amount("g", 10) } }
-- Six points require two whole runs for ten points. Six goods cost 42 and two 10-copper rewards leave 22.
chain = assert(earn("c1", 6, { rebate }, { [1] = 7 }))
eq(chain.steps[1].runs, 2, "rounds up to whole runs")
eq(chain.buys[1].qty, 6, "the reward does not reduce required goods")
eq(chain.buys[1].unit, 7, "the reward does not reduce the unit price")
eq(chain.seconds, 20, "both runs take time")
eq(chain.gold, 22, "net copper after the rebates")

-- Each run takes 10 copper and gives 4 back: the second starts 6 short, so 16 are needed at one time.
local fee = { id = "q22", takes = { { amount("g", 10) } }, gives = { amount("c1", 5), amount("g", 4) } }
chain = assert(earn("c1", 10, { fee }, {}, { have = function(key) return key == "g" and 100 or 0 end }))
eq(chain.gold, 12, "what both runs cost") eq(chain.peak, 16, "but more is needed before the last reward")

-- The 21 copper for three goods is known, but the trip duration is not.
chain, why = earn("c1", 5, { delivery }, { [1] = 7 }, { exchangeTime = function() end })
eq(chain, nil, "missing time is not zero")
eq(why, "Unknown exchange time", "identifies the missing duration without exposing the exchange key")

local many, pauses = {}, 0
for i = 1, 150 do
  many[i] = { id = "q" .. (100 + i), takes = { { amount("i" .. (100 + i), 1) } }, gives = { amount("f1", 175) } }
end
-- Three 175-point rewards reach 525. The last three goods each cost 1 instead of 10, and the trips take 30 seconds.
chain = assert(earn("f1", 525, many, setmetatable({}, { __index = function(_, id) return id >= 248 and 1 or 10 end }), {
  depth = 1, left = function() return 1 end, pause = function()
    pauses = pauses + 1
    assert(pauses < 1000, "independent rewards do not need to be tried in every order")
  end,
}))
eq(chain.gold, 3, "takes the three cheapest rewards")
eq(chain.seconds, 30, "three trips")
eq(#chain.steps, 3, "three once-only exchanges")

-- One permitted delivery pays five points, which cannot fill a six-point request.
refuses("does not return a partial plan", { "c1" }, "names the balance that cannot be earned", "c1", 6, { delivery }, { [1] = 7 }, { left = function() return 1 end })
