-- Exercises the mode that levels professions.
local G, S = ...
local eq, has = G.eq, G.has

-- What is read from the game: each color, the cap and the skill where a recipe turns grey.
local function points(skill, rank, cap, prof)
  G.start() G.skill, G.rank, G.cap = skill, rank, cap G.professions = { prof or "Leatherworking" } G.learn(prof == "Mining" and "Smelting" or nil)
  local each, _, room = G.ns.Sources.Points()(OneButtonGoldCharDB.recipes[77])
  return each, room
end
local color = { orange = 0, yellow = 1, green = 2, grey = 3 }
eq(points({ color = color.orange }, 50, 75), 1, "orange") eq(points({ color = color.orange, ups = 3 }, 50, 75), 3, "several at once")
eq(points({ color = color.yellow, ups = 3 }, 50, 75), 0.75, "yellow") eq(points({ color = color.green }, 50, 75), 0.25, "green") eq(points({ color = color.grey }, 50, 75), 0, "grey")
eq(points(nil, 50, 75), 0, "the game tells no color")
eq(select(2, points({ color = color.orange, grey = 100 }, 50, 75)), 25, "up to the cap") eq(select(2, points({ color = color.orange, grey = 60 }, 50, 75)), 10, "or until it is grey")
eq(select(2, points({ color = color.orange }, 50, 75)), 25, "no grey point known")
eq(points({ color = color.orange }, 50, 75, "Mining"), 1, "Smelting levels Mining")

-- Choosing it: a profession is opened again only when its skill or cap changed since, and the plan follows by itself.
G.start(true) G.skill, G.rank, G.cap = { color = color.orange }, 50, 75
G.professions = { "Leatherworking" } G.learn() G.meetMerchant()
local C, char = G.ns.Core, OneButtonGoldCharDB
-- A leveler with one orange recipe, who has seen the vendor.
local function leveler()
  G.start(true) G.skill, G.rank, G.cap = { color = color.orange }, 50, 75 G.professions = { "Leatherworking" } G.learn() C = G.ns.Core char = OneButtonGoldCharDB
  G.meetMerchant() char.mode = "leveler"
end
C.SetProfile("leveler") eq(G.ns.Sources.UnreadProfession(), nil, "nothing to open: its colors are still right") eq(char.plan.points.Leatherworking, 25, "planned at once")
C.SetProfile("earner") G.cap = 150 C.SetProfile("leveler") eq(S.text(), "Open Leatherworking", "another cap") G.cap = 75 G.learn()
C.SetProfile("earner") G.rank = 49 G.learn() G.rank = 50 -- a point gained since it was open
C.MakePlan() local old = char.plan eq(old.points, nil, "Earner counts no points")
for _, c in ipairs(G.choices()) do if c.key == "leveler" then c.pick() end end
eq(char.mode, "leveler", "chosen") eq(S.text(), "Open Leatherworking", "for today's colors") eq(char.plan, old, "the old plan stays until then")
G.learn() eq(char.plan ~= old, true, "planned after the last one") eq(char.plan.points.Leatherworking, 25, "up to the cap")
local plan = char.plan G.learn() eq(char.plan, plan, "only once")
local told for _, l in ipairs(G.ns.UI.LogPlanStats(plan)) do if l.text == "Expect Leatherworking" then told = l.note end end
has(told or "", "about +25 skill")

do
  leveler() G.bag[1], G.bag[2] = 1000, 1000 C.MakePlan()
  eq(char.plan.spend, 0, "the Leveler owns all materials")
  OneButtonGoldFrame:Show() OneButtonGoldLogFrame:Show()
  has(OneButtonGoldFrame.gold.rate.text, "about +25 skill")
  local skill
  for _, r in ipairs(OneButtonGoldLogFrame.list.rows) do if r.text == "Expect Leatherworking" then skill = r.note end end
  has(skill or "", "about +25 skill")
end

