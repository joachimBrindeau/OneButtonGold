-- lua tests/ui.lua : runs the window against simulated frames. Layout still needs the real client.
local print = print
local G = dofile("tests/game.lua").new()
local eq = G.eq

local line = { unitCost = 1, price = 2, usual = 3, days = 6 }
local step, age, budget, ran, planned, skipped = { phase = "plan", text = "Make a plan" }, nil, 20000, 0, 0, nil
local lines = {}
local canScan, scanningNow, scans = false, false, 0
local stale, allowed = false, nil
local guided, fresh = {}, 0
local asked = 0
local setup
local C = { Setup = function() return setup end, Progress = function() return 0, 0 end, Planning = function() return false end, AskPlan = function() asked = asked + 1 end, Guide = function(s) guided = { s } end, Fresh = function() fresh = fresh + 1 G.ns.UI.Refresh() end, Stale = function() return stale end, Never = function(key, never) allowed = { key, never } end, CanScan = function() return canScan end, Scanning = function() return scanningNow end, Scan = function() scans = scans + 1 end, NextStep = function() return step end,
  Phases = function() return { { key = "buy", label = "Buy", items = { { id = 1, qty = 2, line = line } } }, { key = "post", label = "Post", items = { { id = 2, qty = 1 } } } } end,
  Budget = function() return budget end,
  SetBudget = function(c) budget = c end, MakePlan = function() planned = planned + 1 end,
  Run = function() ran = ran + 1 end, Skip = function(_, forever) skipped = forever and "never" or "once" end }
local on = {}
local left = 0
local ns = { LOSS = "Would lose %s each", Time = { Left = function() return left end }, Step = function(p, t, r) return { phase = p, text = t, run = r } end, at = {}, db = { size = { 410, 500 }, told = true }, Core = C, Planner = { Net = function(price) return price * 0.95 end }, char = {}, On = function(e, f) on[e] = f end, RecipeKey = function(id) return "r" .. id end, Sources = { OLD = 86400, ScanAge = function() return age end }, Lines = function() return lines end,
  Name = function(id) return "Item" .. id end, Money = function(c) return c .. "c" end }
ns.InReach = function() return false end
G.ns = ns G.load(ns, G.window)
ns.UI.Refresh() -- before login: must be harmless
ns.UI.Create()
eq(NextGoldFrame.w, 410, "opens as wide as it was left") eq(NextGoldFrame.h, 500, "and as high")
NextGoldFrame:SetSize(350, 600) NextGoldFrame.grip.resized(NextGoldFrame) eq(ns.db.size[2], 600, "a new size is kept")

