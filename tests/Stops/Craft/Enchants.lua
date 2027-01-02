-- Exercises enchants that make no item: planned, bought for and cast for skill, without harm to the player's gear.
local G, S = ...
local eq, has = G.eq, G.has
local C, char

-- A leveler who knows enchant 90: two Item1 at 100 and one Item2 at 50 a cast, so 250.
local function enchanter(gear, loss, mode)
  G.start(true) G.professions, G.rank, G.cap, G.skill = { "Enchanting" }, 50, 75, { color = 0 }
  G.enchants, G.learned, G.list, G.gear = { [90] = true }, { [90] = true }, { 90 }, gear or { worn = { bound = true } }
  G.learn("Enchanting") G.meetMerchant()
  C, char = G.ns.Core, OneButtonGoldCharDB
  char.mode, char.loss = mode or "leveler", loss or 300
  C.MakePlan()
  return C.Lines()[1]
end
local function atWork(gear) -- with the materials, at the open profession
  local l = enchanter(gear)
  G.bag[1], G.bag[2] = 100, 50 S.open("Enchanting")
  return l
end
local function made() local e = S.entry("crafted") return e and e.qty or 0 end

local l = enchanter() eq(l.recipe, 90, "planned") eq(l.runs, 25, "up to the cap") eq(char.plan.points.Enchanting, 25, "for its skill")
OneButtonGoldFrame:Show() eq(G.ns.Time.Left() > 0, true, "its time is known") eq(S.phase("craft")[1].name, "Recipe 90", "shown by name") eq(S.phase("post"), nil, "nothing to post")
for _, r in ipairs(G.rows) do if r.text and r.text:find("Recipe 90", 1, true) and r.row then G.ns.UI.RowTooltip(r.row) end end
G.fire("AUCTION_HOUSE_SHOW") G.second() G.finish()
eq(S.checking():find("sell for enough") == nil, true, "no sale to check") G.results(1) has(S.text(), "Buy 50 Item1") G.fire("AUCTION_HOUSE_CLOSED")
enchanter() G.market[1] = { { 111, 5000 } } char.scanned = G.clock S.arrive(1) eq(S.text():find("Buy", 1, true), nil, "not above the limit")
eq(enchanter(nil, 0), nil, "none without a loss") eq(enchanter(nil, 200), nil, "nor above it") eq(char.plan.needs.Enchanting, 300, "which the plan tells")
for _, mode in ipairs({ "earner", "crafter", "cleaner" }) do eq(enchanter(nil, 300, mode), nil, mode) end

-- One he does not know yet is weighed like any other recipe to learn.
do
  local function lesson(gear, mode)
    enchanter(gear, 300, mode) G.enchants[91], G.list, G.learned = { [1] = 1 }, { 90, 91 }, { [90] = true }
    local schematic = C_TradeSkillUI.GetRecipeSchematic
    C_TradeSkillUI.GetRecipeSchematic = function(id)
      local s = schematic(id)
      if id == 91 then s.reagentSlotSchematics = { { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 1 } } } } end
      return s
    end
    G.learn("Enchanting")
    char.taught["Recipe 91"] = { cost = 100, skill = 1, level = 1, who = "Trainer" }
    local name = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id) return id == 91 and "Recipe 91" or name(id) end
    C.MakePlan() G.frameEnds(5)
    for _, l in ipairs(char.learn or {}) do if l.recipe == 91 then return l end end
  end
  local l = lesson() eq(l ~= nil and l.gain > 0, true, "the same points for less") eq(S.phase("learn")[1].name, "Recipe: Recipe 91", "shown by name")
  eq(lesson({}), nil, "not without an item for it") eq(lesson(nil, "earner"), nil, "nor where skill is worth nothing")
end

-- Only what is bound already, and has no enchant of the player.
for what, gear in pairs({ ["nothing to enchant"] = {}, ["not bound"] = { a = { bound = false } }, ["another enchant"] = { a = { bound = true, enchant = 7 } } }) do
  eq(enchanter(gear), nil, what) eq(S.logged("targetless", "no bound item"), true, what .. ": says why") eq(S.entry("skipped"), nil, "not as a missing tool")