do -- one profession, chosen beside the profile
  leveler() G.professions = { "Leatherworking", "Tailoring" } char.read.Tailoring = "50/75" C.MakePlan()
  OneButtonGoldFrame:Show() G.ns.UI.Refresh()
  local menu = OneButtonGoldFrame.level
  local function choose(name) for _, c in ipairs(G.choices(menu)) do if c.key == name then c.pick() end end end
  local function chosen() for _, c in ipairs(G.choices(menu)) do if c.chosen then return c.key or "all" end end end
  local function tip() GameTooltip.lines = {} menu.tooltip(GameTooltip) return table.concat(GameTooltip.lines, " ") end
  eq(menu.shown, true, "beside Leveler") eq(#G.choices(menu), 3, "everything and each profession") eq(G.choices(menu)[1].chosen, true, "everything by default")
  has(tip(), "Everything") eq(char.plan.points.Leatherworking, 25, "all of them count")
  choose(3908) eq(chosen(), 3908, "Tailoring") has(tip(), "Tailoring") eq(char.plan.points, nil, "no skill elsewhere") eq(#C.Lines(), 0, "so nothing to craft")
  C = G.login(true) char = OneButtonGoldCharDB menu = OneButtonGoldFrame.level OneButtonGoldFrame:Show() eq(chosen(), 3908, "after a reload")
  choose(2108) eq(char.plan.points.Leatherworking, 25, "planned at once") local plan = char.plan choose(2108) eq(char.plan, plan, "the same again changes nothing")
  choose(3908) G.professions = { "Leatherworking" } eq(chosen(), "all", "unlearned") C.MakePlan() eq(char.plan.points.Leatherworking, 25, "then everything counts")
  G.professions = { "Leatherworking", "Tailoring" } G.choices(menu)[1].pick() eq(char.level, nil, "everything again")
  C.SetProfile("earner") G.ns.UI.Refresh() eq(menu.shown, false, "gone with the profile")
  for mode, shown in pairs({ earner = false, leveler = true }) do -- at launch, while the first plan is still being made
    char.mode = mode C = G.login(true) char = OneButtonGoldCharDB C.Continue = function() return true end
    OneButtonGoldFrame:Show() eq(OneButtonGoldFrame.level.shown, shown, mode .. " at launch") eq(OneButtonGoldFrame.collect.shown, false, "no recipes to collect")
  end
  G.professions = { "Mining" } char.level = 2575
  eq((G.ns.Sources.Points()({ prof = "Smelting", points = 1 })), 1, "Smelting counts for Mining")
  leveler() C.MakePlan()
end

-- A round for skill is offered when it earns little, one without is not.
local function bar() char.rounds = { n = 9, wage = 1e9, at = G.clock } C.MakePlan() return #C.Lines() end
eq(bar(), 1, "worth it for its skill") G.rank = 75 eq(bar(), 0, "at the cap it is a round as any other")

-- The accepted loss: asked with the mode, kept, and the same limit from the plan to the post, also when goods come back.
do
  local function lossy(loss)
    G.start(true) G.skill, G.rank, G.cap = { color = color.orange }, 50, 75 G.professions = { "Leatherworking" } G.scan["3"], G.market[3] = 250, { { 250, 5000 } }
    G.learn() G.meetMerchant() OneButtonGoldCharDB.mode = "leveler"
    local core = G.ns.Core G.askSettings() eq(MoneyInputFrame_GetCopper(OneButtonGoldLoss), 0, "nothing until the player sets it") G.invest(nil, nil, loss)
    return core, core.Lines()[1]
  end
  local _, l = lossy(0) eq(l, nil, "nothing at a loss") eq(OneButtonGoldCharDB.loss, 0, "none is an answer too")
  local told for _, r in ipairs(G.ns.UI.PlanRows()) do if r.text:find("Leatherworking: accept a higher loss", 1, true) then told = r.note end end
  eq(told, "100c a point", "tells what a point needs")
  local core core, l = lossy(100) eq(l and l.loss, 100, "planned at a loss")
  G.askSettings() eq(MoneyInputFrame_GetCopper(OneButtonGoldLoss), 100, "shown again") G.popup:Hide()
  local line = { output = 3, unitCost = 250, usual = 250, loss = 100 }
  local function match(at) return (G.ns.Auction.MatchPrice(line, 5, { { price = at, qty = 100 } })) end
  eq(match(200), 200, "posted at a loss") eq(match(150), nil, "but not at a larger one")
  local M, name = G.ns.Ledger, G.ns.Name(3)
  M.Posted(3, 5, 250, -20, 100) eq(OneButtonGoldCharDB.posted[name].loss, 100, "kept while on sale")
  OneButtonGoldCharDB.plan = nil M.Returned({ id = 3, item = name, kind = "expired" }, 2) eq(core.Lines()[1].loss, 100, "back at the same limit")
  eq(OneButtonGoldCharDB.posted[name].loss, 100, "and for the others") M.Posted(3, 1, 250, 20) eq(OneButtonGoldCharDB.posted[name].loss, nil, "goods without one end it")
  OneButtonGoldCharDB.posted[name] = nil M.Posted(3, 1, 300, 20) M.Returned({ id = 3, item = name, kind = "expired" }, 1)
  eq(core.Lines()[1].unitCost - (core.Lines()[1].loss or 0), 300, "goods that may lose nothing come back to a line that may")
  -- Goods in the bags that may lose nothing: no craft that may joins them, or the check would refuse each new plan again.
  core = lossy(100) OneButtonGoldCharDB.paid[3], G.bag[3] = 250, 2
  OneButtonGoldCharDB.plan = G.ns.Planner.NewPlan({ G.ns.GoodsLine(3, 2, 250) })
  core.MakePlan() eq(#core.Lines(), 1, "only those goods") eq(core.Lines()[1].left, 0, "no craft") eq(core.Lines()[1].toPost, 2, "still to post")
  core.Lines()[1].loss = 100 core.MakePlan() eq(core.Lines()[1].left > 0, true, "a craft joins goods that may lose as much")
  local P = G.ns.Planner
  local a, b = { toPost = 1, unitCost = 64 }, { toPost = 1, unitCost = 200, loss = 150 }
  P.Inherit(a, b) eq(a.unitCost - a.loss, 64, "together: the stricter of both")
  leveler()
end

-- A plan from before the profile was chosen: nothing is bought for a craft without skill, unless its materials are paid.
do
  local function old(change)
    S.materials() G.professions, G.rank, G.cap = { "Leatherworking" }, 50, 75
    local c = OneButtonGoldCharDB
    c.recipes[77].points, c.mode = nil, "leveler" if change then change(c) end
    return S.text(), G.ns.Lines()[1].left
  end
  local step, left = old() eq(step:find("^Buy "), nil, "buys nothing for it") eq(left, 0, "off the plan")
  has(old(function(c) c.recipes[77].points = 1 end), "Buy 200 Item1") has(old(function(c) c.paid[2] = 50 end), "Buy 200 Item1")
  eq(select(2, old(function(c) c.recipes[77].points = 1 G.rank = 75 end)), 0, "nor at the cap")
  C, char = G.ns.Core, OneButtonGoldCharDB
  leveler()
end

-- Recipes saved by an older version have no color.
G.rank = 50 char.rounds, char.recipes[77].points, char.recipes[77].grey = nil, nil, nil
C.MakePlan() eq(#C.Lines(), 0, "nothing just for gold") eq(char.plan.why[1][1], "No recipe you know gives skill now", "says why")
C.SetProfile("earner") eq(G.ns.Sources.UnreadProfession(), nil, "going back asks nothing")

-- A /reload before the profession is open does not lose the plan that was asked for.
char.read.Leatherworking = "49/75" C.SetProfile("leveler") C = G.login(true) old = OneButtonGoldCharDB.plan
G.learn() eq(OneButtonGoldCharDB.plan ~= old, true, "still planned after the last one")

-- That plan does not follow on old prices.
local function asked(change)
  C.SetProfile("earner") OneButtonGoldCharDB.read.Leatherworking = "49/75" C.SetProfile("leveler") change() old = OneButtonGoldCharDB.plan
  G.learn() return OneButtonGoldCharDB.plan ~= old
end
eq(asked(function() end), true, "planned")
eq(asked(function() OneButtonGoldCharDB.scanned = G.clock - G.ns.Sources.OLD - 1 end), false, "prices too old")

do -- during a logout the game tells of no profession any more: the plan is saved as it is
  leveler() C.MakePlan() local left = C.Lines()[1].left eq(left > 0, true, "planned for its skill")
  local profs = G.professions G.professions = {} S.text() eq(C.Lines()[1].left, left, "kept") G.professions = profs
  G.rank = 75 S.text() eq(C.Lines()[1].left, 0, "at the cap it gives none")
end
