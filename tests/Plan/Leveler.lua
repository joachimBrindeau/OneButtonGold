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
eq(char.mode, "leveler", "chosen") eq(S.text(), "Open Leatherworking", "for today's colors") eq(char.plan ~= old, true, "the old plan is gone") eq(#C.Lines(), 0, "with all its lines") old = char.plan
G.learn() eq(char.plan ~= old, true, "planned after the last one") eq(char.plan.points.Leatherworking, 25, "up to the cap")
local plan = char.plan G.learn() eq(char.plan, plan, "only once")
local told for _, l in ipairs(G.ns.UI.LogPlanStats(plan, G.ns.Time.PerHour(plan))) do if l.text == "Expect Leatherworking" then told = l.note end end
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

do -- a product whose part gives the skill is planned at the low end of its prices, and stays there when prices are read again
  leveler() G.skill.color = color.grey G.learn()
  char.recipes[80] = { key = "r80", recipe = 80, prof = "Leatherworking", points = 1, takes = { { { key = "i6", qty = 1 } } }, gives = { { key = "i1", qty = 1 } } }
  G.scan["6"], G.market[6] = 20, { { 20, 5000 } }
  local price = G.ns.Sources.Price
  G.ns.Sources.Price = function(id) local p = price(id) if id == 3 and p then p.low, p.median, p.now = 600, 900, 1000 end return p end
  C.MakePlan() local l = S.find(3) eq(l.price, 600, "the low end")
  char.scanned = G.clock + 5 G.clock = G.clock + 10 C.Fresh() eq(l.price, 600, "the same prices change nothing")
end

do -- one profession, chosen in settings
  leveler() G.professions = { "Leatherworking", "Tailoring" } char.read.Tailoring = "50/75" C.MakePlan()
  local function choices() return G.choices(G.settings().options.level) end
  local function chosen() for _, c in ipairs(choices()) do if c.chosen then return c.key end end end
  local function choose(id)
    G.askSettings()
    for _, c in ipairs(choices()) do if c.key == id then c.pick() G.invest() return end end
    error("missing profession " .. tostring(id))
  end
  G.askSettings() eq(#choices(), 3, "All professions and each profession")
  eq(choices()[1].text, "All professions", "the default is named") eq(chosen(), false, "All professions by default")
  G.settings():Hide() eq(char.plan.points.Leatherworking, 25, "all of them count")
  choose(197) eq(char.plan.points, nil, "no skill outside Tailoring") eq(#C.Lines(), 0, "so nothing to craft")
  C = G.login(true) char = OneButtonGoldCharDB G.askSettings() eq(chosen(), 197, "after a reload") G.settings():Hide()
  choose(165) eq(char.plan.points.Leatherworking, 25, "planned at once")
  choose(197) G.professions = { "Leatherworking" } G.askSettings() eq(chosen(), false, "unlearned") G.settings():Hide()
  C.MakePlan() eq(char.plan.points.Leatherworking, 25, "then everything counts")
  G.professions = { "Leatherworking", "Tailoring" } choose(false) eq(char.level, nil, "everything again")
  G.professions = { "Mining" } char.level = 186
  eq((G.ns.Sources.Points()({ prof = "Smelting", points = 1 })), 1, "Smelting counts for Mining")
  char.level, char.collect = 2575, 3908 C = G.login() char = OneButtonGoldCharDB eq(char.level, 186, "a choice saved as a spell still counts")
  eq(char.collect, 3908, "one of a profession we lack is left alone") char.level, char.collect = nil, nil
  leveler() C.MakePlan()
end

-- A plan for skill ends at the cap.
local function bar() C.MakePlan() return #C.Lines() end
eq(bar(), 1, "worth it for its skill") G.rank = 75 eq(bar(), 0, "nothing left to learn at the cap")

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
  eq(S.text(), "Leatherworking needs a loss of 100c a point", "the button too, instead of nothing to do")
  local core core, l = lossy(100) eq(l and l.loss, 100, "planned at a loss")
  G.askSettings() eq(MoneyInputFrame_GetCopper(OneButtonGoldLoss), 100, "shown again") G.settings():Hide()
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
  local function easy(harder) return function(c) c.recipes[77].points, c.plan.lessonTerms = 0.25, { harder = harder } end end
  eq(select(2, old(easy({ Leatherworking = true }))), 0, "nor for a craft too easy to count") has(old(easy({ Tailoring = true })), "Buy 200 Item1")
  C, char = G.ns.Core, OneButtonGoldCharDB
  leveler()
end

-- Recipes saved by an older version have no color.
G.rank = 50 char.recipes[77].points, char.recipes[77].grey = nil, nil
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
