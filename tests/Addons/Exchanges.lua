local G = ...
local eq = G.eq

G.new()
local cached
local quest = { questID = 600, key = "questID", g = { { objectiveID = 2, cost = { { "i", 50, 4 } } } } }
local starter = { questID = 601, key = "questID", qs = 78, minReputation = { 7, 300 }, maxReputation = { 7, 2000 } }
local starters = { questID = 602, key = "questID", qss = { 74, 75 }, g = quest.g }
local filled = { key = "itemID", itemID = 78, b = 1 }
local used = { key = "itemID", itemID = 80, spellID = 900, g = { filled } }
local random = { key = "itemID", itemID = 81, spellID = 901, g = { filled, { key = "itemID", itemID = 79, b = 1 } } }
local function offer(npc, qty)
  return { itemID = 82, cost = { { "c", 20, qty } }, b = 1, minReputation = { 7, 300 }, maxReputation = { 7, 2000 }, parent = { npcID = npc } }
end
local offers = { offer(12, 4), offer(10, 4), offer(11, 6), offer(10, 9), { itemID = 88, providers = { { "c", 20 } }, parent = { npcID = 10 } } }
ATTC = {
  AddEventHandlerOnce = function(event, fn) eq(event, "OnDataCached", "wait for the database") cached = fn end,
  GetRawFieldContainer = function(field)
    if field == "questID" then return { [600] = { quest }, [601] = { starter }, [602] = { starters } } end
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
eq(records.q600.takes[1][1].key, "i50", "the objective item")
eq(records.q600.takes[1][1].qty, 4, "the objective count")
eq(records.q601.by.quest, 601, "which quest the item starts")
eq(records.q601.by.starter, 78, "the item that starts it")
eq(records.q601.takes[1][1].key, "i78", "one starter is an input")
eq(records.q601.takes[1][1].qty, 1, "one copy")
eq(records.q601.limits.min[1], 7, "which standing")
eq(records.q601.limits.min[2], 300, "its minimum")
eq(records.q601.limits.max[2], 2000, "and ceiling")
eq(records.q602, nil, "the exchange needs one unambiguous starter")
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
for id in pairs(records) do eq(id:find("^v88"), nil, "a provider is not a purchase") end
