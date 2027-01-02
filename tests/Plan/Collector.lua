-- Exercises the profile that collects recipes: its setting, the route, each step of it, and the window.
local G, S = ...
local eq, has, text = G.eq, G.has, S.text

do
  local listener, subscriptions, scheduled, refreshes, login = nil, 0, nil, 0, nil
  local ns = { On = function(events, fn) if events == "PLAYER_LOGIN" then login = fn end end, Core = { Collecting = function() return true end } }
  assert(loadfile(G.path("src/Plan/Recipes.lua")))("OneButtonGold", ns)
  ns.Exchanges = { OnChange = function(fn) listener, subscriptions = fn, subscriptions + 1 end }
  local timer = C_Timer
  ns.Sliced = function() end
  C_Timer = { After = function(_, fn) scheduled, refreshes = fn, refreshes + 1 end }
  login()
  ns.Recipes.RouteChanged()
  scheduled()
  assert(listener, "the collector subscribes after exchange facts can be loaded")
  listener()
  eq(refreshes, 2, "an exchange notification schedules exactly one more refresh")
  scheduled()
  ns.Recipes.RouteChanged()
  scheduled()
  eq(subscriptions, 1, "collector refreshes share one subscription")
  listener()
  eq(refreshes, 4, "after another refresh, one notification still schedules only one refresh")
  C_Timer = timer
end

local att, spots, C, char
-- Time goes on until the route is made again.
local function settle() for _ = 1, 6 do G.clock = G.clock + 1 G.second() G.frameEnds() end end
local vendor = G.soldEntry
-- Tailoring lists the recipes 90, 91 and 92, taught by the items 50, 51 and 52. The player knows 77.
local function start(change, window)
  G.new()
  G.professions, G.requires = { "Tailoring", "Cooking" }, "Requires Tailoring (300)"
  att, spots = {}, { [1] = { 30, 40 }, [2] = { 60, 40 }, [12] = { 80, 40 } }
  C = G.login(window) char, G.list = OneButtonGoldCharDB, { 77, 90, 91, 92 }
  local name = C_Spell.GetSpellName
  C_Spell.GetSpellName = function(id) return id >= 90 and id <= 92 and "Recipe" .. id or name(id) end
  G.ns.Published.recipes = { [50] = { 0, 90, 0, 0, 0, 0 }, [51] = { 0, 91, 0, 0, 0, 0 }, [52] = { 0, 92, 0, 0, 0, 0 } }
  GetLibQuestieDB = function() return {
    Support = G.zones(),
    Item = { GetAllIds = function() return {} end, vendors = function() end, npcDrops = function() end, objectDrops = function() end, questRewards = function() end },
    Npc = { name = function(id) return "Npc" .. id end, friendlyToFaction = function(id) return id < 10 and "H" or nil end, spawns = function(id) return spots[id] and { [10] = { spots[id] } } end },
    Enum = { raceMaskById = {} }, Object = {},
    Quest = { requiredRaces = function() end, requiredClasses = function() end, name = function() return "Errand" end, startedBy = function() return { { 2 } } end, requiredLevel = function() return 0 end, requiredSkill = function() end, requiredMinRep = function() end,
      preQuestSingle = function() end, preQuestGroup = function() end, specialFlags = function() return 0 end },
  } end
  G.allTheThings(att)
  char.read = { Cooking = true }
  if change then change() end
  G.learn("Tailoring") C.SetProfile("learner") G.learn("Tailoring") settle()
end
local function labels() local out = {} for i, p in ipairs(C.Phases()) do out[i] = p.label end return table.concat(out, ", ") end
local function section(label) for _, p in ipairs(C.Phases()) do if p.label == label then return p.items end end end

