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
    Enum = { raceMaskById = { [2] = 2 } },
    Quest = { requiredRaces = function(id) return quests[id].races end, requiredClasses = function(id) return quests[id].classes end,
      name = function(id) return "Quest" .. id end, startedBy = function() return { { 3 } } end, requiredLevel = function(id) return quests[id].level or 0 end,
      requiredMinRep = function() end, preQuestSingle = function(id) return quests[id].any end, preQuestGroup = function(id) return quests[id].all end,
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
  local nearest, place = ns.Nearest, { x = 0.3 }
  sold()
  local seller = ns.RecipeSources(90)[1].vendor
  assert(seller, "AllTheThings supplied a seller list")
  ns.char.spots.Npc1 = { place }
  ns.Nearest = function(where) if where == seller then return place end return nearest(where) end
  eq(from(ways(), "vendor").cost, 70, "an unnamed observed place keeps the seller's gold price")
  OneButtonGoldDB.vendor[50].stock = 0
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
OneButtonGoldDB.special[50] = { price = 5, costs = { { key = "c3402", qty = 100 } }, who = "Npc1" }
w = from(ways(), "vendor") eq(w.costs[1].qty, 100, "what we saw there counts more") eq(w.cost, 5, "with its gold")
OneButtonGoldDB.special[50].stock = 0 eq(from(ways(), "vendor"), nil, "sold out too")
OneButtonGoldDB.special[50].who = "Npc2"
w = from(ways(), "vendor") eq(w.cost, 60, "another seller's stock and price do not apply") eq(w.costs[1].qty, 240, "keep this seller's own terms")
att[1].cost = { { "c", 3402, 240 } }
w = from(ways(), "vendor")
local priced = ns.Planner.PriceWay(w, function() return 240 end)
eq(priced and priced.cost, 0, "a currency-only list has no copper cost")
eq(w.about, true, "the listed price is still unverified")
ns.Sources.SeenSpecial(50, "Npc1", 5, { token }, 1)
ns.Sources.SeenSpecial(50, "Npc2", 17, { token }, 2)
ns.Sources.AbsentSpecial("Npc2", {})
eq(ns.Sources.SpecialOffer(50, "Npc2").stock, 0, "only that seller is sold out")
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
start() eq(#ways(nil, {}), 0, "no known source") ATTC, GetLibQuestieDB = nil, nil
