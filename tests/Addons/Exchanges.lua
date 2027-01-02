local G = ...
local eq = G.eq

G.new()
local cached
local quest = { questID = 600, key = "questID", qs = 50, g = {
  { objectiveID = 2, cost = { { "i", 50, 4 }, { "i", 51 }, { "i", 52, 2 } } },
  { objectiveID = 3, cost = { { "i", 50, 3 }, { "i", 51, 2 }, { "i", 52 }, { "g", 10 } } },
} }
local starter = { questID = 601, key = "questID", qs = 78, minReputation = { 7, 300 }, maxReputation = { 7, 2000 } }
local priced = { questID = 603, key = "questID", cost = 300000, g = { { objectiveID = 1, cost = { { "i", 53, 2 } } } } }
local asked = { questID = 604, key = "questID", qs = 78, cost = { { "i", 54, 1 } } }
local starters = { questID = 602, key = "questID", qss = { 74, 75 }, g = quest.g }
local filled = { key = "itemID", itemID = 78, b = 1 }
local used = { key = "itemID", itemID = 80, spellID = 900, g = { filled } }
local random = { key = "itemID", itemID = 81, spellID = 901, g = { filled, { key = "itemID", itemID = 79, b = 1 } } }
local function offer(npc, qty)
  return { itemID = 82, cost = { { "c", 20, qty } }, b = 1, minReputation = { 7, 300 }, maxReputation = { 7, 2000 }, parent = { npcID = npc } }
end
local offers = { offer(12, 4), offer(10, 4), offer(11, 6), offer(10, 9), { itemID = 88, providers = { { "c", 20 } }, parent = { npcID = 10 } } }
offers[#offers + 1] = offer(12, 4) -- repeated entries for the same seller do not repeat it in the offer
offers[#offers + 1] = { itemID = 83, cost = { { "i", 50 }, { "g", 10 }, { "c", 20, 2 }, { "i", 50, 1 }, { "c", 20, 3 } }, parent = { npcID = 12 } }
offers[#offers + 1] = { itemID = 83, cost = { { "g", 10 }, { "c", 20, 5 }, { "i", 50 } }, parent = { npcID = 10 } }
ATTC = {
  AddEventHandlerOnce = function(event, fn) eq(event, "OnDataCached", "wait for the database") cached = fn end,
  GetRawFieldContainer = function(field)
    if field == "questID" then return { [600] = { quest }, [601] = { starter }, [602] = { starters }, [603] = { priced }, [604] = { asked } } end
    if field == "itemID" then return { [80] = { used }, [81] = { random } } end
    if field == "currencyIDAsCost" then return { [20] = offers } end
  end,
}
G.login()
local ns = G.ns
local records = {}
local function collect() ns.EachATTExchange(function(r) records[r.id] = r end) end
collect()
eq(next(records), nil, "no partial index before the cache event")
cached()
collect()
local costs = records.q600.takes[1]
eq(#costs, 4, "one cost per key across objectives")
eq(costs[1].key, "g", "costs are sorted by key")
eq(costs[1].qty, 10, "the copper cost")
eq(costs[2].key, "i50", "the objective item also starts the quest")
eq(costs[2].qty, 7, "sum both objectives without adding a copy for the starter")
eq(costs[3].key, "i51", "the first unknown cost")
eq(costs[3].qty, nil, "a later known amount does not fill an unknown")
eq(costs[4].key, "i52", "the second unknown cost")
eq(costs[4].qty, nil, "a later unknown amount makes the sum unknown")
eq(records.q601.by.quest, 601, "which quest the item starts")
eq(records.q601.by.starter, 78, "the item that starts it")
eq(records.q601.takes[1][1].key, "i78", "one starter is an input")
eq(records.q601.takes[1][1].qty, 1, "one copy")
eq(records.q601.limits.min[1], 7, "which standing")
eq(records.q601.limits.min[2], 300, "its minimum")
eq(records.q601.limits.max[2], 2000, "and ceiling")
eq(records.q602, nil, "the exchange needs one unambiguous starter")
local both = records.q603.takes[1]
eq(both[1].key, "g", "a cost that is a plain number") eq(both[1].qty, 300000, "is copper") eq(both[2].key, "i53", "besides what its objective asks")
both = records.q604.takes[1]
eq(both[1].key, "i54", "the quest's own cost") eq(both[2].key, "i78", "besides its starter")
eq(records.u80.gives[1].key, "i78", "the item the use provides")
eq(records.u80.gives[1].qty, 1, "one item")
eq(records.u80.takes, nil, "the database does not know what using it takes")
eq(records.u81, nil, "multiple contents do not prove a specific reward")
local bought = records["v82:c20=4:7,300:7,2000"]
eq(bought.gives[1].key, "i82", "which item is sold")
eq(bought.takes[1][1].key, "c20", "which currency")
eq(bought.takes[1][1].qty, 4, "its price")
eq(table.concat(bought.place, ","), "10,12", "same offer at two sellers, in ID order")
eq(bought.by.vendor, bought.place, "the same sellers for the purchase and its place")
eq(bought.limits.min[2], 300, "its minimum")
eq(bought.limits.max[2], 2000, "and ceiling")
eq(bought.bound, true, "marked as bound")
eq(records["v82:c20=6:7,300:7,2000"].takes[1][1].qty, 6, "a different offer stays separate")
eq(records["v82:c20=9:7,300:7,2000"].place[1], 10, "also when the same seller has both")
local mixed = records["v83:c20=5,g=10,i50=nil::"]
eq(table.concat(mixed.place, ","), "10,12", "split and reordered prices share one offer")
eq(#mixed.takes[1], 3, "one cost per key for a purchase")
eq(mixed.takes[1][1].key, "c20", "the first cost in key order")
eq(mixed.takes[1][1].qty, 5, "the summed currency price")
eq(mixed.takes[1][2].key, "g", "the second cost in key order")
eq(mixed.takes[1][2].qty, 10, "the copper price")
eq(mixed.takes[1][3].key, "i50", "the third cost in key order")
eq(mixed.takes[1][3].qty, nil, "the unknown item cost")
for id in pairs(records) do eq(id:find("^v88"), nil, "a provider is not a purchase") end