do -- The first leg is refined, even if the earning chain already includes a detour there.
  local ns, pays, detour
  start(function()
    ns = G.ns
    local here, a, b = ns.Here(), { name = "A" }, { name = "B" }
    ns.Here = function() return here end
    ns.Time.Rough = function(from, to) return from == here and (to == a and 30 or 80) or 40 end
    ns.Time.Way = function(from, to) return ns.Time.Rough(from or here, to) + 10 end
    ns.Time.Detour = function(place) return 1, place.name end -- the estimate can differ from what the chain paid
    ns.Exchanges.Ready = function() return true end
    ns.Exchanges.Quote = function()
      return function() return { gold = 0, seconds = 5 + detour, stops = { [pays] = detour } } end, function() return 0 end
    end
    ns.Sources.EachLesson = function(fn) fn(90, { prof = "Tailoring" }) fn(91, { prof = "Tailoring" }) end
    ns.Sources.Ways = function(id)
      local place = id == 90 and a or b
      return { { recipe = id, from = "vendor", stop = place.name, title = place.name, place = place, seconds = 5, cost = 0,
        costs = place.name == pays and { { key = "c1", qty = 1 } } or nil } }
    end
  end)
  eq(ns.Recipes.Totals().route.seconds, 100, "40 first leg + 50 second leg + 10 handling")
  for _, paid in ipairs({ 25, 40 }) do
    pays, detour = "A", paid ns.Recipes.RouteChanged() settle()
    local route = ns.Recipes.Totals().route
    eq(route.stops[1].title, "A", "the first stop does not change")
    eq(route.seconds, 105, "both route legs and all work, without the " .. paid .. "s detour")
  end
  pays, detour = "B", 25 ns.Recipes.RouteChanged() settle()
  eq(ns.Recipes.Totals().route.seconds, 130, "a later stop can need a separate prerequisite trip")
end

-- the setting
start() eq(C.Collecting().name, "Tailoring", "the first profession") C.SetCollecting(185) eq(C.Collecting().name, "Cooking", "the one we chose")
eq(char.collect, 185, "kept by its skill line") C = G.login() eq(C.Collecting().name, "Cooking", "after a reload")
C.SetProfile("earner") eq(C.Collecting(), nil, "not in other profiles") eq(G.ns.Recipes.Totals(), nil, "nor a route")

