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

-- Choosing it: professions are opened again, and the plan follows by itself.
G.start(true) G.skill, G.rank, G.cap = { color = color.orange }, 50, 75
G.professions = { "Leatherworking" } G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED")
local C, char = G.ns.Core, OneButtonGoldCharDB
C.MakePlan() local old = char.plan eq(old.points, nil, "Balanced counts no points")
C.AskPlan() for _, c in ipairs(G.choices()) do if c.key == "leveler" then c.pick() end end G.invest()
eq(char.mode, "leveler", "chosen") eq(S.text(), "Open Leatherworking", "for today's colors") eq(char.plan, old, "the old plan stays until then")
G.learn() eq(char.plan ~= old, true, "planned after the last one") eq(char.plan.points.Leatherworking, 25, "up to the cap")
local plan = char.plan G.learn() eq(char.plan, plan, "only once")
local told for _, l in ipairs(G.ns.UI.LogPlanStats(plan)) do if l.text == "Expect Leatherworking" then told = l.note end end
has(told or "", "about +25 skill")

-- A round for skill is offered when it earns little, one without is not.
local function bar() char.rounds = { n = 9, wage = 1e9, at = G.clock } C.MakePlan() return #C.Lines() end
eq(bar(), 1, "worth it for its skill") G.rank = 75 eq(bar(), 0, "at the cap it is a round as any other")

-- Recipes saved by an older version have no color.
G.rank = 50 char.rounds, char.recipes[77].points, char.recipes[77].grey = nil, nil, nil
C.MakePlan() eq(#C.Lines(), 1, "planned as usual") eq(char.plan.points, nil, "without points")
C.SetMode("balanced") eq(char.read.Leatherworking, true, "going back asks nothing")

-- A /reload before the profession is open does not lose the plan that was asked for.
C.SetMode("leveler") C = G.login(true) old = OneButtonGoldCharDB.plan
G.learn() eq(OneButtonGoldCharDB.plan ~= old, true, "still planned after the last one")

-- That plan does not follow on old prices, nor after the player dropped it.
local function asked(change)
  C.SetMode("balanced") C.SetMode("leveler") change() old = OneButtonGoldCharDB.plan
  G.learn() return OneButtonGoldCharDB.plan ~= old
end
eq(asked(function() end), true, "planned")
eq(asked(function() C.Reset() end), false, "dropped meanwhile")
eq(asked(function() OneButtonGoldCharDB.scanned = G.clock - G.ns.Sources.OLD - 1 end), false, "prices too old") has(S.text(), "Go to the Auction House")
