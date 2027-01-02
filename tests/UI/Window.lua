-- Exercises the main window against simulated frames. Layout still needs the real client.
local G = ...
G.new()
local eq = G.eq

local line = { key = "r1", output = 1, unitCost = 1, price = 2, usual = 3, days = 6 }
local step, budget, ran, planned, skipped, skippedLine = { phase = "plan", text = "Make a plan" }, 20000, 0, 0, nil, nil
local lines = {}
local scanningNow = false
local stale, allowed = false, nil
local guided, fresh = {}, 0
local asked = 0
local setup
local C = { Setup = function() return setup end, Progress = function() return 0, 0 end, Planning = function() return false end, Continue = function() end, Guide = function(s) guided = { s } end, Fresh = function() fresh = fresh + 1 G.ns.UI.Refresh() end, Stale = function() return stale end, Never = function(key, never) allowed = { key, never } end, Scanning = function() return scanningNow end, NextStep = function() return step end,
  Phases = function() return { { key = "buy", label = "Buy", items = { { id = 1, qty = 2, line = line } } }, { key = "post", label = "Post", items = { { id = 2, qty = 1 } } } } end,
  Budget = function() return budget end,
  SetLimit = function(c) budget = c end, MakePlan = function() planned = planned + 1 end,
  Run = function() ran = ran + 1 end,
  SkipItem = function(item, never)
    skipped, skippedLine = never and "never" or "once", item.line
    if never and not item.line then allowed = { never, true } end
  end }
local on = {}
local left = 0
local ns = { LOSS = "Would lose %s each", Time = { Left = function() return left end, Away = function(near) return near.away end }, Step = function(p, t, r) return { phase = p, text = t, run = r } end, at = {}, logged = 0, db = { size = { 450, 500 } }, Core = C, Planner = { Net = function(price) return price * 0.95 end }, char = {}, On = function(e, f) on[e] = f end, LessonKey = function(l) return l.slots and "b" .. l.item or "r" .. l.recipe end, Sources = { Professions = function() return {} end, OLD = 86400 }, Lines = function() return lines end,
  Name = function(id) return "Item" .. id end, Money = function(c) return c .. "c" end, Rounded = function(c) return c .. "c" end, Signed = function(c, money) return "+" .. money(c) end }
ns.InReach = function() return false end
ns.Settling, ns.Redrawing = function() return false end, function() return false end
ns.Refresh, ns.RefreshStep = function() ns.UI.Refresh() end, function() ns.UI.ShowStep() end
local earned, tied = nil, 0
ns.TotalProfit = function() return 0 end
ns.Ledger, ns.AtWork = { Earned = function() return earned end, Coming = function() return 40, 50, { copper = 30, { name = "Item9", qty = 4, copper = 30 } } end }, function() return tied end
C.Collecting = function() end -- the profile that collects recipes has its own tests
C.Collects = function() return false end
local suggestion, refreshes = nil, 0
C.Suggestion = function() return suggestion end
C.RefreshPlan = function() refreshes = refreshes + 1 end
C.LossNeeded = function() return {} end
C.PaysForSkill = function() return false end -- so has the one that levels
local earner = { key = "earner", label = "Earner" }
C.Profile = function() return earner end
ns.Planner.PROFILES, ns.Planner.LabelWith = { earner }, function() return earner.label end
ns.Collector = { Totals = function() end }
ns.Exchanges = { Missing = function() end }
local timeLeft = ns.Time.Left
local text = { On = ns.On, Once = function(fn) return fn end }
G.load(text, function(f) return f == "src/Base/Items.lua" or f == "src/Base/Text.lua" end)
ns.ItemProgress, ns.Of, ns.Many, ns.Once, ns.Duration = text.ItemProgress, text.Of, text.Many, text.Once, text.Duration
local ways = { Sources = {} }
G.load(ways, function(f) return f == "src/Data/Recipes/Ways.lua" end)
ns.Sources.PriceUnknown = ways.Sources.PriceUnknown
ns.char.deliveries = {}
G.ns = ns G.load(ns, function(f)
  return G.window(f) or f:find("^src/Addons/") or f == "src/Plan/TimeLeft.lua" or f == "src/Plan/Deliveries.lua"
end)
ns.Time.Left = timeLeft
local missingAddons = ns.MissingAddons ns.MissingAddons = function() return {} end -- has its own test below
ns.UI.Refresh() -- before login: must be harmless
ns.UI.Create()
eq(OneButtonGoldFrame.w, 450, "opens as wide as it was left") eq(OneButtonGoldFrame.h, 500, "and as high")
OneButtonGoldFrame:SetSize(350, 600) OneButtonGoldFrame.grip.resized(OneButtonGoldFrame) eq(ns.db.size[2], 600, "a new size is kept")