-- what is listed
start(function() att[90] = { vendor(50) } att[91] = { vendor(51, { minReputation = { 576, 9000 } }) } end)
eq(labels(), "Npc1, Not yet", "one stop, then what has to wait")
eq(C.Phases()[1].lead, "from", "each line of a stop says where its recipe comes from") eq(C.Phases()[2].lead, "from", "and so does what waits")
eq(section("Not yet")[1].learn.recipe, 91, "by its standing") has(section("Not yet")[1].learn.needs[1], "9000 standing") has(section("Not yet")[2].learn.needs[1], "Not on sale now")
eq(#C.Lines(), 0, "no plan for gold") local t = G.ns.Recipes.Totals() eq(t.known, 1, "known") eq(t.all, 4, "of all")
C.Never("r90", true) settle() eq(section("Npc1"), nil, "never suggested") C.Never("r90") settle() eq(#section("Npc1"), 1, "back again")

do -- another addon can load for longer than one look at it waits: the route is made again by itself
  local ready
  local function looks() for _ = 1, 40 do G.retry() G.frameEnds() end end
  local function later() for _ = 1, 60 do G.clock = G.clock + 1 G.second() G.retry() G.frameEnds() end end
  ready = false start(function() att[90] = { vendor(50) } ATTC.GetRawFieldContainer = function() return ready and {} or nil end end)
  looks() eq(section("Npc1"), nil, "AllTheThings still loads") ready = true later() eq(#section("Npc1"), 1, "its vendor, once it is ready")
  -- One item that still loads: only its recipe is looked at again, and it is found once it is there.
  local asked = {}
  ready = false start(function()
    att[90], att[91] = { vendor(50) }, { vendor(51) }
    local tip, ways = C_TooltipInfo.GetItemByID, G.ns.Sources.Ways
    C_TooltipInfo.GetItemByID = function(id) if id == 51 and not ready then return end return tip(id) end
    G.ns.Sources.Ways = function(id, ...) asked[id] = (asked[id] or 0) + 1 return ways(id, ...) end
  end)
  looks() eq(asked[91] >= asked[90] + 10, true, "only what still loads is looked at again and again")
  ready = true later() eq(#section("Npc1"), 2, "both, once it is there")
end
start(function() att[90] = { vendor(50) } att[91] = { vendor(51, { minReputation = { 576, 9000 } }) } end)

-- a vendor: led there, bought by a click at his real price, used, and gone
eq(text(), "Buy the recipe for Recipe90 from Npc1", "the first stop") eq(C.NextStep().near.x, 0.3, "with its place")
-- new auction mail can bring the gold for it, as in every profile
OneButtonGoldCharDB.posted.Item9 = { id = 9, qty = 1, cost = 10 } G.fire("UPDATE_PENDING_MAIL") has(text(), "Collect your auction mail", "the mail comes first")
OneButtonGoldCharDB.posted.Item9, OneButtonGoldCharDB.news = nil, nil eq(text(), "Buy the recipe for Recipe90 from Npc1", "then the recipe")
local function counter(goods)
  UnitName = function(unit) return unit == "npc" and "Npc1" or "Me" end
  G.npc, G.goods = "Creature-0-0-0-0-1-0", goods
  G.fire("MERCHANT_SHOW")
end
local gold = G.gold counter({ { id = 50, price = 80, stock = -1 } })
eq(G.gold, gold - 80, "at his price, without a click") eq(G.bag[50], 1, "once")
has(text(), "Close this window") G.fire("MERCHANT_CLOSED") eq(C.NextStep().item, 50, "then use it")
G.bag[50], G.learned[90] = nil, true G.fire("NEW_RECIPE_LEARNED", 90) settle()
eq(section("Npc1"), nil, "learned") eq(G.ns.Recipes.Totals().known, 2, "and counted") eq(#C.Lines(), 0, "still no plan for gold")

-- he does not have it, or asks too much
for what, goods in pairs({ ["not listed"] = { { id = 9, price = 5, stock = -1 } }, ["too dear"] = { { id = 50, price = 1e8, stock = -1 } } }) do
  start(function() att[90] = { vendor(50), { itemID = 50, cr = 12, parent = {} } } end)
  counter(goods) text() settle() eq(text():find("Buy Item50"), nil, what .. ": not bought") G.fire("MERCHANT_CLOSED") settle()
  eq(text(), "Get Recipe90 from Npc12", what .. ": the next way")
end

-- two from the same vendor: both are bought before the window has to close
start(function() att[90], att[91] = { vendor(50) }, { vendor(51) } end)
counter({ { id = 50, price = 80, stock = -1 }, { id = 51, price = 90, stock = -1 } })
eq(G.bag[50], 1, "the first") eq(G.bag[51], 1, "and the second") has(text(), "Close this window") G.fire("MERCHANT_CLOSED")
start(function() att[90] = { vendor(50) } end) -- paid, but no answer: opening him again does not pay twice
gold, G.slow = G.gold, true counter({ { id = 50, price = 80, stock = -1 } }) eq(G.gold, gold - 80, "paid")
G.fire("MERCHANT_CLOSED") G.clock = G.clock + G.ns.ANSWER G.fire("MERCHANT_SHOW") eq(G.gold, gold - 80, "once") G.slow = false G.fire("MERCHANT_CLOSED")
start(function() att[90] = { vendor(50) } end) G.bank[50] = 1 has(text(), "from your bank") -- a recipe in the bank
G.fire("BANKFRAME_OPENED") eq(G.bag[50], 1, "taken") has(text(), "Close this window") G.fire("BANKFRAME_CLOSED")

do -- a recipe that left the bags or the mail a moment ago: the old route still counts on it, until the new one is there
  start(function() att[90] = { vendor(50) } G.bag[50] = 1 end)
  eq(C.NextStep().item, 50, "in the bags: use it")
  G.bag[50] = nil text()
  G.fire("BAG_UPDATE_DELAYED") settle() eq(text(), "Buy the recipe for Recipe90 from Npc1", "then the way to another one")
end

do -- it leaves them while the first route still waits for another recipe
  local there = false
  start(function()
    att[90], att[91], G.bag[50] = { vendor(50) }, { vendor(51) }, 1
    local tip = C_TooltipInfo.GetItemByID
    C_TooltipInfo.GetItemByID = function(id) if id ~= 51 or there then return tip(id) end end
  end)
  G.bag[50] = nil G.fire("BAG_UPDATE_DELAYED") there = true
  for _ = 1, 3 do G.retry() settle() end
  eq(#(section("Npc1") or {}), 2, "both are bought")
end

do -- an item that never loads: one look waits at a time, and never for too long, however often the route is made again
  start(function()
    att[90] = { vendor(50) }
    local tip = C_TooltipInfo.GetItemByID
    C_TooltipInfo.GetItemByID = function(id) if id ~= 51 then return tip(id) end end
  end)
  for _ = 1, 30 do G.ns.Recipes.RouteChanged() for _ = 1, 30 do G.retry() G.frameEnds() end settle() end
  local waits, longest = 0, 0
  for _, t in ipairs(G.tickers) do
    if not t.dead and t.every and t.every >= G.ns.ANSWER then waits, longest = waits + 1, math.max(longest, t.every) end
  end
  eq(waits <= 1, true, "one look waits, not " .. waits) eq(longest <= 300, true, "for minutes at most, not " .. longest)
end

-- a special cost
local held = 0
local function tokens(change) start(function() C_CurrencyInfo.GetCurrencyInfo = function() return { name = "Token", quantity = held } end att[90] = { vendor(50, { cost = { { "c", 3402, 10 } } }) } if change then change() end end, true) end
tokens() eq(section("Npc1"), nil, "we have none") eq(section("Not yet")[1].short, true, "it waits for its currency")
held = 10 G.fire("CURRENCY_DISPLAY_UPDATE") settle() eq(#section("Npc1"), 1, "enough")
counter({ { id = 50, price = 0, stock = -1, extended = true, costs = { { 3402, 10, "Token" } } } })
eq(text(), "Buy Item50, 10 Token", "all that it costs") eq(G.bag[50], nil, "never by itself")
G.ns.UI.GoldTooltip({}) has(table.concat(GameTooltip.lines, " "), "10 of 10 Token") C.Run() eq(G.bag[50], 1, "bought by a click")

-- without AllTheThings nobody knows that it takes a currency, until we see it there
held = 0 tokens(function() att[90] = { vendor(50) } end) has(C.NextStep().about, "Unknown until you visit")
counter({ { id = 50, price = 0, stock = -1, extended = true, costs = { { 3402, 10, "Token" } } } }) text() settle()
eq(section("Npc1"), nil, "not enough of it") eq(section("Not yet")[1].short, true, "waits for its currency, not for a scan") eq(section("Not yet")[1].learn.costs[1].qty, 10, "with its real cost")

tokens(function()
  C_CurrencyInfo.GetCurrencyInfo = function() return { name = "Token", quantity = 0, maxQuantity = 0 } end
  local X = G.ns.Exchanges
  X.Ready, X.Missing = function() return true end, function() end
  X.Add({ id = "u51", by = { use = 51 }, takes = { { { key = "i51", qty = 1 } } },
    gives = { { key = "c3402", qty = 10 } } })
  G.scan["51"] = 100
end)
OneButtonGold_Toggle() settle() G.ns.UI.open.learn = true G.ns.UI.Refresh()
for _, row in ipairs(G.rows) do if row.text == "Recipe90" then row.row.scripts.OnEnter(row.row) end end
has(table.concat(GameTooltip.lines, " "), "10c and 1s")
held = 10 tokens() eq(#section("Npc1"), 1, "enough at the price AllTheThings knew")
counter({ { id = 50, price = 0, stock = -1, extended = true, costs = { { 3402, 20, "Token" } }, unloaded = true } })
text() settle() eq(#section("Npc1"), 1, "the listed recipe is not rejected while the cost loads")
eq(section("Npc1")[1].learn.about, true, "the guessed cost is not treated as an observed price")
G.goods[1].unloaded = nil G.fire("MERCHANT_UPDATE") settle()
eq(section("Not yet")[1].short, true, "the merchant's dearer price is a currency shortage, not an unavailable recipe")
eq(section("Not yet")[1].learn.costs[1].qty, 20, "the new amount is shown")
held = 20 G.fire("CURRENCY_DISPLAY_UPDATE") settle() eq(text(), "Buy Item50, 20 Token", "the route opens again at the actual price")

for _, unloaded in ipairs({ false, true }) do
  held = 10 tokens(function() table.insert(att[90], { itemID = 50, cr = 12, parent = {} }) end)
  has(text(), "from Npc1")
  counter({ { id = 50, price = 0, stock = 0, extended = true, costs = { { 3402, 10, "Token" } }, unloaded = unloaded } })
  settle() eq(section("Npc1"), nil, "sold out even if the price is still loading")
  eq(text(), "Get Recipe90 from Npc12", "does not lead back to the sold-out vendor")
  G.goods[1].stock, G.goods[1].unloaded = -1, nil G.fire("MERCHANT_UPDATE") settle()
  eq(text(), "Buy Item50, 10 Token", "the vendor is available when it restocks")
end

local function noRerouteForLoot()
  local route = G.ns.Recipes.Totals().route
  G.add(8, 1) settle()
  eq(G.ns.Recipes.Totals().route, route, "unrelated loot does not rebuild the route")
end
start(function() att[90] = { vendor(50) } end)
noRerouteForLoot()
start(function() att[90] = { vendor(50, { cost = { { "i", 9, 2 } } }) } G.bank[9] = 2 end)
eq(section("Not yet")[1].short, true, "the item payment is still in the bank")
noRerouteForLoot()
G.bank[9] = nil G.add(9, 2) settle()
eq(#section("Npc1"), 1, "withdrawing the payment opens the route")
G.add(9, -1) settle()
eq(section("Not yet")[1].short, true, "spending part of the payment locks the route again")

start(function() GetLibQuestieDB, ATTC, G.ns.Published.recipes = nil, nil, nil end) do
  local learn = section("No known source")[1].learn G.ns.Recipes.Skip(learn)
  eq(char.passed[G.ns.RecipeKey(learn.recipe)], 1, "a goal takes its turn on the route, also without a known source")
end

-- a quest and a creature
start(function() att[90] = { { itemID = 50, parent = { questID = 600 } } } end) eq(text(), "Get Recipe90 from the quest Errand", "a quest") eq(C.NextStep().near.x, 0.6, "who starts it")
do -- a quest that asks gold
  local function asks(gold) start(function() att[90] = { { itemID = 50, parent = { questID = 600, cost = { { "g", gold } } } } } end) return text() end
  has(asks(C.Budget()), "Get Recipe90 from the quest Errand", "one we can pay")
  eq(asks(C.Budget() + 1):find("Errand"), nil, "one above the budget is no stop")
end
start(function()
  att[90], att[91] = { { itemID = 50, cr = 12, parent = {} } }, { vendor(51) }
  ForeverDBAPI = { GetDrops = function(id) return id == 50 and { { source = "c12", chance = 0.02, looted = 500 } } or {} end }
end)
eq(text(), "Buy the recipe for Recipe91 from Npc1", "what is sure comes first") G.ns.Recipes.Skip(section("Npc1")[1].learn)
eq(text(), "Get Recipe90 from Npc12", "skipped: later") eq(C.Phases()[1].label, "Npc12", "and last in the list") eq(C.Phases()[1].key, "learn", "which opens where the button leads") eq(C.NextStep().about, "2% chance, about 50 kills", "what to expect")
G.bag[50] = 1 eq(C.NextStep().item, 50, "looted: use it") G.bag[50] = nil ForeverDBAPI = nil
start(function() att[90] = { { itemID = 50, cr = 13, parent = {} } } end) eq(C.NextStep().near, nil, "inside a dungeon") has(C.NextStep().about, "Drop chance unknown") has(C.NextStep().about, "Not on the map")

-- many stops: the next three, then the rest together. A quest is not free, and all needs are counted
start(function()
  G.list = { 77, 90, 91, 92, 93, 94 }
  for i = 1, 5 do att[89 + i], spots[11 + i] = { { itemID = 49 + i, cr = 11 + i, parent = {} } }, { 25 * i, 40 } end
end)
eq(labels(), "Npc12, Npc13, Npc14, Later stops", "not a section for each") eq(#section("Later stops"), 2, "the others") eq(C.Phases()[4].note, "2 stops", "counted")
has(C.Phases()[2].note, "away")
start(function() att[90] = { { itemID = 50, parent = { questID = 600 } } } end, true) OneButtonGold_Toggle() settle() G.ns.UI.Refresh()
for _, row in ipairs(G.rows) do if row.text == "Recipe90" then eq(row.lead, "Quest", "what it takes") eq(row.note, nil, "said once") end end
start(function() G.requires = "Requires Tailoring (301)" att[90] = { vendor(50, { minReputation = { 576, 9000 } }) } end, true) OneButtonGold_Toggle() G.ns.UI.open.level = true settle() G.ns.UI.Refresh()
local more for _, row in ipairs(G.rows) do if row.text == "Recipe90" then more = row.note end end eq(more, "Tailoring 301 +1 more", "all that it needs")

-- skipping: kept over a reload, and only offered where it changes something
do
  start(function() att[90], att[91], att[92] = { vendor(50) }, { vendor(51) }, { { itemID = 52, cr = 12, parent = {} } } end)
  local first = section("Npc1")[1]
  C.SkipItem(first)
  eq(C.NextStep().skip.learn.recipe, section("Npc1")[1].learn.recipe, "the first row is the next recipe after a partial skip")
  local order, sections = {}, {}
  for _, p in ipairs(C.Phases()) do
    eq(sections[p.key], nil, "each section opens independently")
    sections[p.key] = true
    for _, i in ipairs(p.items) do order[#order + 1] = i.learn.recipe end
  end
  eq(table.concat(order, ","), (first.learn.recipe == 90 and "91" or "90") .. ",92," .. first.learn.recipe,
    "each recipe appears once, with the skipped visit after the other stop")
end
do
  start(function() att[90] = { vendor(50) } end)
  G.ns.Recipes.Skip(section("Npc1")[1].learn, "Sold out")
  eq(section("Npc1"), nil, "a way that just closed is not shown as a stop")
  eq(section("Not yet")[1].short, "Sold out", "it waits with the reason before the route rebuilds")
  eq(text(), "Nothing to learn now", "the button does not lead to the closed way either")
end
do
  local function change() att[90], att[91] = { vendor(50) }, { { itemID = 51, parent = { npcID = 2, parent = { headerID = -58 } } } } end
  start(change) local first = C.Phases()[1].label
  C.SkipItem(C.Phases()[1].items[1]) eq(C.Phases()[1].label ~= first, true, "the other stop comes first")
  local passed = OneButtonGoldCharDB.passed or {} eq(passed.r90 or passed.r91, 1, "kept with all else that was skipped")
  start(function() att[90] = { vendor(50) } end)
  eq(section("Npc1")[1].waits, nil, "a stop can be skipped") eq(section("Not yet")[1].waits, true, "what has to wait anyway cannot")
  start(function() att[90] = { vendor(50) } end, true) OneButtonGold_Toggle() G.ns.UI.open.level = true settle() G.ns.UI.Refresh()
  for _, row in ipairs(G.rows) do
    if row.text == "Recipe90" or row.text == "Recipe91" then
      G.menu = {} row.row.scripts.OnClick(row.row, "RightButton")
      eq(G.menu["Skip this time"] ~= nil, row.text == "Recipe90", "in the menu of " .. row.text) eq(G.menu["Never suggest"] ~= nil, true, "both can be refused")
    end
  end
end
start() for _, id in ipairs({ 90, 91, 92 }) do C.Never("r" .. id, true) end settle()
eq(text(), "You refused every recipe that is left", "not that we know them all")

-- set up without a scan, and a mark that stays says so
start(function() char.scanned = nil end) eq(C.Setup(), nil, "no scan needed") char.read = {} for _, p in ipairs(C.Setup()) do eq(p.name:find("Scan"), nil, "nor asked for") end
start(function() att[90] = { vendor(50) } end) C.PinLesson(section("Npc1")[1].learn) eq(S.said("It stays until"), true, "says how to go on")

-- a trainer
start(function() char.taught.Recipe90 = { cost = 40, skill = 200, level = 1, who = "Npc1" } char.spots.Npc1 = { { name = "Npc1", map = 1, x = 0.1, y = 0.1, continent = 1, at = { x = 10, y = 10 }, folk = {} } } end)
eq(text(), "Learn Recipe90 from Npc1", "a trainer") UnitName = function() return "Npc1" end
G.services = { { name = "Recipe90", cost = 40, skill = 200, recipe = 90 } } G.fire("TRAINER_SHOW") G.frameEnds()
eq(text(), "Learn Recipe90, 40c", "his price") C.Run() settle() eq(char.lessons[90], nil, "learned by a click")

start(function() char.taught.Recipe90 = { cost = 40, skill = 200, level = 1, who = "Npc1" } end, true)
G.services = { { name = "Recipe90", cost = 40, skill = 200, recipe = 90 } }
eq(OneButtonGoldFrame.shown or false, false, "the window is closed") G.fire("TRAINER_SHOW") G.frameEnds()
eq(OneButtonGoldFrame.shown, true, "and opens at a trainer with something to learn, without a plan for gold")

-- goods of the old plan come first
C = S.bought() C.SetProfile("learner") settle() has(text(), "post") eq(S.line().toPost, 100, "nothing is dropped")

-- nothing to do, and missing addons
start(function() att[90] = { vendor(50, { minReputation = { 576, 9000 } }) } end) eq(text(), "Nothing to learn now", "says so") has(C.NextStep().about, "Leveler") GetLibQuestieDB, ATTC = nil, nil
start(function() GetLibQuestieDB, ATTC, G.ns.Published.recipes = nil, nil, nil end) eq(#section("No known source"), 3, "without any other addon") eq(C.Phases()[#C.Phases()].lead, nil, "no column where nothing is known") eq(text(), "You know every recipe with a known source", "and no error")
start(function() GetLibQuestieDB, ATTC, G.ns.Published.recipes = nil, nil, nil end, true) OneButtonGold_Toggle() settle() G.ns.UI.open.unknown = true G.ns.UI.Refresh()
for _, row in ipairs(G.rows) do if row.text == "Recipe92" then row.row.scripts.OnEnter(row.row) end end
has(table.concat(GameTooltip.lines, " "), "Blizzard's text")
G.new() C = G.login() C.SetProfile("learner") settle() eq(text(), "Learn a crafting profession first", "no profession")

-- the window
start(function() att[90] = { vendor(50) } char.scanned = nil end, true)
OneButtonGold_Toggle() settle() G.ns.UI.Refresh()
local frame = OneButtonGoldFrame
eq(G.rows[1].text, "Tailoring recipes", "the header") eq(G.rows[1].note, "1 of 4", "known of all")
OneButtonGoldLogFrame:Show() local takes -- what the route takes is in the log, with the rest of the plan
for _, r in ipairs(OneButtonGoldLogFrame.list.rows) do if r.text == "Route" then takes = r.note end end
has(takes or "", "At least ") eq(frame.gold, nil, "no bar under the list") OneButtonGoldLogFrame:Hide()
for _, row in ipairs(G.rows) do if row.item then row.row.scripts.OnEnter(row.row) end end
local seen = {} for _, row in ipairs(G.rows) do seen[row.text] = true end
eq(seen["Set up more addons"], true, "one line for the missing addons")
eq(seen.Recipe90, true, "the first stop is open")
ATTC, GetLibQuestieDB = nil, nil

-- a route that fails is not tried again at each frame, only by a click or when something changes
do
  local route, tries, fails = nil, 0, true
  start(function() att[90] = { vendor(50) } end, true) OneButtonGold_Toggle() settle()
  route, G.ns.Planner.Route = G.ns.Planner.Route, function(...) tries = tries + 1 if fails then error("broken") end return route(...) end
  C.SetCollecting(185) for _ = 1, 20 do pcall(settle) end
  eq(tries, 1, "tried once") has(text(), "Click to try again")
  fails = false C.Run() settle() eq(tries, 2, "by a click") eq(text(), "You know every recipe", "and it goes on")
  ATTC, GetLibQuestieDB = nil, nil
end

-- the places of a seller are looked up once, not for each new route
do
  local looks = 0
  start(function() att[90] = { vendor(50) } local find = C_Map.GetWorldPosFromMapPos C_Map.GetWorldPosFromMapPos = function(...) looks = looks + 1 return find(...) end end)
  local before = looks assert(before > 0, "looked up")
  G.ns.Recipes.RouteChanged() settle() eq(looks, before, "kept for the next route")
  ATTC, GetLibQuestieDB = nil, nil
end

do -- one way has one text, wherever it is shown
  local text = G.ns.Recipes.WayText
  eq(text({ from = "ah", title = "Auction House" }, "Cloak"), "Buy the recipe for Cloak at the Auction House", "a recipe on sale")
  eq(text({ from = "trainer" }, "Cloak", "Ann"), "Learn Cloak from Ann", "who stands nearest")
  eq(text({ from = "vendor", slots = 4 }, "Sack", "Bob"), "Buy Sack from Bob", "a bag is no recipe")
  eq(text({ from = "ah", slots = 4 }, "Sack", "Auction House"), "Buy Sack at the Auction House", "a bag on sale")
end