ns.UI.Dock(G.frame()) eq(#G.rows, 0, "stays closed without a plan")
SlashCmdList.NEXTGOLD() eq(#G.rows, 2, "opens anywhere with no scan and no plan")
age, ns.char.plan = 90000, { profit = 500, spend = 300 }
G.rows[1].row.scripts.OnClick(G.rows[1].row, "LeftButton") eq(#G.rows, 3, "a step expands")
G.has(G.rows[1].row.sign.atlas, "list-minus") G.has(G.rows[2].row.text, "Item1") eq(G.rows[2].row.sign.shown, false, "no sign on an item")
G.has(G.rows[3].row.sign.atlas, "list-plus") eq(G.rows[3].row.mouse, true, "a step can be clicked")
local phases = C.Phases C.Phases = function() return {} end ns.UI.Refresh()
eq(#G.rows, 1, "never an empty window") eq(G.rows[1].text, "Nothing to do yet", "says so") eq(G.rows[1].row.sign.shown, false, "nothing to expand")
C.Phases = phases ns.UI.Refresh()
G.rows[1].row.scripts.OnEnter(G.rows[1].row) eq(#GameTooltip.lines, 0, "no tooltip on a step")
G.rows[2].row.scripts.OnEnter(G.rows[2].row) assert(#GameTooltip.lines >= 5, "item tooltip explains the price")
G.rows[2].row.scripts.OnClick(G.rows[2].row, "RightButton") G.menu["Never suggest"]() eq(skipped, "never", "right-click menu")
NextGold_Next() eq(ran, 1, "key does the next step when open")
SlashCmdList.NEXTGOLD() NextGold_Next() eq(ran, 1, "key only opens the window when closed")
SlashCmdList.NEXTGOLD() lines, step = { line }, { phase = "buy", text = "Buy", here = true, run = function() end }
G.rows = {} ns.UI.Dock(G.frame()) assert(#G.rows > 0, "docks and opens when there is something to do")
eq(NextGoldFrame.point, "RIGHT", "and never moves by itself")
G.rows = {} ns.UI.Dock(nil) assert(#G.rows > 0, "refreshes when Blizzard's window is not loaded yet")

-- Labels are held by both edges and nothing else, so the game cuts them at any size of the window.
for _, button in ipairs({ NextGoldFrame.go, NextGoldCastButton, G.rows[1].row }) do
  local points = button:GetFontString().points
  eq(points.LEFT and points.RIGHT, true, "both edges") eq(points.CENTER, nil, "not the center")
end

-- The gear beside the other icons makes another plan. The line of the plan is only text.
local gain, amount = NextGoldFrame.gain, NextGoldFrame.amount eq(gain.scripts.OnClick, nil, "only text") amount.scripts.OnClick(amount) eq(asked, 1, "asks for an amount") GameTooltip.lines = {} amount.scripts.OnEnter(amount) G.has(table.concat(GameTooltip.lines), "another amount") G.has(table.concat(GameTooltip.lines), "hard to sell")
ns.char.plan.budget = 1000 amount.scripts.OnEnter(amount) G.has(table.concat(GameTooltip.lines), "up to 1000c") ns.char.plan.budget = nil
ns.char.plan.spend = 40087 ns.UI.Refresh() eq(gain.text, "Spend 40100c   Expect +500c", "no coppers in a sum of gold") left = 1080 ns.UI.Refresh() eq(gain.text, "Spend 40100c   Expect +500c   Time 1080s", "and the time left") left = 0 ns.char.plan.spend = 1234567 ns.UI.Refresh() eq(gain.text, "Spend 1230000c   Expect +500c", "nor silver in a hundred") ns.char.plan.spend = 300
-- A step that casts a spell: only a secure button may do it, and nothing secure may be touched in combat.
local cast = NextGoldCastButton
eq(cast.shown, false, "no spell button on a normal step")
step = { phase = "craft", text = "Open Tailoring", spell = "Tailoring" } ns.UI.Refresh()
eq(cast.shown, true, "spell button offered") eq(cast.attributes.spell, "Tailoring", "casts the profession")
eq(cast.attributes.type, "spell", "as a spell") eq(cast.text, "Open Tailoring", "says what it does")
eq(G.keys.F, "NextGoldCastButton", "the next-step key casts too")
eq(cast.over, NextGoldFrame.go, "lies on the main button, so it follows every move and scale")
cast.attributes.spell = "untouched" ns.UI.Refresh() ns.UI.Dock(G.frame())
eq(cast.attributes.spell, "untouched", "a refresh between press and release changes nothing")
eq(cast.shown, true, "still offered after docking") eq(cast.over, NextGoldFrame.go, "still on the main button")
on.PLAYER_REGEN_DISABLED() on.UPDATE_BINDINGS() eq(cast.shown, false, "hidden when a fight starts, also when giving the key back tells of new bindings") eq(G.keys.F, nil, "key given back")
eq(cast.over, nil, "lets go of the window, or the fight would lock it")
G.combat = true ns.UI.Refresh() NextGold_Toggle() NextGold_Toggle() eq(cast.shown, false, "left alone in combat")
G.combat = false on.PLAYER_REGEN_ENABLED() eq(cast.shown, true, "back after the fight")
NextGold_Toggle() eq(cast.shown, false, "closes with the window") eq(G.keys.F, nil, "key given back on close")
NextGold_Toggle() step = { phase = "plan", text = "Make a plan" } ns.UI.Refresh() eq(cast.shown, false, "gone on the next step")
-- Buy items: how far along each one is, and why a product was chosen.
local item = { id = 1, qty = 7, line = { unitCost = 100, price = 200, usual = 300, days = 6 } }
C.Phases = function() return { { key = "buy", label = "Buy", items = { item } } } end
local function hover() ns.UI.Refresh() GameTooltip.lines = {} local r = G.rows[2].row r.scripts.OnEnter(r) return table.concat(GameTooltip.lines, "\n") end
G.has(hover(), "90% return") eq(G.rows[2].row.note.text, "x7", "quantity while progress is unknown")
item.bags, item.mail = 3, 4 G.has(hover(), "In mail") eq(G.rows[2].row.note.text, "7 of 14", "in the bags and the mail, out of all needed")
item.bags, item.mail = 0, 0 hover() eq(G.rows[2].row.note.text, "0 of 7", "nothing yet")
-- A material a check found too few of: the row says why, its tooltip what is made less of.
C.Phases = function() return { { key = "buy", label = "Changed", items = { { id = 1, qty = 0, why = "4 of 10 at 66c or less", cuts = { { id = 3, now = 2, was = 5 } } } } } } end
G.has(hover(), "Now making Item3") eq(G.rows[2].row.note.text, "4 of 10 at 66c or less", "why")
-- A craft in the list: a click opens its profession, which only a secure button may do.
local craft, over = { id = 1, qty = 7, line = item.line, spell = "Cooking", craft = {} }, NextGoldRowButton
local sought ns.Craft = { Find = function(l) sought = l end }
C.Phases = function() return { { key = "buy", label = "Craft", items = { craft } } } end
G.has(hover(), "Click to open Cooking and find it") eq(over.shown, true, "offered on the row") eq(over.over, G.rows[2].row, "over it")
eq(over.attributes.spell, "Cooking", "opens its profession") eq(over.attributes.type1, "spell", "with the left button") eq(over.attributes.type, nil, "only")
G.menu = {} over.scripts.PostClick(over, "RightButton", true) eq(next(G.menu), nil, "not on the press") over.scripts.PostClick(over, "RightButton", false)
eq(G.menu["Skip this time"] ~= nil, true, "the right-click menu still works")
over.scripts.PostClick(over, "LeftButton", true) eq(sought, nil, "not on the press") over.scripts.PostClick(over, "LeftButton", false) eq(sought, craft.craft, "and finds the recipe")
ns.UI.Refresh() eq(over.shown, true, "a refresh between press and release changes nothing")
over.row.data = { id = 2, item = { spell = "Tailoring" } } ns.UI.Refresh() eq(over.shown, false, "gone when the row shows another craft")
hover() over.scripts.OnLeave(over) eq(over.shown, false, "gone with the mouse") eq(over.over, nil, "lets go of the row")
hover() on.PLAYER_REGEN_DISABLED() eq(over.shown, false, "gone before a fight") G.combat = true hover() eq(over.shown, false, "not in a fight") G.combat = false
hover() NextGold_Toggle() eq(over.shown, false, "closes with the window") NextGold_Toggle()
craft.spell = nil hover() eq(over.shown, false, "not when the profession is already open")
sought = nil G.has(hover(), "Click to find it") G.rows[2].row.scripts.OnClick(G.rows[2].row, "LeftButton") eq(sought, craft.craft, "found in the open window")
-- The gear at the left of a row opens the same menu. The game shows it under the mouse.
do
  hover() local r = G.rows[2].row eq(r.menu.shown, true, "on a product") eq(r.gear.shown, true, "drawn with the highlight")
  G.menu = {} r.menu.scripts.OnClick(r.menu) eq(G.menu["Never suggest"] ~= nil, true, "the same menu")
  craft.spell = "Cooking" hover() eq(over.inset, 20, "the spell button leaves it free") eq(over.gear.shown, true, "and draws it too")
  craft.line = nil hover() eq(over.inset, 0, "a part has no menu: all of the row casts") eq(over.gear.shown, false, "no gear") eq(G.rows[2].row.menu.shown, false, "nor its button")
  craft.line, craft.spell = item.line, nil hover() eq(G.rows[1].row.menu.shown, false, "nothing to leave out on a step")
end
-- A material at the Auction House: a click shows the shopping list in Auctionator.
local shops = 0 ns.Auction = { Shop = function() shops = shops + 1 end } item.shop = true
C.Phases = function() return { { key = "buy", label = "Buy", items = { item } } } end
G.has(hover(), "in Auctionator") G.rows[2].row.scripts.OnClick(G.rows[2].row, "LeftButton") eq(shops, 1, "opens the list")
G.rows[2].row.scripts.OnClick(G.rows[2].row, "RightButton") eq(shops, 1, "not with the right button")
item.shop = nil hover() G.rows[2].row.scripts.OnClick(G.rows[2].row, "LeftButton") eq(shops, 1, "not away from the Auction House")
-- A recipe worth learning: what it costs, what it adds, and a click marks its vendor.
local pinned C.PinLesson = function(l) pinned = l end
local lesson = { id = 50, qty = 1, learn = { cost = 100, gain = 900, from = "vendor", about = true } }
C.Phases = function() return { { key = "buy", label = "Worth learning", items = { lesson } } } end
G.has(hover(), "mark the nearest vendor") eq(G.rows[2].row.note.text, "+800c", "what is left after its cost")
G.rows[2].row.scripts.OnClick(G.rows[2].row, "LeftButton") eq(pinned, lesson.learn, "marks it")
-- The line of the plan is about the plan only: what was earned is in the log.
do local plan = ns.char.plan ns.UI.Refresh() eq(gain.text, "Spend 300c   Expect +500c", "the plan") ns.char.plan = nil ns.UI.Refresh() eq(gain.text, "", "no plan") ns.char.plan = plan ns.UI.Refresh() end
-- Locked until every profession was open once: a list of them instead of the plan, and nothing to type or plan.
local normal = step
step = { phase = "craft", text = "Open Cooking", spell = "Cooking" }
setup = { { name = "Tailoring", spell = "Tailoring", read = true }, { name = "Cooking", spell = "Cooking", read = false } }
ns.UI.Refresh() eq(amount.shown, false, "no planning") G.has(NextGoldFrame.gain.text, "unlocks")
eq(#G.rows, 3, "a title and two professions") eq(G.rows[1].text, "Set up", "the title") eq(G.rows[1].note, "1 of 2", "progress") eq(G.rows[2].note, "Done", "read") eq(G.rows[3].note, "Click to open", "not read")
for _, r in ipairs(G.rows) do r.row.scripts.OnClick(r.row, "LeftButton") r.row.scripts.OnClick(r.row, "RightButton") end
G.rows[2].row.scripts.OnEnter(G.rows[2].row) eq(over.shown, false, "nothing to open") G.rows[3].row.scripts.OnEnter(G.rows[3].row)
eq(over.shown, true, "a click opens it") eq(over.attributes.spell, "Cooking", "the right one")
step, setup = normal, nil over.row:Hide() ns.UI.Refresh() eq(over.shown, false, "gone with its row, when the list gets shorter") eq(amount.shown, true, "planning again")
-- The rescan icon: says where to go, scans at the Auction House, and waits during a scan.
local function icon() ns.UI.Refresh() GameTooltip.lines = {} NextGoldFrame.rescan.scripts.OnEnter(NextGoldFrame.rescan) return table.concat(GameTooltip.lines, "\n") end
do local was = age age = 5 G.has(icon(), "Prices: 90s ago") age = nil G.has(icon(), "Scan with Auctionator first") age = was end -- never without a number
G.has(icon(), "Go to the Auction House") eq(NextGoldFrame.rescan.enabled, false, "not from here")
canScan = true G.has(icon(), "Click to scan again") eq(NextGoldFrame.rescan.enabled, true, "at the Auction House") NextGoldFrame.rescan.scripts.OnClick() eq(scans, 1, "scans")
canScan, scanningNow = false, true ns.UI.Refresh() eq(NextGoldFrame.rescan.shown, false, "not during a scan") scanningNow = false
-- The row of the current step opens by itself and closes when the step is done. What the player opened stays.
do
  C.Phases = function() return { { key = "a", label = "A", items = { { id = 1, qty = 1 } } }, { key = "b", label = "B", items = { { id = 2, qty = 1 } } } } end
  local function at(phase) step = { phase = phase, text = phase } ns.UI.Refresh() end
  local function click(i) G.rows[i].row.scripts.OnClick(G.rows[i].row, "LeftButton") end
  at("a") eq(#G.rows, 3, "opened") eq(G.rows[2].id, 1, "the right one") at("b") eq(#G.rows, 3, "one closes, one opens") eq(G.rows[3].id, 2, "the next")
  click(2) eq(#G.rows, 2, "closed by the player") at("b") eq(#G.rows, 2, "stays closed") click(1) at("a") at("b") eq(#G.rows, 4, "opened by the player: stays open")
  at("plan") eq(#G.rows, 3, "only that one") click(1) eq(#G.rows, 2, "all closed")
  -- An empty plan says why, without empty steps. Later lines replace the reason.
  local kept, had = ns.char.plan, lines lines = {} ns.char.plan = { profit = 0, spend = 0, why = { { "Not enough profit", 7 } } }
  C.Phases = function() return {} end
  ns.UI.Refresh() eq(#G.rows, 1, "only the reason") eq(G.rows[1].text, "Not enough profit", "says it") G.rows[1].row.scripts.OnEnter(G.rows[1].row) click(1)
  lines = had C.Phases = function() return { { key = "a", label = "A", items = { { id = 1, qty = 1 } } } } end
  ns.UI.Refresh() eq(G.rows[1].text, "A", "the plan again") ns.char.plan = kept ns.UI.Refresh() eq(NextGoldFrame.gain.text, "Spend 300c   Expect +500c", "cost and gain")
  -- Goods on hold are red, and only among what is to be posted.
  local sold = { id = 1, qty = 4, line = { held = 4, unitCost = 1, price = 2, usual = 3, days = 6 } }
  C.Phases = function() return { { key = "post", label = "Post", items = { sold } }, { key = "craft", label = "Craft", items = { sold } } } end
  at("post") click(3) eq(G.rows[2].note, "<red>Would lose 4c each</red>", "held, and why") eq(G.rows[4].note, "x4", "not a craft") click(3)
  -- Products never suggested, and recipes the player does not want.
  local item = { id = 1, qty = 1, never = "v1" } C.Phases = function() return { { key = "never", label = "Never suggested", items = { item } } } end
  at("never") eq(G.rows[2].note, "", "no quantity") G.has(hover(), "Click to allow it") click(2) eq(allowed[1], "v1", "this one") eq(allowed[2], nil, "allowed")
  item.never, item.learn = nil, { recipe = 90, cost = 1, gain = 2, from = "ah" } G.has(hover(), "right-click to leave it out")
  G.rows[2].row.scripts.OnClick(G.rows[2].row, "RightButton") G.menu["Never suggest"]() eq(allowed[1], "r90", "the recipe") eq(allowed[2], true, "dismissed")
  item.learn, item.bags, item.mail, item.limit = nil, 0, 0, 12 G.has(hover(), "Pay at most")
  -- The main button tells its key.
  for _, b in ipairs({ NextGoldFrame.go, cast }) do
    GameTooltip.lines = {} b.scripts.OnEnter(b) G.has(table.concat(GameTooltip.lines), "Your key: <F>") G.key = nil b.scripts.OnEnter(b) G.has(table.concat(GameTooltip.lines), "Set a key") G.key = "F"
  end
end
-- Items have their quality colour, and a modified click links them like anywhere in the game.
do
  C.Phases = function() return { { key = "buy", label = "Buy", items = { { id = 3, qty = 1, shop = true } } } } end
  step = { phase = "buy", text = "Buy" } ns.UI.Refresh() if not G.rows[2] then G.rows[1].row.scripts.OnClick(G.rows[1].row, "LeftButton") end
  G.has(G.rows[2].row.text, "<blue>Item3") local before = shops G.shift = true G.rows[2].row.scripts.OnClick(G.rows[2].row, "LeftButton") eq(G.linked, "link", "linked") eq(shops, before, "and nothing else") G.shift = nil
  eq(guided[1], step, "the arrow gets every step") eq(fresh > 0, true, "looks for newer prices when opened")
end
print("ui tests passed")
