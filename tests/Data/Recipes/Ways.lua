-- Exercises every way to get a recipe, and what each still needs.
local G = ...
local eq = G.eq

local ns, att, done, standing, quests, drops
-- Item 50 teaches recipe 90. Who sells, drops or rewards it is up to each test.
local function start(change)
  G.start() G.professions, G.requires = { "Tailoring" }, "Requires Tailoring (300)"
  ns, att, done, standing, quests, drops = G.ns, {}, {}, 0, {}, {}
  local vendors = {}
  C_QuestLog = { IsQuestFlaggedCompleted = function(id) return done[id] or false end }
  C_Reputation = { GetFactionDataByID = function(id) return { name = "Faction" .. id, currentStanding = standing } end }
  GetLibQuestieDB = function() return {
    Support = G.zones(),
    Item = { vendors = function() return vendors end, npcDrops = function() return drops end, objectDrops = function() end, questRewards = function() return {} end },
    Npc = { name = function(id) return "Npc" .. id end, friendlyToFaction = function(id) return id < 10 and "H" or nil end, spawns = function() return { [10] = { { 30, 40 } } } end },
    Enum = { raceMaskById = { [2] = 2 } }, Object = {},
    Quest = { requiredRaces = function(id) return quests[id].races end, requiredClasses = function(id) return quests[id].classes end,
      name = function(id) return "Quest" .. id end, startedBy = function() return { { 3 } } end, requiredLevel = function(id) return quests[id].level or 0 end,
      requiredSkill = function(id) return quests[id].skill end, requiredMinRep = function() end, preQuestSingle = function(id) return quests[id].any end, preQuestGroup = function(id) return quests[id].all end,
      specialFlags = function(id) return quests[id].again and 1 or 0 end },
  } end
  if change then change(vendors) end
  G.allTheThings({ [90] = att })
end
local function ways(told, items)
  local ranks = ns.Sources.ProfessionRanks()
  return ns.Sources.Ways(90, { prof = "Tailoring", items = items or { 50 } }, ranks, told)
end
-- The only way from there.
local function from(list, kind)
  local one
  for _, w in ipairs(list) do if w.from == kind then eq(one, nil, "one way: " .. kind) one = w end end
  return one