end
l = atWork({ a = { bound = false }, b = { bound = true, enchant = 7 }, c = { bound = true } })
has(S.text(), "Craft 1 Recipe 90") C.Run() eq(G.casts[1], "c", "the safe one") eq(#G.casts, 1, "one cast")
eq(l.left, 24, "counted") eq(G.rank, 51, "a point gained") eq(l.toPost, 0, "nothing to sell") eq(made(), 1, "in the log") eq(G.gear.b.enchant, 7, "his own stays") eq(G.gear.c.enchant, 90, "ours")
G.clock = G.clock + 1 G.second() G.tick()

-- The next one replaces ours, and Blizzard asks. Only the player answers.
has(S.text(), "Craft 1 Recipe 90") C.Run() eq(#G.casts, 2, "ours may go") has(S.text(), "Answer the question")
C.Run() G.clock = G.clock + 60 has(S.text(), "Answer the question", "however long") C.Run() eq(#G.casts, 2, "never cast again meanwhile") eq(l.left, 24, "nor counted")
G.answerEnchant(false) G.clock = G.clock + 3 has(S.text(), "Craft 1 Recipe 90", "refused: offered again") eq(l.left, 24, "not counted")
C.Run() G.answerEnchant(true) eq(l.left, 23, "accepted: counted") eq(made(), 2, "both")
G.clock = G.clock + 1 G.second() G.tick()

-- His own enchant counts as his from the first moment, also right after one of ours.
l = atWork({ a = { bound = true } }) C.Run() G.gear.a.enchant = 7 C.Run() eq(#G.casts, 1, "never over his") eq(l.left, 0, "left out")
-- The link of the item may tell our enchant a little later.
l = atWork({ a = { bound = true } })
local link, old = C_Item.GetItemLink, true C_Item.GetItemLink = function(loc) return old and "|Hitem:50::::|h[a]|h" or link(loc) end
C.Run() old = false has(S.text(), "Craft 1 Recipe 90", "ours") G.tickers = {} G.gear.a.enchant = 7 C.Run() eq(l.left, 0, "his is not")

l = atWork({ c = { bound = true } }) C.Run() C.Run() G.answerEnchant(true) eq(l.left, 23, "two casts")
-- The item changed since: looked at again at the click, and the line goes when none is left.
G.gear.c.enchant = 8 C.Run() eq(#G.casts, 2, "nothing cast on what he enchanted since") eq(l.left, 0, "left out") eq(S.logged("changed", "no bound item"), true, "and told")

-- Interrupted: nothing is counted, and it is offered again.
l = atWork() C_TradeSkillUI.CraftEnchant = function() G.fire("UNIT_SPELLCAST_START", "player", "g", 90) G.fire("UNIT_SPELLCAST_INTERRUPTED", "player", "g", 90) end
C.Run() eq(l.left, 25, "interrupted") has(S.text(), "Craft 1 Recipe 90")

-- Skipped and refused like any other craft, and a new plan while one was begun.
atWork() C.Run() C.MakePlan() eq(C.Lines()[1].recipe, 90, "planned again") eq(#C.Lines(), 1, "once")
C.Skip(C.Lines()[1], true) eq(#C.Lines(), 0, "never again") eq(S.phase("never")[1].name, "Recipe 90", "by name") C.MakePlan() eq(#C.Lines(), 0, "not planned")

-- The game lists no items yet: unknown, so nothing is dropped, bought or cast until it had time to answer.
local function unlisted(gear)
  l = atWork(gear) char.recipes[90].target, G.unlisted = nil, true
  has(S.text(), "Looking for an item to enchant") eq(l.left, 25, "the line stays") eq(#G.casts, 0, "nothing cast")
end
unlisted() G.unlisted = nil has(S.text(), "Craft 1 Recipe 90", "listed after all")
unlisted() G.clock = G.clock + G.ns.ANSWER S.text() eq(l.left, 0, "dropped once it had time") eq(S.logged("changed", "no bound item"), true, "and says why")
l = atWork() G.gear = { d = { bound = false } } S.text() eq(l.left, 0, "at once when it lists items and none will do")

-- The item found while the profession was open counts while the game lists none, as long as it still will do.
l = atWork() G.unlisted = true has(S.text(), "Craft 1 Recipe 90") C.Run() eq(G.casts[1], "worn", "the same item")
for what, change in pairs({ sold = function() G.gear.worn = nil end, ["in the bank"] = function() G.gear.worn.bag = 6 end, ["with his enchant"] = function() G.gear.worn.enchant = 7 end }) do
  l = enchanter() G.unlisted = true change() S.arrive(1)
  eq(S.text():find("Buy", 1, true), nil, what .. ": no materials for it") G.clock = G.clock + G.ns.ANSWER S.text() eq(l.left, 0, what .. ": left out")
  C.MakePlan() eq(#C.Lines(), 0, what .. ": nor planned")
end

-- Listed only after the profession was read: kept, so that the plan goes on once it is closed.
l = atWork() char.recipes[90].target = nil S.text() G.closeProfession() G.unlisted = true S.text() eq(l.left, 25, "the line stays when the profession closes")
-- An enchant that has no item, such as for a shield, holds up no plan: the others show that the game has told.
l = atWork() G.enchants[92], G.unlisted = true, 92
char.recipes[92] = CopyTable(char.recipes[90]) char.recipes[92].recipe, char.recipes[92].key, char.recipes[92].target = 92, "r92", nil
G.ns.Sources.loading = false G.ns.Sources.Opportunities(nil, nil, true) eq(G.ns.Sources.loading, false, "nothing to wait for")
G.unlisted = true char.recipes[90].target = nil G.ns.Sources.Opportunities(nil, nil, true) eq(G.ns.Sources.loading, true, "none told of any: looks again")
G.clock = G.clock + G.ns.ANSWER G.ns.Sources.loading = false G.ns.Sources.Opportunities(nil, nil, true)
eq(G.ns.Sources.loading, false, "but not in each plan for ever: all had the same time")

-- The plan and the ledger count the same cost.
l = atWork() local expected = char.plan.profit eq(expected, -6250, "25 casts of 250")
while l.left > 0 do C.Run() if G.question then G.answerEnchant(true) end G.ns.Settled() end
eq(char.earned, expected, "Earned goes down by what the plan said") eq(S.entry("crafted").profit, expected, "the log too")
local told for _, r in ipairs(G.ns.UI.LogRows({})) do if r.text:find("Recipe 90", 1, true) then told = r.note or told end end
eq(told, G.ns.Signed(expected, G.ns.Rounded), "by its name")
has(G.tip(OneButtonGoldLogFrame.gold), "Enchants for skill") eq(G.tip(OneButtonGoldLogFrame.gold):find("Earlier sales", 1, true), nil, "its cost is no sale")

_G.StaticPopup_OnHide({}) -- another popup of the game, without a name: no error

do -- the materials were used up before the player says yes: the game refuses the cast, and nothing is counted
  local line = atWork({ worn = { bound = true } })
  C.Run() G.ns.Settled() local left, before = line.left, made()
  C.Run() eq(G.question ~= nil, true, "asks to replace ours")
  G.bag[1] = 0 G.answerEnchant(true)
  eq(G.bag[1], 0, "none is taken that is not there") eq(line.left, left, "still to do") eq(made(), before, "not made")
  eq(S.text():find("Answer the question", 1, true), nil, "no longer waits for an answer")
end

do -- the player puts on an enchant of his own while the game asks, and then agrees to ours: from then on it is ours
  local worn = { bound = true }
  atWork({ worn = worn })
  C.Run() G.ns.Settled() C.Run() eq(G.question ~= nil, true, "asks to replace ours")
  worn.enchant, worn.his = 7, true G.answerEnchant(true)
  eq(worn.enchant, 90, "replaced") eq(worn.his, nil, "no longer his") G.ns.Settled() has(S.text(), "Craft ", "so the next one may go on it")
end