ns.UI.Dock(G.frame()) eq(#G.rows, 0, "stays closed without a plan")
SlashCmdList.ONEBUTTONGOLD() eq(#G.rows, 2, "opens anywhere with no scan and no plan")
do -- the minimap button
  local button = OneButtonGoldMinimapButton
  eq(button.point, "CENTER", "has a first place")
  G.click(button) eq(OneButtonGoldFrame.shown, false, "the minimap button closes the window")
  G.click(button) eq(OneButtonGoldFrame.shown, true, "and opens it")
  G.has(G.tip(button), "Drag to move") GameTooltip.lines = {}
end
do -- the gold bar: only under the log, as the plan window would repeat it
  eq(OneButtonGoldFrame.gold, nil, "no bar under the plan")
  eq(OneButtonGoldFrame.go.points.BOTTOMRIGHT[2], 8, "the main button takes its place") eq(OneButtonGoldFrame.skip.points.BOTTOMRIGHT[2], 8, "with the skip button beside it")
  local bar = OneButtonGoldLogFrame.gold
  local function tip() return G.tip(bar) end
  eq(bar.moneyType, "STATIC", "not the player's gold") eq(bar.GoldButton.shown, false, "nor its coins")
  ns.UI.ShowGoldBar(tied) -- as the log does when it is drawn, which has its own tests
  eq(bar.earned.text, "Nothing earned yet", "says so") eq(bar.work.text, "", "nothing at work") eq(tip():find("Gold at work"), nil, "nor in its tooltip") eq(tip():find("Earned"), nil, "nor an amount that nobody earned")
  local estimate, calls = ns.Time.Left, 0
  ns.Time.Left = function() calls = calls + 1 return estimate() end
  earned, tied, left, ns.char.plan = 700, 300, 60, { profit = 500, spend = 300, time = 1800 } ns.UI.Refresh()
  eq(calls, 1, "a refresh estimates time once even with the log closed")
  ns.Time.Left = estimate
  eq(OneButtonGoldFrame.title, "One Button Gold", "nothing planned: only the name")
  C.Progress = function() return 1, 6 end ns.UI.Refresh() eq(OneButtonGoldFrame.title, "One Button Gold", "still only the name, however far the plan is") C.Progress = function() return 0, 0 end ns.UI.Refresh()
  ns.UI.ShowGoldBar(tied)
  eq(bar.earned.text, "Earned +700c", "earned") eq(bar.work.text, "Gold at work 300c", "and what is at work")
  G.has(tip(), "In your bags " .. GetMoney() .. "c") G.has(tip(), "In your mailbox 40c") G.has(tip(), "if all sell 50c") G.has(tip(), "Together " .. GetMoney() + 120 .. "c") G.has(tip(), "Sold, not delivered yet 30c") G.has(tip(), "Item9 x4 30c") G.has(tip(), "Earned +700c") G.has(tip(), "Gold at work 300c")
  ns.char.limit = 900 G.has(tip(), "Gold at work 300c of 900c")
  earned, tied, left, ns.char.limit, ns.char.plan = nil, 0, 0, nil, nil ns.UI.Refresh() ns.UI.ShowGoldBar(tied) eq(bar.work.text, "", "gone with the plan")
  GameTooltip.lines = {}
end
age, ns.char.plan = 90000, { profit = 500, spend = 300 }
G.click(G.rows[1].row) eq(#G.rows, 3, "a step expands")
G.has(G.rows[1].row.sign.atlas, "list-minus") G.has(G.rows[2].row.text, "Item1") eq(G.rows[2].row.sign.shown, false, "no sign on an item")
G.has(G.rows[3].row.sign.atlas, "list-plus") eq(G.rows[3].row.mouse, true, "a step can be clicked")
local phases = C.Phases C.Phases = function() return {} end ns.UI.Refresh()
eq(#G.rows, 1, "never an empty window") eq(G.rows[1].text, "Nothing to do yet", "says so") eq(G.rows[1].row.sign.shown, false, "nothing to expand")
C.Phases = phases ns.UI.Refresh()
G.rows[1].row.scripts.OnEnter(G.rows[1].row) eq(#GameTooltip.lines, 0, "no tooltip on a step")
G.rows[2].row.scripts.OnEnter(G.rows[2].row) assert(#GameTooltip.lines >= 5, "item tooltip explains the price")
G.click(G.rows[2].row, "RightButton") G.menu["Never suggest"]() eq(skipped, "never", "right-click menu")
OneButtonGold_Next() eq(ran, 1, "key does the next step when open")
SlashCmdList.ONEBUTTONGOLD() OneButtonGold_Next() eq(ran, 1, "key only opens the window when closed")
SlashCmdList.ONEBUTTONGOLD() lines, step = { line }, { phase = "buy", text = "Buy", here = true, run = function() end }
G.rows = {} ns.UI.Dock(G.frame()) assert(#G.rows > 0, "docks and opens when there is something to do")
eq(OneButtonGoldFrame.point, "RIGHT", "and never moves by itself")
do local drawn = G.rows ns.UI.Dock(nil) eq(G.rows, drawn, "an unchanged dock does not redraw") end

-- Labels are held by both edges and nothing else, so the game cuts them at any size of the window.
for _, button in ipairs({ OneButtonGoldFrame.go, OneButtonGoldCastButton, G.rows[1].row }) do
  local points = button:GetFontString().points
  eq(points.LEFT ~= nil and points.RIGHT ~= nil, true, "both edges") eq(points.CENTER, nil, "not the center")
end

-- The gear beside the other icons opens the settings.
ns.UI.AskSettings = function() asked = asked + 1 end
do -- the refresh icon beside the gear, and the row that suggests it
  local icon, planning = OneButtonGoldFrame.refresh, C.Planning
  G.click(icon) eq(refreshes, 1, "one click asks for a new plan")
  G.has(G.tip(icon), "still counts") G.has(G.tip(icon), "Click to make a new plan")
  local rows = #G.rows
  suggestion = "You learned Item3" ns.UI.Refresh()
  eq(#G.rows, rows + 1, "one row more") eq(G.rows[1].text, "Click to refresh your plan", "on top") eq(G.rows[1].note, suggestion, "with the reason")
  G.has(G.tip(icon), suggestion) G.click(G.rows[1].row) eq(refreshes, 2, "the row does the same")
  suggestion = nil C.Planning = function() return true end ns.UI.Refresh()
  eq(#G.rows, rows, "gone with the reason") eq(icon.enabled, false, "no second click while it is made") G.has(G.tip(icon), "is being made")
  C.Planning = planning ns.UI.Refresh() eq(icon.enabled, true, "then again") GameTooltip.lines = {}
end
local amount = OneButtonGoldFrame.amount G.click(amount) eq(asked, 1, "opens settings")
-- A step that casts a spell: only a secure button may do it, and nothing secure may be touched in combat.
local cast = OneButtonGoldCastButton
eq(cast.shown, false, "no spell button on a normal step")
step = { phase = "craft", text = "Open Tailoring", spell = "Tailoring" } ns.UI.Refresh()
eq(cast.shown, true, "spell button offered") eq(cast.attributes.spell, "Tailoring", "casts the profession")
eq(cast.attributes.type, "spell", "as a spell") eq(cast.text, "Open Tailoring", "says what it does")
eq(G.keys.F, "OneButtonGoldCastButton", "the next-step key casts too")
G.secondKey = "G" on.UPDATE_BINDINGS()
eq(G.keys.G, "OneButtonGoldCastButton", "adding a second key casts too without changing the first key")
G.secondKey = "H" on.UPDATE_BINDINGS()
eq(G.keys.G, nil, "the former second key is given back") eq(G.keys.H, "OneButtonGoldCastButton", "its replacement casts")
G.secondKey = nil on.UPDATE_BINDINGS() eq(G.keys.H, nil, "removing the second key gives it back")
eq(G.keys.F, "OneButtonGoldCastButton", "secondary key edits keep the primary override")
do -- other addons and macros can bind more keys than the game's own settings show
  local keys = GetBindingKey
  GetBindingKey = function() return "F", "G", "H" end on.UPDATE_BINDINGS()
  eq(G.keys.H, "OneButtonGoldCastButton", "a third key casts too")
  GetBindingKey = function() return "F", "G", "J" end on.UPDATE_BINDINGS()
  eq(G.keys.J, "OneButtonGoldCastButton", "so does another third key") eq(G.keys.H, nil, "and the former one is given back")
  GetBindingKey = keys on.UPDATE_BINDINGS() eq(G.keys.H, nil, "and is given back")
end
eq(cast.over, OneButtonGoldFrame.go, "lies on the main button, so it follows every move and scale")
cast.attributes.spell = "untouched" ns.UI.Refresh() ns.UI.Dock(G.frame())
eq(cast.attributes.spell, "untouched", "a refresh between press and release changes nothing")
eq(cast.shown, true, "still offered after docking") eq(cast.over, OneButtonGoldFrame.go, "still on the main button")
on.PLAYER_REGEN_DISABLED() on.UPDATE_BINDINGS() eq(cast.shown, false, "hidden when a fight starts, also when giving the key back tells of new bindings") eq(G.keys.F, nil, "key given back")
eq(cast.over, nil, "lets go of the window, or the fight would lock it")
for _, b in ipairs({ cast, OneButtonGoldRowButton }) do
  for _, name in ipairs({ "SetText", "SetAllPoints", "ClearAllPoints", "SetShown", "Show", "Hide", "SetHitRectInsets" }) do
    local method = b[name]
    b[name] = function(self, ...) assert(not G.combat, name .. " touched a secure control in combat") return method(self, ...) end
  end
end
G.combat = true G.secondKey = "G" on.UPDATE_BINDINGS() OneButtonGold_Toggle() OneButtonGold_Toggle() eq(cast.shown, false, "left alone in combat")
G.combat = false on.PLAYER_REGEN_ENABLED() eq(cast.shown, true, "back after the fight")
eq(G.keys.F, "OneButtonGoldCastButton", "the primary key is restored after combat")
eq(G.keys.G, "OneButtonGoldCastButton", "the second key set in combat is applied after combat")
G.secondKey = nil on.UPDATE_BINDINGS()
OneButtonGold_Toggle() eq(cast.shown, false, "closes with the window") eq(G.keys.F, nil, "key given back on close")
OneButtonGold_Toggle() step = { phase = "plan", text = "Make a plan" } ns.UI.Refresh() eq(cast.shown, false, "gone on the next step")
-- Buy items: how far along each one is, and why a product was chosen.
local item = { id = 1, qty = 7, line = { key = "r31", output = 1, unitCost = 100, price = 200, usual = 300, days = 6 } }
C.Phases = function() return { { key = "buy", label = "Buy", items = { item } } } end
local function hover() ns.UI.Refresh() return G.tip(G.rows[2].row) end
G.has(hover(), "A 90% return") eq(G.rows[2].text, "Item1 x7", "the amount after the name, as in the log") eq(G.rows[2].row.note.text, "", "nothing at the right")
item.bags, item.mail = 3, 4 G.has(hover(), "In mail") eq(G.rows[2].text, "Item1", "progress says the amount") eq(G.rows[2].row.note.text, "7 of 14", "in the bags and the mail, out of all needed")
item.bags, item.mail = 0, 0 hover() eq(G.rows[2].row.note.text, "0 of 7", "nothing yet")
do
  local function costs(price, extra) return price .. "c" .. (extra and " and " .. extra[1].qty .. " " .. ns.Name(1) or "") end
  ns.Sources.CostText = costs
  item.learn = { from = "vendor", cost = 45, costs = { { key = "i1", qty = 3 } }, gain = 90 }
  G.has(hover(), "45c and 3 Item1", "a worthwhile lesson explains the entire payment")
  item.learn, item.short = { from = "vendor", title = "Shop", stop = "shop", cost = 0 }, "Balance not known"
  G.has(hover(), item.short, "the tooltip explains why the route is closed")
  item.learn, item.short = nil, nil
end
-- A craft in the list: a click opens its profession, which only a secure button may do.
local craft, over = { id = 1, qty = 7, line = item.line, spell = "Cooking", craft = {} }, OneButtonGoldRowButton
local sought ns.Craft = { Find = function(l) sought = l end }
local inserted
C.Phases = function() return { { key = "buy", label = "Craft", items = inserted and { inserted, craft } or { craft } } } end
G.has(hover(), "Click to open Cooking and find it") eq(over.shown, true, "offered on the row") eq(over.over, G.rows[2].row, "over it")
eq(over.attributes.spell, "Cooking", "opens its profession") eq(over.attributes.type1, "spell", "with the left button") eq(over.attributes.type, nil, "only")
G.menu = {} over.scripts.PostClick(over, "RightButton", true) eq(next(G.menu), nil, "not on the press") over.scripts.PostClick(over, "RightButton", false)
eq(G.menu["Skip this time"] ~= nil, true, "the right-click menu still works")
over.scripts.PostClick(over, "LeftButton", true) eq(sought, nil, "not on the press") over.scripts.PostClick(over, "LeftButton", false) eq(sought, craft.craft, "and finds the recipe")
local drawn = G.rows
local newLine = { key = "r31", unitCost = 101, price = 300, usual = 300, days = 6 }
craft = { id = 1, qty = 7, line = newLine, spell = "Cooking", craft = { recipe = 31 } }
ns.UI.Refresh() eq(G.rows, drawn, "same appearance does not replace the list")
eq(over.shown, true, "a refresh between press and release keeps the offer")
over.scripts.PostClick(over, "LeftButton", false) eq(sought, craft.craft, "secure hover uses the latest craft on release")
G.menu["Skip this time"]() eq(skippedLine, newLine, "an already opened menu uses the latest line")
G.has(hover(), "Costs you 101c")
over.scripts.PostClick(over, "LeftButton", true)
craft = { id = 1, qty = 8, line = item.line, spell = "Cooking", craft = { recipe = 32 } }
ns.UI.Refresh() eq(G.rows ~= drawn, true, "changed quantity redraws")
eq(over.shown, true, "a compatible redraw keeps the pressed offer")
over.scripts.PostClick(over, "LeftButton", false) eq(sought, craft.craft, "release finds what the same spell now offers")
G.menu["Skip this time"]() eq(skipped, "once", "an open choice still works after a redraw") eq(skippedLine, craft.line, "it acts on the current line for the same product")
G.menu["Never suggest"]() eq(skipped, "never", "the other open choice still works") eq(skippedLine, craft.line, "it also acts on the current line")
G.releaseRow(OneButtonGoldFrame.list, G.rows[1].row) eq(over.shown, true, "nor does another row that scrolls out")
G.releaseRow(OneButtonGoldFrame.list, over.row)
eq(over.shown, false, "scrolling the hovered craft row out hides the secure button")
eq(over.over, nil, "the overlay is no longer anchored to the recycled row")
G.rows[2].row:Show() OneButtonGoldFrame.list.view.fill(G.rows[2].row, G.rows[2]) -- scroll back to the same item
hover()
local other = { id = 2, qty = 8, line = { key = "r33", output = 2, unitCost = 100, price = 200, usual = 300 }, spell = "Cooking", craft = { recipe = 33 } }
local owner = G.rows[2].row
inserted = other
ns.UI.Refresh() eq(G.rows[2].row, owner, "the menu owner now displays the inserted product")
skippedLine = nil
G.menu["Skip this time"]() eq(skippedLine, craft.line, "the menu still acts on the product that moved down")
skippedLine = nil
G.menu["Never suggest"]() eq(skippedLine, craft.line, "never still acts on the product that moved down")
inserted = nil hover()
craft = other
ns.UI.Refresh() eq(over.shown, false, "a different item with the same profession must get a fresh hover")
skippedLine = nil
G.menu["Skip this time"]() G.menu["Never suggest"]() eq(skippedLine, nil, "a menu from a recycled row must not act on either product")
sought = nil over.scripts.PostClick(over, "LeftButton", false) eq(sought, nil, "the old click cannot find the replacement recipe")
hover()
craft.spell = "Tailoring" ns.UI.Refresh() eq(over.shown, false, "gone when the row shows another craft")
craft.spell = "Cooking"
hover() over.scripts.OnLeave(over) eq(over.shown, false, "gone with the mouse") eq(over.over, nil, "lets go of the row")
hover() on.PLAYER_REGEN_DISABLED() eq(over.shown, false, "gone before a fight") G.combat = true hover() eq(over.shown, false, "not in a fight") G.combat = false
hover() OneButtonGold_Toggle() eq(over.shown, false, "closes with the window") OneButtonGold_Toggle()
craft.spell = nil hover() eq(over.shown, false, "not when the profession is already open")
sought = nil G.has(hover(), "Click to find it") G.click(G.rows[2].row) eq(sought, craft.craft, "found in the open window")
-- The gear at the left of a row opens the same menu. The game shows it under the mouse.
do
  hover() local r = G.rows[2].row eq(r.menu.shown, true, "on a product") eq(r.gear.shown, true, "drawn with the highlight")
  G.menu = {} G.click(r.menu) eq(G.menu["Never suggest"] ~= nil, true, "the same menu")
  craft.spell = "Cooking" hover() eq(over.inset, 20, "the spell button leaves it free") eq(over.gear.shown, true, "and draws it too")
  craft.line = nil ns.UI.Refresh() eq(over.shown, false, "the old gear hitbox cannot survive the redraw")
  hover() eq(over.inset, 0, "a part has no menu: all of the row casts") eq(over.gear.shown, false, "no gear") eq(G.rows[2].row.menu.shown, false, "nor its button")
  craft.line, craft.spell = item.line, nil hover() eq(G.rows[1].row.menu.shown, false, "nothing to leave out on a step")
end
-- A material at the Auction House: a click shows the materials in the Auction House.
local shops = 0 ns.Auction = { Shop = function() shops = shops + 1 end } item.shop = true
C.Phases = function() return { { key = "buy", label = "Buy", items = { item } } } end
G.has(hover(), "in the Auction House") G.click(G.rows[2].row) eq(shops, 1, "opens the list")
G.click(G.rows[2].row, "RightButton") eq(shops, 1, "not with the right button")
item.shop = nil hover() G.click(G.rows[2].row) eq(shops, 1, "not away from the Auction House")
eq(G.rows[2].row:GetHighlightTexture().alpha, 0, "losing the action redraws the highlight even with identical text")
-- A recipe worth learning: what it costs, what it adds, and a click marks its vendor.
local pinned C.PinLesson = function(l) pinned = l end
local lesson = { id = 50, qty = 1, learn = { cost = 100, gain = 900, from = "vendor", about = true } }
C.Phases = function() return { { key = "buy", label = "Worth learning", items = { lesson } } } end
G.has(hover(), "mark the nearest vendor") eq(G.rows[2].row.note.text, "+900c a plan", "what it adds") G.has(hover(), "1 plan")
lesson.learn.cost, lesson.learn.skill, lesson.learn.prof, lesson.learn.needs = 2000, 150, "Tailoring", { "Tailoring 150", skill = 150 } G.has(hover(), "3 plans") G.has(hover(), "Tailoring 150") G.has(hover(), "raise your skill")
eq(G.rows[2].row.note.text, "+900c a plan, needs skill 150", "the skill it waits for is in its line") eq(G.rows[2].lead, nil, "no first column unless the section has one")
lesson.learn.points = 3 hover() eq(G.rows[2].row.note.text, "about +3 skill, needs skill 150", "for a leveler too, in the same words") lesson.learn.points = nil
do -- A section can say where each recipe comes from, in a first column. The note does not say it again.
  local function from(way) return { id = 50, qty = 1, learn = way } end
  local ways = { from({ from = "vendor", cost = 1, gain = 2 }), from({ from = "trainer", cost = 1, gain = 2 }), from({ from = "ah", cost = 1, gain = 2 }),
    from({ from = "quest", title = "Q", stop = "questQ", farm = true, cost = 0 }), from({ from = "drop", title = "Wolf", stop = "dropWolf", farm = true, cost = 0 }),
    from({ from = "bags", cost = 1, gain = 2 }), from({ from = "craft", cost = 1, gain = 2 }), from({ cost = 1, gain = 2 }) }
  C.Phases = function() return { { key = "buy", label = "Worth getting", lead = "from", items = ways } } end
  ns.Collector.Chance = function() return "Drop chance unknown" end
  ns.UI.Refresh()
  for i, text in ipairs({ "Vendor", "Trainer", "AH", "Quest", "Drop", "In your bags", "Your plan", "" }) do
    eq(G.rows[i + 1].lead, text, "where recipe " .. i .. " comes from, in the words of the goods to buy")
  end
  eq(G.rows[5].note, nil, "a quest is not named twice") eq(G.rows[6].note, "Drop chance unknown", "what the column does not say stays")
  C.Phases = function() return { { key = "buy", label = "Worth getting", items = { ways[4] } } } end
  ns.UI.Refresh() eq(G.rows[2].note, "Quest", "without the column, the line still says it is a quest")
  ns.Collector.Chance = nil
  C.Phases = function() return { { key = "buy", label = "Worth learning", items = { lesson } } } end
  ns.UI.Refresh()
end
G.click(G.rows[2].row) eq(pinned, lesson.learn, "marks it")
do -- The tooltip promises a click exactly when the click does something.
  for _, case in ipairs({
    { "a shop without a known place", { from = "vendor", title = "Shop", stop = "vendorShop", cost = 100, gain = 900 } },
    { "a quest with a known place", { from = "quest", title = "Errand", stop = "questErrand", cost = 100, gain = 900, place = {} }, "Click to mark it on your map" },
    { "a trainer by his name", { from = "trainer", who = "Ann", cost = 100, gain = 900 }, "Click to mark the nearest trainer on your map" },
    { "the Auction House", { from = "ah", cost = 100, gain = 900 } },
  }) do
    local what, learn, hint = unpack(case, 1, 3)
    lesson.learn, pinned = learn, nil
    local told = hover():match("Click to mark[^\n]*")
    G.click(G.rows[2].row)
    eq(told, hint, what .. ": what the tooltip says") eq(pinned, hint and learn, what .. ": what the click does")
  end
end
do -- What a recipe costs and who has it reads the same in the list and in both tooltips.
  local function costs(price, extra) return price .. "c" .. (extra and " and " .. extra[1].qty .. " tokens" or "") end
  ns.Sources.CostText = costs
  for _, case in ipairs({
    { { from = "trainer", title = "Ann", place = {}, ask = true, cost = 0 }, "Costs Only the trainer tells his price", "Taught by Ann" },
    { { from = "vendor", title = "Shop", ask = true, cost = 0 }, "Costs Unknown until you visit", "Sold by Shop" },
    { { from = "vendor", title = "Shop", cost = 45, costs = { { key = "c9", qty = 3 } } }, "Costs 45c and 3 tokens", "Sold by Shop" },
    { { from = "ah", title = "Auction House", cost = 45 }, "Costs 45c", "Sold at the Auction House" },
  }) do
    local learn, cost, who = unpack(case)
    learn.stop = "stop" lesson.learn = learn
    G.has(hover(), cost) G.has(hover(), who) eq("Costs " .. G.rows[2].note, cost, "the list says the same")
    learn.gain, learn.worth = 900, 500
    G.has(hover(), cost) G.has(hover(), who) eq(hover():find("Worth paying up to 500c", 1, true) ~= nil, learn.ask or false, "a limit only for an unknown price")
  end
  lesson.learn = { from = "vendor", title = "Shop", stop = "stop", cost = 0, costs = {} }
  eq(hover():find("Costs", 1, true), nil, "an empty list of costs is no cost") eq(G.rows[2].note, "Free", "and the list says so")
  lesson.learn = { from = "trainer", who = 12, cost = 40, gain = 900 } G.has(hover(), "Taught by a trainer")
  lesson.learn = { from = "trainer", who = { 12 }, title = "Unknown place", stop = "trainerUnknown place", cost = 40, gain = 900 }
  G.has(hover(), "Taught by a trainer") -- one whose place nobody knows has no name either
  lesson.learn = { from = "bags", slots = 4, cost = 40, gain = 900 } G.has(hover(), "You have it in your bags") G.has(hover(), "Would bring after the cut 40c")
  lesson.learn = { from = "craft", slots = 4, cost = 40, gain = 900 } G.has(hover(), "Made by your plan")
end
-- Locked until every profession was open once: a list of them instead of the plan, and nothing to type or plan.
local normal = step
step = { phase = "craft", text = "Open Cooking", spell = "Cooking" }
setup = { { name = "Tailoring", spell = "Tailoring", read = true }, { name = "Cooking", spell = "Cooking", read = false } }
ns.UI.Refresh() eq(amount.shown, true, "settings are available while planning is locked")
eq(#G.rows, 3, "a title and two professions") eq(G.rows[1].text, "Set up to unlock planning", "the title") eq(G.rows[1].note, "1 of 2", "progress") eq(G.rows[2].note, "Done", "read") eq(G.rows[3].note, "Click to open", "not read")
for _, r in ipairs(G.rows) do G.click(r.row) G.click(r.row, "RightButton") end
G.has(G.rows[2].icon, "ReadyCheck-Ready") G.has(G.rows[3].icon, "ReadyCheck-Waiting")
G.rows[2].row.scripts.OnEnter(G.rows[2].row) eq(over.shown, false, "nothing to open") G.rows[3].row.scripts.OnEnter(G.rows[3].row)
eq(over.shown, true, "a click opens it") eq(over.attributes.spell, "Cooking", "the right one")
step, setup = normal, nil over.row:Hide() ns.UI.Refresh() eq(over.shown, false, "gone with its row, when the list gets shorter")
eq(OneButtonGoldFrame.rescan, nil, "nothing about scans to look after")
-- Why the step is what it is: only in the tooltip of the button, and no empty line without a reason.
do
  local function tip() ns.UI.Refresh() GameTooltip.lines = {} OneButtonGoldFrame.go.scripts.OnEnter(OneButtonGoldFrame.go) return GameTooltip.lines end
  step = { phase = "plan", text = "Make a plan", run = C.Run }
  eq(#tip(), 2, "the step and the key") eq(tip()[1], step.text, "all of its text, as the button may cut it")
  step = { phase = "plan", text = "Free 1 bag slot", about = "No room for 5 Item1" } eq(tip()[2], "No room for 5 Item1", "the reason") eq(#tip(), 2, "no key")
  step.near = { away = "3 min away" } eq(tip()[2], "No room for 5 Item1\n3 min away", "and how far to go") step.near = nil
  step.spell = "Cooking" G.combat = true eq(tip()[2], "No room for 5 Item1\nWaits until the fight is over", "a spell in a fight") G.combat, step.spell = false, nil
  eq(OneButtonGoldFrame.about, nil, "no row above the button repeats it")
  step.about = "No room for 2 Item1" ns.UI.ShowStep() eq(GameTooltip.lines[2], "No room for 2 Item1", "follows the step under the mouse")
  GameTooltip.owner = nil step.about = "Other" ns.UI.ShowStep() eq(GameTooltip.lines[2], "No room for 2 Item1", "never takes the tooltip of something else")
  step = normal ns.UI.Refresh()
end
-- The row of the current step opens by itself and closes when the step is done. What the player opened stays.
do
  C.Phases = function() return { { key = "a", label = "A", items = { { id = 1, qty = 1 } } }, { key = "b", label = "B", items = { { id = 2, qty = 1 } } } } end
  local function at(phase) step = { phase = phase, text = phase } ns.UI.Refresh() end
  local function click(i) G.click(G.rows[i].row) end
  at("a") eq(#G.rows, 3, "opened") eq(G.rows[2].id, 1, "the right one") at("b") eq(#G.rows, 3, "one closes, one opens") eq(G.rows[3].id, 2, "the next")
  eq(G.rows[1].active, false, "not the current step") eq(G.rows[2].active, true, "the current one stands out")
  click(2) eq(#G.rows, 2, "closed by the player") at("b") eq(#G.rows, 2, "stays closed") click(1) at("a") at("b") eq(#G.rows, 4, "opened by the player: stays open")
  at("plan") eq(#G.rows, 3, "only that one") click(1) eq(#G.rows, 2, "all closed")
  -- An empty plan says why, without empty steps. Later lines replace the reason.
  local kept, had = ns.char.plan, lines lines = {} ns.char.plan = { profit = 0, spend = 0, why = { { "Not enough profit", 7 } } }
  C.Phases = function() return {} end
  ns.UI.Refresh() eq(#G.rows, 1, "only the reason") eq(G.rows[1].text, "Not enough profit", "says it") G.rows[1].row.scripts.OnEnter(G.rows[1].row) click(1)
  GameTooltip.lines = {} G.rows[1].row.scripts.OnEnter(G.rows[1].row)
  eq(#GameTooltip.lines, 0, "an uncut reason needs no tooltip")
  local longName, longNote = ("Why the plan is empty. "):rep(30), "Soulbound, use it or sell it to a vendor"
  local window = OneButtonGoldFrame
  local width, height = window:GetSize()
  window:SetSize(440, height)
  ns.char.plan.why[1] = { longName, longNote } ns.UI.Refresh()
  local drawn, row = G.rows, G.rows[1].row
  eq(row.note:IsTruncated(), true, "the long note is clipped at minimum width")
  eq(row:GetWidth() - row.note:GetWidth() - 16 >= 180, true, "a long name still has room at minimum width")
  row.scripts.OnEnter(row)
  G.has(table.concat(GameTooltip.lines, "\n"), longName) G.has(table.concat(GameTooltip.lines, "\n"), longNote)
  window:SetSize(700, height)
  eq(G.rows, drawn, "resizing does not replace the list")
  eq(row.note:IsTruncated(), false, "the same note fits in a wide window")
  window:SetSize(440, height)
  eq(row.note:IsTruncated(), true, "the note gives room back to the name when narrowed")
  window:SetSize(width, height)
  lines = had C.Phases = function() return { { key = "a", label = "A", items = { { id = 1, qty = 1 } } } } end
  ns.UI.Refresh() eq(G.rows[1].text, "A", "the plan again") ns.char.plan = kept ns.UI.Refresh()
  -- Goods on hold are red, and only among what is kept. What each is kept for has a column of its own, there only.
  local sold = { id = 1, qty = 4, kept = "sale", line = { output = 1, held = 4, unitCost = 1, price = 2, usual = 3, days = 6 } }
  C.Phases = function() return { { key = "keep", label = "Keep", lead = "kept", items = { sold } }, { key = "craft", label = "Craft", items = { sold } } } end
  at("keep") click(3) eq(G.rows[2].note, "<red>Would lose 4c each</red>", "held, and why") G.has(G.rows[4].text, " x4")
  eq(G.rows[2].lead, "Future sale", "what it is kept for") eq(G.rows[4].lead, nil, "no such column in another section") click(3)
  sold.line.unitCost = 10 G.has(hover(), "Brings now, after the cut 6c") sold.line.unitCost = 1
  -- Products never suggested, and recipes the player does not want.
  C.Phases = function() return { { key = "keep", label = "Keep", lead = "kept", items = { { id = 1, qty = 10, why = "Not in this plan", kept = "craft" }, { id = 2, qty = 0, why = "Sells too low" } } } } end
  at("keep") eq(G.rows[2].note, "Not in this plan", "why") G.has(G.rows[2].text, " x10") eq(G.rows[3].text:find(" x"), nil, "no amount of nothing")
  eq(G.rows[2].lead, "Future craft", "for a craft") eq(G.rows[3].lead, "", "the names still line up while nobody knows what for")
  for what, text in pairs({ tool = "Tool", own = "Own use" }) do
    C.Phases = function() return { { key = "keep", label = "Keep", lead = "kept", items = { { id = 1, qty = 1, why = "Soulbound", kept = what } } } } end
    ns.UI.Refresh() eq(G.rows[2].lead, text, what)
  end
  -- All there is to buy is one section, which tells where: also in the tooltip, as the column cuts a long name.
  local function buying(source, seller) return { id = 1, qty = 1, source = source, seller = seller, bags = 0, mail = 0 } end
  local function bought(...) return { { key = "buy", label = "Buy", lead = "seller", items = { ... } } } end
  C.Phases = function() return bought(buying("vendor", "Trader Bob"), buying("vendor"), buying("ah", "Auction House")) end
  at("vendor") eq(G.rows[2].lead, "Trader Bob", "opens for a vendor, by name") G.has(hover(), "Buy from Trader Bob")
  eq(G.rows[3].lead, "Vendor", "nobody knows who") eq(G.rows[4].lead, "AH", "the Auction House")
  at("ah") eq(#G.rows, 4, "stays open for the Auction House")
  do -- How many are left to buy has a column of its own, and the cost is at the end of the line.
    local token = { id = 1, qty = 1, source = "vendor", seller = "Trader Bob", note = "45 Token" }
    local some = buying("ah", "Auction House") some.qty, some.bags, some.note = 12, 3, "60c"
    C.Phases = function() return bought(token, some) end
    at("vendor") eq(G.rows[2].row.count.text, 1, "one, not 0 of 1") eq(G.rows[2].text, "Item1", "not after the name too") eq(G.rows[2].note, "45 Token", "its currency")
    G.has(hover(), "Buy from Trader Bob")
    eq(G.rows[3].row.count.text, 12, "what is left to buy") eq(G.rows[3].note, "60c", "its gold")
    some.qty = 11 ns.UI.Refresh() eq(G.rows[3].row.count.text, 11, "drawn again as goods arrive")
  end
  -- What is fetched says what it is for, in the same column.
  for what, text in pairs({ craft = "For a craft", delivery = "For delivery", post = "To post", vendor = "To vendor", back = "Returned", left = "Left over", tool = "Tool" }) do
    C.Phases = function() return { { key = "bank", label = "Get from bank", lead = "use", items = { { id = 1, qty = 3, use = what } } } } end
    at("bank") eq(G.rows[2].lead, text, what) eq(G.rows[2].text, "Item1 x3", "its amount stays after the name")
  end
  do -- A word that the column cuts is told in the tooltip. A seller is not told twice: the tooltip names him already.
    C.Phases = function() return { { key = "bank", label = "Get from bank", lead = "use", items = { { id = 1, qty = 3, use = "delivery" } } } } end
    at("bank") eq(hover():find("For delivery", 1, true), nil, "a word that fits is not repeated")
    local lead = G.rows[2].row.lead
    lead.GetUnboundedStringWidth = function() return 200 end
    G.has(hover(), "For delivery")
    C.Phases = function() return bought(buying("vendor", "Trader Bob")) end
    at("vendor") eq(select(2, hover():gsub("Trader Bob", "")), 1, "a seller is named once")
    lead.GetUnboundedStringWidth = nil
  end
  local item = { id = 1, qty = 1 } C.Phases = function() return { { key = "learn", label = "Worth getting", items = { item } } } end at("learn")
  item.learn = { recipe = 90, cost = 1, gain = 2, from = "ah" } G.has(hover(), "skip it or never suggest it")
  item.waits = true ns.UI.Refresh() eq(hover():find("skip it", 1, true), nil, "its menu cannot skip it now") G.has(hover(), "never suggest it")
  item.waits = nil ns.UI.Refresh()
  G.click(G.rows[2].row, "RightButton") G.menu["Never suggest"]() eq(allowed[1], "r90", "the recipe") eq(allowed[2], true, "dismissed")
  item.learn = { item = 60, slots = 10, cost = 1, gain = 2, from = "ah" } G.has(hover(), "Bag slots +10") G.has(hover(), "More room saves trips")
  G.click(G.rows[2].row, "RightButton") G.menu["Never suggest"]() eq(allowed[1], "b60", "the bag")
  item.learn, item.bags, item.mail, item.limit = nil, 0, 0, 12 G.has(hover(), "Pay at most")
  -- The main button tells its key.
  local previous = step
  for _, offer in ipairs({ { run = C.Run, button = OneButtonGoldFrame.go }, { spell = "Cooking", button = cast } }) do
    step = { phase = "plan", text = "Make a plan", run = offer.run, spell = offer.spell } ns.UI.ShowStep()
    local b = offer.button
    G.has(G.tip(b), "Your key: <F>") G.key = nil b.scripts.OnEnter(b) G.has(table.concat(GameTooltip.lines), "Set a key") G.key = "F"
  end
  step = previous ns.UI.ShowStep()
end
-- Items have their quality colour, and a modified click links them like anywhere in the game.
do
  C.Phases = function() return { { key = "buy", label = "Buy", items = { { id = 3, qty = 1, shop = true } } } } end
  step = { phase = "buy", text = "Buy" } ns.UI.Refresh() if not G.rows[2] then G.click(G.rows[1].row) end
  G.has(G.rows[2].row.text, "<blue>Item3") local before = shops G.shift = true G.click(G.rows[2].row) eq(G.linked, "link", "linked") eq(shops, before, "and nothing else") G.shift = nil
  eq(guided[1], step, "the arrow gets every step") eq(fresh > 0, true, "looks for newer prices when opened")
end
-- It opens by itself only where there is something to do.
do
  local plan = ns.char.plan
  local function opens(ah, planned, some, s)
    OneButtonGoldFrame:Hide() ns.at.ah, ns.char.plan, lines, step = ah, planned and { profit = 0, spend = 0 } or nil, some and { line } or {}, s
    ns.UI.Dock(G.frame()) return OneButtonGoldFrame.shown
  end
  local function go() end
  local again, buy, away = { phase = "plan", text = "Make a plan", run = go }, { phase = "ah", text = "Buy", here = true, run = go }, { phase = "vendor", text = "Go", run = go }
  eq(opens(true, true, false, again), true, "the next plan at the Auction House") eq(opens(nil, true, false, again), false, "not elsewhere") eq(opens(true, false, false, again), false, "nor before the first plan")
  eq(opens(nil, true, true, buy), true, "work here") eq(opens(nil, true, false, buy), false, "nothing in the plan") eq(opens(true, true, true, away), false, "work elsewhere")
  local waits = { phase = "ah", text = "Checking price: ", here = true }
  eq(opens(true, true, true, waits), true, "price checks at the Auction House") eq(opens(nil, true, true, waits), false, "nothing to click at another stop")
  ns.at.ah, ns.char.plan = nil, plan
end
-- The addons that are missing: part of the setup, and one closed section under the plan after it.
do
  local kept, phases, exists = lines, C.Phases, C_AddOns.DoesAddOnExist
  local loader, tomtom, tsm, db, att, nav, loadable = QuestieLoader, TomTom, TSM_API, GetLibQuestieDB, ATTC, Polestar, C_AddOns.IsAddOnLoadable
  ns.MissingAddons, lines, C.Phases = missingAddons, {}, function() return {} end
  QuestieLoader, TomTom, TSM_API, GetLibQuestieDB, ATTC, Polestar = nil, nil, nil, nil, nil, nil
  C_AddOns.DoesAddOnExist = function(name) return name == "Polestar" end
  local function row(text) for _, r in ipairs(G.rows) do if r.text == text then return r end end end
  setup = { { name = "Cooking", spell = "Cooking", read = false } } OneButtonGoldFrame:Show() ns.UI.Refresh()
  eq(G.rows[1].note, "0 of 1", "they do not count: planning needs none") eq(row("Optional addon: ForeverDB").note, "Drop chances and vendor stock", "what it adds")
  eq(row("Turn on or update Polestar or Shortest Path Forever") ~= nil, true, "installed, but off") eq(row("Optional addon: TomTom") ~= nil, true, "each one")
  setup = nil ns.UI.Refresh() eq(row("Nothing to do yet") ~= nil, true, "still says so") local header = row("Set up more addons") eq(header.note, "7 missing", "one line after the setup")
  eq(row("Optional addon: TomTom"), nil, "closed") G.click(header.row) eq(row("Optional addon: TomTom") ~= nil, true, "a click opens it")
  G.allTheThings({})
  QuestieLoader, TomTom, TSM_API, GetLibQuestieDB, Polestar = {}, {}, {}, function() return { Support = G.zones() } end, { Nav = { API = { version = 1 } } }
  ns.UI.Refresh() eq(row("Set up more addons").note, "1 missing", "only ForeverDB")
  C_AddOns.IsAddOnLoadable = function(name, _, demand) return name == "ForeverDB" and demand end ns.UI.Refresh() eq(row("Set up more addons"), nil, "installed, though it loads later: gone")
  QuestieLoader, TomTom, TSM_API, GetLibQuestieDB, ATTC, Polestar, C_AddOns.IsAddOnLoadable, C_AddOns.DoesAddOnExist = loader, tomtom, tsm, db, att, nav, loadable, exists
  ns.MissingAddons, lines, C.Phases, ns.UI.open.addons = function() return {} end, kept, phases, nil ns.UI.Refresh()
end
do -- A name has the colour of a quality only once the game told that quality.
  local real = C_Item.GetItemQualityByID
  C_Item.GetItemQualityByID = function() end
  C.Phases = function() return { { key = "buy", label = "Buy", items = { { id = 3, qty = 1 } } } } end
  local asked, color = nil, ColorManager.GetColorDataForItemQuality
  ColorManager.GetColorDataForItemQuality = function(q) asked = q return color(q) end
  ns.UI.Refresh() eq(asked, nil, "no quality is guessed") G.has(G.rows[2].row.text, "Item3")
  C_Item.GetItemQualityByID = real ns.UI.Refresh() eq(asked, 3, "the real one, once it is there") G.has(G.rows[2].row.text, "<blue>Item3")
  ColorManager.GetColorDataForItemQuality = color
end
-- Only rows that do something on a click light up. Crafts have the colour of their difficulty.
do
  C.Phases = function() return { { key = "buy", label = "Buy", items = { { id = 1, qty = 2, line = line }, { id = 2, qty = 5, done = 1, craft = {}, points = 0.75 }, { id = 3, qty = 1, craft = {}, points = 1 } } } } end
  step = { phase = "buy", text = "Buy" } ns.UI.Refresh() if not G.rows[2] then G.click(G.rows[1].row) end
  local function lit(i) return G.rows[i].row:GetHighlightTexture().alpha end
  eq(lit(1), 1, "a header") eq(lit(2), 0, "goods to post") eq(lit(3), 1, "a craft")
  eq(G.rows[3].note, "<yellow>1 of 6", "yellow") eq(G.rows[4].note, "<orange>Gives skill", "orange")
end
-- How each kind of row looks.
do
  local function look(d) d.text = "x" ns.UI.ShowRows(OneButtonGoldFrame, { d }) return G.rows[1].row end
  local function kind(d, font, bar, x, what) local r = look(d) eq(r.font, font, what .. ": font") eq(r.bar.shown, bar, what .. ": bar") eq(r:GetFontString().x, x, what .. ": where its text starts") end
  kind({ phase = "a" }, GameFontHighlight, true, 24, "a header") kind({ phase = "a", active = true }, GameFontNormal, true, 24, "the current step")
  kind({ id = 1 }, GameFontHighlight, false, 20, "an item") kind({ id = 1, lead = "Sold" }, GameFontHighlight, false, 106, "an item in the log")
  kind({ icon = "i" }, GameFontHighlight, false, 4, "a line") kind({ icon = "i", done = true }, GameFontDisable, false, 4, "a line that is done")
  local planned = ns.char.plan lines, ns.char.plan = {}, { profit = 0, spend = 0, why = { { "Why" }, { "What to do" } } }
  local rows = ns.UI.PlanRows() eq(rows[1].active, true, "the reason stands out") eq(rows[2].active, false, "what to do does not") ns.char.plan = planned
  local stats = ns.UI.LogPlanStats({ spend = 1, profit = 2, points = { Cooking = 3, Alchemy = 0.25 } }, nil, 0)
  eq(#stats, 4, "a row for each profession") eq(stats[3].text .. ": " .. stats[3].note, "Expect Alchemy: about +1 skill", "by name") eq(stats[4].note, "about +3 skill", "and the other")
end

-- The gear and the profile menu, with the real planner and window loaded together.
do
  G.start(true)
  local ui = G.ns.UI
  local function rowsForAddon(name)
    local n = 0
    for _, row in ipairs(ui.PlanRows()) do if row.note == name then n = n + 1 end end
    return n
  end
  eq(rowsForAddon("AllTheThings"), 1, "the default profile names the missing exchange addon once")
  G.allTheThings({})
  eq(rowsForAddon("QuestieDB"), 1, "the default profile names the other missing exchange addon")
  ATTC = nil
end

do
  local core = G.start(true)
  OneButtonGoldFrame:Show()
  local gear, menu = OneButtonGoldFrame.amount, OneButtonGoldFrame.profile
  local function open() G.click(gear) return G.settings().options end
  local function tip() return G.tip(gear) end
  local function about(owner) owner.tooltip(GameTooltip) return table.concat(GameTooltip.lines, "\n") end
  G.has(tip(), "Click for settings")
  G.ns.char.plan = { budget = 1000 } G.has(tip(), "up to 1000c") G.ns.char.plan = nil
  eq(menu.point, "TOPLEFT", "at the top left") G.has(about(menu), "most gold per hour")
  local all = G.choices() eq(#all, 5, "every profile") eq(all[1].chosen, true, "the current one is marked")
  G.has(about(all[3]), "Leveler") G.has(about(all[3]), "profession skill")
  all[2].pick() eq(core.Profile().key, "crafter", "chosen") eq(G.choices()[2].chosen, true, "marked") G.has(about(menu), "More AFK", "the closed menu follows")
  local check = open().minimap eq(check.checked, true, "the minimap button is on")
  local settings = G.settings()
  eq(settings.template, OneButtonGoldFrame.template, "settings use the shared window")
  eq(settings.list, nil, "settings are not a list")
  eq(settings.points.TOPLEFT[1], OneButtonGoldFrame, "settings dock to the main window")
  local limit, loss = OneButtonGoldLimit, settings.options.loss
  local scroll = settings.options.parent
  G.resize(settings, 440, 240)
  eq(scroll.content, settings.options, "the form scrolls instead of clipping the later sections")
  eq(scroll.bar.template, "MinimalScrollBar", "the native scrollbar is available at the smallest size")
  limit.copper.scripts.OnTabPressed(limit.copper) eq(G.focus, loss.gold, "Tab from the gold limit reaches the skill loss")
  eq(scroll.offset > 0, true, "Tab also scrolls the focused control into view")
  G.shift = true loss.gold.scripts.OnTabPressed() G.shift = nil
  eq(G.focus, limit.copper, "Shift-Tab goes back to the gold limit")
  check.checked = false G.invest() eq(OneButtonGoldMinimapButton.shown, false, "off") eq(OneButtonGoldDB.hideMinimap, true, "and kept")
  check = open().minimap eq(check.checked, false, "says so") check.checked = true
  G.invest() eq(OneButtonGoldMinimapButton.shown, true, "on again")
  -- The key for the next step, on a button like those of the game's own options.
  local key
  local function openKey() key = open().key end
  local function click(button) key.scripts.OnClick(key, button or "LeftButton") end
  local function press(k) eq(G.keyDown(k), true, "the key is consumed") eq(G.gameKey, nil, "the game never receives it") end
  openKey() eq(key.text, "<F>", "the key of now") limit.gold:SetFocus() click() eq(key.text, "Press a key", "waits") eq(G.focus, nil, "no amount gets the key")
  press("LSHIFT") eq(key.text, "Press a key", "Shift alone is no key") G.chord = "SHIFT-" press("G") G.chord = ""
  eq(key.text, "<SHIFT-G>", "shown") eq(key.scripts.OnKeyDown, nil, "listens no longer") eq(G.key, "F", "not before it is saved")
  G.click(settings.cancel) eq(G.settings(), nil, "Cancel closes settings") eq(G.key, "F", "Cancel changes nothing")
  openKey() eq(key.text, "<F>", "nor is it remembered")
  click() press("ESCAPE") eq(key.text, "<F>", "Escape keeps the key")
  eq(G.settings(), settings, "Escape while listening keeps settings open") eq(OneButtonGoldFrame:IsShown(), true, "it does not reach the main window")
  click() click() eq(key.text, "<F>", "a second click also stops listening")
  click() loss.gold:SetFocus() eq(key.scripts.OnKeyDown, nil, "a focused amount stops key capture") loss.gold:ClearFocus()
  G.invest() eq(G.savedKeys, 0, "nothing to save")
  G.secondKey, G.taken = "H", { BUTTON3 = "JUMP" } openKey() click() click("MiddleButton") G.invest()
  eq(G.key, "BUTTON3", "a mouse button too") eq(G.secondKey, "H", "the second key stays") eq(G.savedKeys, 1, "saved") G.has(G.said[#G.said], "JUMP")
  openKey() click() key.scripts.OnMouseWheel(key, -1) G.badKey = "MOUSEWHEELDOWN" G.invest() eq(G.key, "BUTTON3", "refused: the old key stays") eq(G.secondKey, "H", "both of them")
  G.badKey = nil openKey() click() G.chord = "CTRL-" key.scripts.OnMouseWheel(key, -1) G.chord = "" G.invest()
  eq(G.key, "CTRL-MOUSEWHEELDOWN", "the mouse wheel with Ctrl") G.key = "BUTTON3"
  openKey() click() press("J") G.combat = true G.invest() G.combat = false eq(G.key, "BUTTON3", "not during a fight") G.has(G.said[#G.said], "fight")
  openKey() click("RightButton") eq(key.text, "Not bound", "a right click for none") G.invest() eq(G.key, nil, "no key") eq(G.secondKey, nil, "at all")
  openKey() check:SetChecked(false) click() G.click(settings.CloseButton)
  eq(key.scripts.OnKeyDown, nil, "a closed settings window does not wait for a key") G.key = "F" G.fire("UPDATE_BINDINGS")
  open() eq(check:GetChecked(), true, "the close button discards edits") check:SetChecked(false)
  G.click(gear) eq(G.settings(), nil, "the second gear click closes settings")
  open() eq(check:GetChecked(), true, "the gear discards edits when closing")
  MoneyInputFrame_SetCopper(limit, 200000) limit.gold:SetFocus() G.escape()
  eq(G.settings(), nil, "Escape in a money box closes settings") eq(G.ns.char.limit, nil, "Escape does not save the money box")
  open() check:SetChecked(false) G.escape()
  eq(G.settings(), nil, "ordinary Escape closes settings through UISpecialFrames") eq(G.ns.db.hideMinimap, nil, "Escape discards edits")
end

do -- All sections are available without switching profiles first.
  local core = G.start(true)
  local window, char = OneButtonGoldFrame, OneButtonGoldCharDB
  window:Show()
  G.professions = { "Leatherworking", "Tailoring" }
  eq(window.level:IsShown(), false, "no Leveler profession in Earner") eq(window.collect:IsShown(), false, "nor one of Learner")
  G.askSettings()
  local options = G.settings().options
  local headers = {}
  for _, frame in ipairs(G.made) do
    if frame.parent == options and frame.Title and frame:IsShown() then headers[#headers + 1] = frame.Title:GetText() end
  end
  eq(table.concat(headers, ", "), "General, Leveler, Learner, Cleaner", "the native section headers in order")
  for _, field in ipairs({ "profile", "key", "minimap", "cancel", "limit", "never", "level", "loss", "collect", "bags", "bank" }) do
    eq(options[field]:IsShown(), true, field .. " is visible in Earner")
  end
  eq(#G.choices(options.collect), 2, "Learner offers each profession without an All option")
  local function choose(dropdown, value)
    for _, c in ipairs(G.choices(dropdown)) do if c.key == value then return c.pick() end end
    error("missing menu choice " .. tostring(value))
  end
  local function selected(dropdown)
    for _, c in ipairs(G.choices(dropdown)) do if c.chosen then return c.key end end
  end
  local function stage(profile, level, collect)
    choose(options.profile, profile) choose(options.level, level) choose(options.collect, collect)
    eq(selected(options.profile), profile, "shows the pending profile")
    eq(selected(options.level), level, "shows the pending Leveler profession")
    eq(selected(options.collect), collect, "shows the pending Learner profession")
  end
  local function saved(profile, level, collect)
    eq(core.Profile().key, profile, "active profile") eq(char.level, level, "saved Leveler profession")
    eq(char.collect, collect, "saved Learner profession") eq(selected(), profile, "shortcut still reads the active profile")
  end
  local first = selected(options.collect)
  stage("learner", 165, 197) saved("earner", nil, nil)
  G.settings():Hide() G.askSettings()
  eq(selected(options.profile), "earner", "reopening discards the pending profile")
  eq(selected(options.level), false, "reopening restores All professions")
  eq(selected(options.collect), first, "reopening restores the default Learner profession")
  eq(options.profile:GetText(), "Earner", "the closed settings window menu also resets")
  stage("learner", 165, 197) G.invest() saved("learner", 165, 197)
  eq(window.profile:GetText(), "Learner", "saving updates the closed shortcut text")
  eq(core.Collecting().name, "Tailoring", "Learner uses the profession saved with it")
  G.askSettings() options.collect.tooltip(GameTooltip)
  eq(GameTooltip.lines[1], "Tailoring", "the tooltip shows the full selected profession")
  stage("leveler", false, 165) saved("learner", 165, 197)
  G.refreshPlan() saved("leveler", nil, 165)
  eq(window.profile:GetText(), "Leveler", "refreshing also updates the closed shortcut text")
  eq(window.level:IsShown(), true, "Leveler shows its profession beside the profile") eq(window.collect:IsShown(), false, "only its own")
  eq(window.level:GetText(), "All professions", "what settings saved")
  local refresh, refreshed = core.RefreshPlan, 0
  core.RefreshPlan = function() refreshed = refreshed + 1 end
  choose(window.level, 197) eq(char.level, 197, "saved at once") eq(refreshed, 1, "and planned with it")
  choose(window.level, false) eq(char.level, nil, "all of them again") eq(refreshed, 2, "planned again")
  core.RefreshPlan = refresh
  core.SetProfile("learner") G.ns.UI.Refresh()
  eq(window.collect:IsShown(), true, "Learner shows its own") eq(window.level:IsShown(), false, "in place of that of Leveler")
  eq(window.collect:GetText(), "Leatherworking", "what settings saved")
  choose(window.collect, 197) eq(core.Collecting().name, "Tailoring", "another route at once")
  choose(window.collect, 165)
  core.SetProfile("earner") G.ns.UI.Refresh()
  eq(window.collect:IsShown(), false, "gone with the profile")
  core.RefreshPlan = function() error("an inactive Leveler preference must not force a refresh") end
  G.askSettings() choose(options.level, 165) G.invest() saved("earner", 165, 165)
end

do -- What is never suggested is listed in the settings. Unticked and saved, it is suggested again.
  local C = G.start(true)
  OneButtonGoldFrame:Show() G.askSettings()
  local menu = G.settings().options.never
  eq(menu:GetText(), "None", "nothing refused")
  C.Never("v5", true) C.Never("b6", true) G.settings():Hide() G.askSettings()
  eq(menu:GetText(), "2 items", "how many")
  local function choice(key) for _, c in ipairs(G.choices(menu)) do if c.key == key then return c end end end
  eq(choice("v5").text, "Sale: Item5", "what it is, and its name") eq(choice("b6").text, "Bag: Item6", "a bag")
  choice("v5").pick() eq(choice("v5").chosen, false, "unticked") eq(menu:GetText(), "1 item", "one left")
  eq(G.ns.db.never.v5, true, "not before it is saved")
  G.settings():Hide() G.askSettings() eq(choice("v5").chosen, true, "closing discards it")
  choice("v5").pick() choice("v5").pick() eq(choice("v5").chosen, true, "ticked again")
  choice("v5").pick() G.invest() eq(G.ns.db.never.v5, nil, "suggested again") eq(G.ns.db.never.b6, true, "only that one")
end

-- A large list only replaces its provider when something visible or securely bound changes.
do
  local C = G.start(true)
  local ns = G.ns
  local window, items = OneButtonGoldFrame, {}
  for i = 1, 350 do items[i] = { id = i, qty = 1 } end
  C.Setup = function() end
  C.Fresh = function() end
  ns.MissingAddons = function() return {} end
  C.Phases = function() return { { key = "many", label = "Many items", items = items } } end
  ns.UI.open.many = true
  window:Show()
  ns.UI.Refresh()
  local drawn = window.list.rows
  eq(#drawn >= 351, true, "all items of the section")
  for _ = 1, 20 do ns.UI.Refresh() end
  eq(window.list.rows, drawn, "no replacements on twenty unchanged refreshes")
  items[350].qty = 2 ns.UI.Refresh()
  eq(window.list.rows ~= drawn, true, "a change at the end replaces the provider")
  G.has(window.list.rows[#drawn].text, " x2")
end