end
local function sold(more) att[#att + 1] = G.soldEntry(50, more) end

start()
local token = { key = "c3402", qty = 10 }
eq(ns.Sources.CostText(0, { token }, true), "10 currency 3402", "an unknown balance is not zero")
C_CurrencyInfo.GetCurrencyInfo = function() return { name = "Token", quantity = 4 } end
eq(ns.Sources.CostText(5, { token, { key = "i50", qty = 1 } }, true), "5c, 4 of 10 Token, 0 of 1 Item50", "gold, currency and items")

-- a vendor
start(function(vendors) vendors[1] = 1 end)
local w = from(ways(), "vendor") eq(w.ask, true, "a price nobody knows is unknown") eq(w.cost, 0, "and never guessed") eq(w.title, "Npc1", "who") eq(w.place.x, 0.3, "where") eq(w.needs, nil, "open")
OneButtonGoldDB.vendor[50] = { price = 70, who = "Npc1" } w = from(ways(), "vendor") eq(w.cost, 70, "his real price") eq(w.ask, nil, "is known")
do
  local nearest, place = ns.Nearest, { name = "Npc1", x = 0.3 }
  sold()
  local seller = ns.RecipeSources(90)[1].vendor
  assert(seller, "AllTheThings supplied a seller list")
  ns.Nearest = function(where) if where == seller then return place end return nearest(where) end
  eq(from(ways(), "vendor").cost, 70, "the place names the seller of the gold price")
  OneButtonGoldDB.vendor[50].stock, OneButtonGoldDB.vendor[50].at = 0, G.clock
  eq(from(ways(), "vendor"), nil, "the nearest ATT seller sold out of its gold offer")
  ns.Nearest = function(where) if where == seller then return { name = "Npc2" } end return nearest(where) end
  eq(from(ways(), "vendor").ask, true, "another seller's gold price is not used")
  ns.char.refused[50] = 15
  eq(from(ways(), "vendor"), nil, "a level refusal closes the vendor way")
  ns.char.refused[50], ns.Nearest = nil, nearest
end
OneButtonGoldDB.vendor[50].stock = 0 eq(from(ways(), "vendor"), nil, "sold out")
start() sold({ cost = { { "g", 60 }, { "c", 3402, 240 } }, minReputation = { 576, 9000 } })
w = from(ways(), "vendor") eq(w.cost, 60, "the listed copper part") eq(w.costs[1].qty, 240, "and what else it takes") eq(w.ask, nil, "which is known") eq(w.needs[1], "9000 standing with Faction576", "standing")
standing = 9000 eq(from(ways(), "vendor").needs, nil, "enough standing")
OneButtonGoldDB.special[50] = { Npc1 = { price = 5, costs = { { key = "c3402", qty = 100 } } } }
w = from(ways(), "vendor") eq(w.costs[1].qty, 100, "what we saw there counts more") eq(w.cost, 5, "with its gold")
OneButtonGoldDB.special[50].Npc1.stock, OneButtonGoldDB.special[50].Npc1.at = 0, G.clock eq(from(ways(), "vendor"), nil, "sold out too")
OneButtonGoldDB.special[50] = { Npc2 = OneButtonGoldDB.special[50].Npc1 }
w = from(ways(), "vendor") eq(w.cost, 60, "another seller's stock and price do not apply") eq(w.costs[1].qty, 240, "keep this seller's own terms")
att[1].cost = { { "c", 3402, 240 } }
w = from(ways(), "vendor")
local priced = ns.Planner.PriceWay(w, function() return 240 end)
eq(priced and priced.cost, 0, "a currency-only list has no copper cost")
eq(w.about, true, "the listed price is still unverified")
ns.Sources.SeenSpecial(50, "Npc1", 5, { token }, 1)
ns.Sources.SeenSpecial(50, "Npc2", 17, { token }, 2)
do -- seen again: new only when what he asks is
  local other, seen = { key = "i50", qty = 1 }, ns.Sources.SeenSpecial
  eq(seen(51, "Npc1", 5, { token, other }, 1), true, "a new offer") eq(seen(51, "Npc1", 5, { other, token }, 1), false, "the same costs in another order")
  eq(seen(51, "Npc1", 5, nil, 1), false, "while its costs load") eq(seen(51, "Npc1", 5, { token }, 1), true, "one cost less") eq(seen(51, "Npc1", 5, { token }, 2), true, "another stock")
end
ns.Sources.AbsentSpecial("Npc2", {})
eq(ns.Sources.SpecialOffer(50, "Npc2").stock, 0, "only that seller is sold out")
do -- what counts as a change of an offer: the same rule for costs as a purchase, but what still loads is no change
  local seen, other = ns.Sources.SeenSpecial, { key = "i77", qty = 4 }
  eq(seen(51, "Npc1", 5, nil, 1), true, "never seen") eq(seen(51, "Npc1", 5, nil, 1), false, "its costs still load")
  eq(seen(51, "Npc1", 5, { token, other }, 1), true, "now known") eq(seen(51, "Npc1", 5, { other, token }, 1), false, "in another order")
  eq(seen(51, "Npc1", 5, nil, 1), false, "loading again: what we knew stays") eq(#ns.db.special[51].Npc1.costs, 2, "both costs kept")
  eq(seen(51, "Npc1", 5, { token }, 1), true, "one cost less") eq(seen(51, "Npc1", 5, { { key = token.key, qty = token.qty + 1 } }, 1), true, "another amount")
  ns.db.special[51] = nil
end
w = from(ways(), "vendor") eq(w.cost, 5, "the visited seller's copper is exact") eq(w.costs[1].qty, 10, "the seller's own currency amount")

do
  UnitName = function() return "Npc1" end
  G.goods = { { id = 2, price = 50, stock = -1 } }
  ns.Merchant.ScanOffers()
  eq(from(ways(), "vendor").cost, 5, "a filtered list does not erase the extended offer")
  SetMerchantFilter(LE_LOOT_FILTER_ALL)
  ns.Merchant.ScanOffers()
  eq(from(ways(), "vendor"), nil, "absence from a complete list still means sold out")
  G.goods[2] = { id = 50, price = 100, stock = -1 }
  local _, changed = ns.Merchant.ScanOffers()
  eq(changed, true, "the new gold listing triggers repricing")
  local goods = G.goods
  G.goods = { { id = 2, price = 50, stock = -1 } }
  ns.Merchant.ScanOffers() ns.Merchant.ClearOffers()
  eq(select(2, ns.Merchant.ScanOffers()), false, "goods that teach nothing, at the price we know, do not")
  eq(ns.Merchant.ClearOffers(), false, "nor does leaving him")
  local instant = C_Item.GetItemInfoInstant
  C_Item.GetItemInfoInstant = function(id) if id == 3 then return 3, nil, "Herb Bag", nil, nil, 1, 2 end return instant(id) end
  G.goods[2] = { id = 3, price = 70, stock = -1 }
  ns.Merchant.ScanOffers() ns.Merchant.ClearOffers()
  eq(select(2, ns.Merchant.ScanOffers()), false, "nor does a bag for one kind of goods, which we never suggest")
  eq(ns.Merchant.ClearOffers(), false, "also when leaving him")
  C_Item.GetItemInfoInstant = function(id) if id == 50 then return 50, nil, nil, nil, nil, Enum.ItemClass.Recipe, 0 end return instant(id) end
  local tip, lines = C_TooltipInfo.GetItemByID, nil
  C_TooltipInfo.GetItemByID = function(id) if id == 50 then return lines and { lines = lines } end return tip(id) end
  local function counts(...) -- whether opening his window, with a recipe of this tooltip, starts a check
    lines = { { leftText = "Recipe" } }
    for _, text in ipairs({ ... }) do lines[#lines + 1] = { leftText = text } end
    G.goods[2] = { id = 50, price = 100, stock = -1 }
    ns.Merchant.ScanOffers() ns.Merchant.ClearOffers()
    return (select(2, ns.Merchant.ScanOffers()))
  end
  eq(counts("Requires Cooking (10)"), false, "nor does a recipe of a profession we lack")
  eq(counts("Requires Tailoring (300)", ITEM_SPELL_KNOWN), false, "nor one we know")
  eq(counts("Requires Tailoring (300)"), true, "one we can still learn does")
  C_TooltipInfo.GetItemByID, C_Item.GetItemInfoInstant, G.goods[2] = tip, instant, nil
  ns.Merchant.ScanOffers()
  G.goods[1].price = 60
  eq(select(2, ns.Merchant.ScanOffers()), true, "another price does")
  G.goods = goods
  ns.Merchant.ScanOffers()
  w = from(ways(), "vendor")
  eq(w and w.cost, 100, "the same seller's new gold offer replaces its special offer")
  eq(w.costs, nil, "the new gold listing does not ask for a currency")
  eq(ns.Sources.SpecialOffer(50, "Npc2").price, 17, "the other seller keeps its own terms")
  G.goods[2] = { id = 50, price = 10, stock = -1, extended = true }
  ns.Merchant.ScanOffers()
  w = from(ways(), "vendor")
  eq(w.cost, 10, "a later extended offer replaces the gold offer")
  eq(w.costs[1].qty, 1, "the later extended currency cost is read live")
end

do
  start()
  UnitName = function() return "Npc1" end
  local gold = { id = 50, price = 100, stock = -1 }
  local tokenOffer = { id = 50, price = 10, stock = -1, extended = true }
  G.goods = { gold, tokenOffer }
  SetMerchantFilter(LE_LOOT_FILTER_ALL)
  ns.Merchant.ScanOffers()
  eq(ns.Sources.SpecialOffer(50, "Npc1").price, 10, "both listings can be seen at the same seller")

  tokenOffer.id = nil
  local loaded = ns.Merchant.ScanOffers()
  local seen = ns.Sources.SpecialOffer(50, "Npc1")
  eq(seen and seen.price, 10, "an unloaded token slot keeps the special listing")
  eq(loaded, false, "a token slot without an item ID leaves the list incomplete")
  tokenOffer.id = 50

  G.goods = { gold }
  SetMerchantFilter(1)
  ns.Merchant.ScanOffers()
  seen = ns.Sources.SpecialOffer(50, "Npc1")
  eq(seen and seen.price, 10, "a filter hiding only the token slot keeps the special listing")
end

-- skill, for every way to get the item
start() sold() G.requires = "Requires Tailoring (301)" eq(from(ways(), "vendor").needs[1], "Tailoring 301", "needs more skill")
do -- the tooltip of a recipe also shows its product, which can ask for less skill to use, before or after its own line
  local product, own = { leftText = "Requires Tailoring (125)" }, { leftText = "Requires Tailoring (301)" }
  for _, lines in ipairs({ { {}, product, own }, { {}, own, product } }) do
    start() sold() C_TooltipInfo.GetItemByID = function() return { lines = lines } end
    eq(from(ways(), "vendor").needs.skill, 301, "the skill to learn it, not to use what it makes")
  end
  start() sold() C_TooltipInfo.GetItemByID = function() end
  eq(from(ways(), "vendor").needs ~= nil, true, "not open while its skill still loads")
end

do -- what an item asks counts for every way to get it, not only at the seller who told us
  local function asks(more, known)
    start() sold(more) G.requires = "Requires Tailoring (220)"
    ATTC.SkillDB = { SpecializationSpells = { [10660] = 2108 } }
    if known then C_SpellBook.IsSpellKnown = function(id) return id == known end end
    ns.Sources.Price = function(id) return id == 50 and { now = 300 } or nil end
    local list = ways()
    return from(list, "ah").needs, from(list, "vendor").needs
  end
  local ah, seller = asks({ learnedAt = 301 }) eq(ah.skill, 301, "the skill to learn it, when its product asks for less") eq(seller.skill, 301, "at the seller too")
  eq(asks({ learnedAt = 200 }), nil, "and when its product asks for more")
  ah = asks({ requireSkill = 10660 }) eq(#ah, 1, "a specialization we lack") eq(asks({ requireSkill = 10660 }, 10660), nil, "but not one we have")
  eq(asks({ requireSkill = 197 }), nil, "a profession is no specialization")
  ah, seller = asks({ minReputation = { 576, 9000 } }) eq(ah.standing[2], 9000, "a standing, from the Auction House too") eq(#seller, 1, "told once at the seller")
  G.bags = G.bags or {} start() sold({ minReputation = { 576, 9000 } }) ns.Owned = function(id) return id == 50 and 1 or 0 end
  eq(from(ways(), "bags").needs.standing[2], 9000, "and when we have it already")
end

do -- an item the game does not have is no way to learn, and nothing waits for it
  start() sold() C_TooltipInfo.GetItemByID = function() end
  ns.Sources.loading = false ways() eq(ns.Sources.loading, true, "waits while the game has not answered")
  G.fire("ITEM_DATA_LOAD_RESULT", 50, false)
  ns.Sources.loading = false eq(#ways(), 0, "no way") eq(ns.Sources.loading, false, "and no wait")
  eq(select(2, ns.Sources.SkillFor(50, { Tailoring = 300 })), false, "not to scan for either")
  ns.Sources.loading, G.bind = false, nil eq(ns.Sources.Sellable(50), false, "not for sale") eq(ns.Sources.loading, false, "without a wait")
  G.fire("ITEM_DATA_LOAD_RESULT", 50, true) ways() eq(ns.Sources.loading, true, "it can come back")
end

do -- every source that asks for something is compared with ours in the same way
  start()
  local ranks = { Tailoring = 200 }
  local function lacks(source) return ns.Sources.Lacks(source, "Tailoring", ranks) end
  eq(#lacks({ skill = 200, level = 60 }), 0, "just enough") eq(#lacks({}), 0, "asks for nothing")
  local l = lacks({ skill = 201, level = 61, lacks = 5 })
  eq(l.skill, 201, "to sort by") eq(l[1], "Tailoring 201", "the skill first") eq(l[2], "Level 61", "then the level") eq(#l, 3, "then the specialization")
  eq(ns.Sources.Lacks({ skill = 1 }, "Cooking", ranks).skill, 1, "a profession we do not have")
end

-- the Auction House, and what we have
start() ns.Sources.Price = function(id) return id == 50 and { now = 300 } or nil end
w = from(ways(), "ah") eq(w.cost, 300, "today's price") eq(w.needs, nil, "on sale") eq(w.seconds > 0, true, "one purchase")
start() w = ways() eq(#w, 1, "a world drop") eq(w[1].from, "ah", "comes from the Auction House") eq(w[1].needs[1], "Not on sale now", "when someone sells it")
start() sold() G.bag[50] = 1 w = ways() eq(#w, 1, "nothing else to do") eq(w[1].from, "bags", "we have it")

-- quests
local function rewarded(quest)
  start() quests[600], quests[598], quests[599] = quest, {}, {} att[1] = { itemID = 50, parent = { questID = 600 } }
  return ways
end
w = from(rewarded({})(), "quest") eq(w.title, "Quest600", "a quest") eq(w.needs, nil, "open") eq(w.seconds, nil, "nobody knows how long") eq(w.place.name, "Npc3", "who starts it")
w = rewarded({ level = 61 })() eq(from(w, "quest").needs[1], "Level 61", "our level")
w = from(rewarded({ level = 61, skill = { 197, 301 } })(), "quest") eq(w.needs[1], "Tailoring 301", "its skill comes first") eq(w.needs.skill, 301, "to sort by") eq(#w.needs, 2, "then the level")
eq(from(rewarded({ skill = { 197, 300 } })(), "quest").needs, nil, "a skill we have")
eq(from(rewarded({ races = 77 })(), "quest"), nil, "only for the other faction") eq(from(rewarded({ races = 8589934592 + 178 })(), "quest").title, "Quest600", "for ours, with more than 32 bits")
eq(from(rewarded({ classes = 128 })(), "quest"), nil, "only for another class") eq(from(rewarded({ classes = 1, races = 0 })(), "quest").title, "Quest600", "for our class")
w = rewarded({ all = { 598, 599 } }) done[598] = true eq(from(w(), "quest").needs[1], "The quest Quest599", "all that come first") done[599] = true eq(from(w(), "quest").needs, nil, "are done")
w = rewarded({ any = { 598, 599 } }) eq(from(w(), "quest").needs[1], "The quest Quest598", "one of them") done[599] = true eq(from(w(), "quest").needs, nil, "is enough")
w = rewarded({}) done[600] = true eq(from(w(), "quest"), nil, "done: no way any more") w = rewarded({ again = true }) done[600] = true eq(from(w(), "quest").title, "Quest600", "unless it can be repeated")
start() quests[600] = {} att[1] = { parent = { questID = 600 } } eq(from(ways(nil, {}), "quest").item, nil, "a quest that teaches it itself")

-- creatures
start() drops = { 12 }
w = from(ways(), "drop") eq(w.title, "Npc12", "a hostile creature") eq(w.seconds, nil, "without a chance no estimate") eq(w.place ~= nil, true, "but a place")
local function chance(value, looted) ForeverDBAPI = { GetDrops = function() return { { source = "c12", chance = value, looted = looted } } end } return from(ways(), "drop") end
w = chance(0.02, 500) eq(w.kills, 50, "50 kills") eq(w.seconds, 50 * ns.Time.KILL, "take this long")
w = chance(0, 500) eq(w.seconds, nil, "zero drops provide no finite hunting estimate") eq(w.kills, nil, "never show an infinite kill count")
w = chance(0.5, 2) eq(w.seconds, nil, "two bodies tell nothing") eq(w.chance, 0.5, "it is shown") eq(w.looted, 2, "with its count") ForeverDBAPI = nil

-- a drop of the whole world, with hundreds of creatures
start(function() drops = {} for i = 1, 300 do drops[i] = 1000 + i end end)
do
  local pauses, pause = 0, ns.Pause
  ns.Pause = function() pauses = pauses + 1 end
  eq(#ways(), 300, "each is a way") eq(pauses >= 300, true, "and the game can draw between them")
  ns.Pause = pause
end

-- a trainer
start() w = from(ways({ skill = 200, cost = 40, level = 1, who = "Trader Bob" }), "trainer") eq(w.cost, 40, "his price") eq(w.needs, nil, "open")
eq(from(ways({ skill = 301, cost = 40, level = 61 }), "trainer").needs[2], "Level 61", "skill, then level") eq(from(ways(false), "trainer"), nil, "he refused")
ns.TaughtBy = function() return { skill = 1, who = { 1 }, lacks = 3908 } end
w = from(ways(), "trainer") eq(w.ask, true, "only he tells his price") eq(w.needs[1], "Tailoring", "a specialization we lack")

-- the same facts give the same list, and nothing at all is no way
do -- gold among the costs, and how much of it
  local function price(gold)
    start(function(vendors) vendors[1] = 1 end) sold({ cost = { { "c", 9, 2 }, unpack(gold) } })
    return from(ways(), "vendor")
  end
  local way = price({ { "g", 30 } }) eq(way.cost, 30, "its gold") eq(way.ask, nil, "is known") eq(#way.costs, 1, "apart from the rest")
  eq(price({}).cost, 0, "a price list without gold asks none") eq(price({ { "g", 30 }, { "g", 5 } }).cost, 35, "all of it counts")
  way = price({ { "g" }, { "g", 5 } }) eq(way.ask, true, "gold of an unknown amount is unknown")
  way = price({ { "i", 77 } }) eq(way.costs[2].qty, nil, "an amount nobody tells is not 1")
end
do -- the gold a quest asks is gold of the route, once, and not a balance
  local function asks(cost)
    start() quests[600], att[1] = {}, { itemID = 50, parent = { questID = 600, cost = cost } }
    return from(ways(), "quest")
  end
  local function route(way, budget)
    return ns.Planner.Route({ { id = 90, ways = { way } } }, { wage = 0, budget = budget, far = function() return 0 end,
      have = ns.Sources.Have, name = ns.Sources.BalanceName, pause = ns.Pause })
  end
  local way = asks({ { "g", 500 }, { "i", 77, 3 } })
  G.bag[77] = 3
  local r = route(way, 1000) eq(#r.stops, 1, "a way we can pay") eq(r.gold, 500, "the route counts it") eq(r.costs.g, nil, "only once")
  eq(#route(way, 499).stops, 0, "the budget holds for it")
  eq(way.cost, 500, "its gold") eq(#way.costs, 1, "apart from the rest") eq(way.costs[1].key, "i77", "what else it takes")
  way = asks({ { "g", 500 } }) eq(way.costs, nil, "gold alone is no other cost") eq(ns.Sources.CostText(way.cost, way.costs, true), "500c", "shown as gold")
  eq(asks({ { "g" } }).ask, true, "gold of an unknown amount is unknown")
  way = asks() eq(way.cost, 0, "most ask nothing") eq(way.ask, nil, "which is known")
end
do -- whether an item can be on sale is unknown while it loads
  start() G.bind, ns.Sources.loading = nil, false
  eq(from(ways(), "ah"), nil, "nothing said about the Auction House") eq(ns.Sources.loading, true, "and looked at again")
  G.bind = 0 eq(from(ways(), "ah").needs[1], "Not on sale now", "once it is known")
end
start() eq(#ways(nil, {}), 0, "no known source") ATTC, GetLibQuestieDB = nil, nil

do -- Blizzard's data tells what teaches a recipe: by its ID, or else by what it makes. Two items can share one name.
  start()
  ns.Published.recipes = { [50] = { 8, 0, 197, 250, 0, 0 }, [60] = { 9, 0, 197, 310, 609, 4 }, [61] = { 0, 92, 197, 300, 0, 0 }, [62] = { 9, 93, 197, 300, 0, 0 } }
  G.scan["50"], G.scan["60"], G.scan["61"], G.scan["62"] = 10, 10, 10, 10
  local ranks = { Tailoring = 300 }
  local function items(id, makes)
    local out = {}
    for _, w in ipairs(ns.Sources.Ways(id, { prof = "Tailoring", gives = makes and { { key = "i" .. makes, qty = 1 } } }, ranks)) do out[#out + 1] = w.item end
    return table.concat(out, " ")
  end
  eq(items(90, 8), "50", "by what it makes") eq(items(91, 9), "60", "not the item of another recipe for the same goods")
  eq(items(92), "61", "an enchant by its ID") eq(items(93, 9), "62", "by its ID first") eq(items(94), "", "nothing teaches it")
  C_TooltipInfo.GetItemByID = function() end
  ns.Sources.loading = false
  eq(ns.Sources.SkillFor(50, ranks), 250, "its skill") eq(select(2, ns.Sources.SkillFor(60, ranks)), false, "which we can lack")
  eq(ns.Sources.loading, false, "without a wait for its tooltip")
  standing = 0 eq(ns.ItemAsks(91, 60).standing[2], 3000, "friendly, also without AllTheThings")
  ATTC, GetLibQuestieDB = nil, nil
end

do -- a world drop has hundreds of places: the game is asked once where we stand
  start() drops = {}
  for i = 1, 300 do drops[i] = 1000 + i end
  local asked, position = 0, UnitPosition
  UnitPosition = function(...) asked = asked + 1 return position(...) end
  eq(#ways() >= 300, true, "a way for each") eq(asked, 1, "asked once")
  UnitPosition = position
end
do -- nor is the spell book read for each recipe item
  start()
  local read, list = 0, GetProfessions
  GetProfessions = function(...) read = read + 1 return list(...) end
  ns.Sources.ProfessionName(100) read = 0
  local line = select(7, GetProfessionInfo(1))
  ns.Sources.ProfessionName(line) read = 0
  eq(ns.Sources.ProfessionName(line), "Tailoring", "its name") eq(read, 0, "kept")
  GetProfessions = list
end

do -- many recipes drop from the same creature: its nearest place is looked up once, until we have moved
  start() drops = { 12 }
  local nearest, asked = ns.Nearest, 0
  ns.Nearest = function(id, ...) if id == "c12" then asked = asked + 1 end return nearest(id, ...) end
  ways() ways()
  eq(asked, 1, "once while we stand still")
  G.place = { 500, 500, 0, 1 }
  eq(from(ways(), "drop").place ~= nil, true, "still a place") eq(asked, 2, "again from elsewhere")
  ns.Nearest = nearest
end
