-- Exercises which rounds are worth doing.
local G, S = ...
local eq, has = G.eq, G.has
local phase, text, line, flip, bought = S.phase, S.text, S.line, S.flip, S.bought

-- Plans again after n rounds that earned this many times as much an hour, the last one some days ago.
local function after(n, times, days)
  local C = flip()
  OneButtonGoldCharDB.rounds = { n = n, wage = OneButtonGoldCharDB.plan.wage * times, at = G.clock - (days or 0) * 24 * 3600 }
  C.MakePlan()
  return C, #C.Lines()
end

eq(select(2, after(4, 3)), 1, "no bar in the first five rounds")
eq(select(2, after(5, 1.9)), 1, "more than half of the usual is worth it")
eq(select(2, after(5, 3, 60)), 1, "better days are forgotten")

local C, n = after(5, 3)
eq(n, 0, "less than half is not offered") has(text(), "Nothing worth doing now") eq(phase("vendor"), nil, "nothing to buy")
C.Run() eq(#C.Lines(), 1, "a click does it anyway") has(text(), "Buy ")

C = after(5, 1) line().toPost = 2 OneButtonGoldCharDB.rounds.wage = OneButtonGoldCharDB.rounds.wage * 3 C.MakePlan()
eq(phase("post")[1].qty, 2, "goods are still posted") eq(line().left, 0, "but no more are bought")
C.Anyway() eq(#C.Lines(), 1, "one line for the same goods") eq(line().toPost, 2, "still to post") eq(line().left > 0, true, "and to buy")

flip() eq(OneButtonGoldCharDB.rounds, nil, "a plan alone is no round")
bought() eq(OneButtonGoldCharDB.rounds.n, 1, "many purchases, one round") eq(OneButtonGoldCharDB.rounds.wage, OneButtonGoldCharDB.plan.wage, "what it should earn")

do -- the mode is chosen in the popup, and saved only with a plan
  local core = flip() local char = OneButtonGoldCharDB local plan = char.plan
  local function pick(key) for _, c in ipairs(G.choices()) do if c.key == key then c.pick() end end end
  local function chosen() for _, c in ipairs(G.choices()) do if c.chosen then return c.key end end end
  core.AskPlan() eq(chosen(), "balanced", "the default") pick("runner") eq(chosen(), "runner", "shown")
  G.popup:Hide() eq(core.Mode().key, "balanced", "cancel changes nothing") eq(char.plan, plan, "nor the plan")
  core.AskPlan() eq(chosen(), "balanced", "opens with the saved mode") pick("runner") char.rounds = { n = 9, wage = 1e9, at = G.clock }
  G.invest() eq(char.mode, "runner", "saved") eq(char.plan ~= plan, true, "planned with it")
  eq(char.rounds, nil, "the usual gold per hour starts again") char.mode = "gone" eq(core.Mode().key, "balanced", "an unknown mode is the default")
end
do -- a runner only resells, and the way to a vendor still counts
  local core = S.two() local char = OneButtonGoldCharDB
  core.SetMode("runner") core.MakePlan() eq(#core.Lines(), 1, "no craft") eq(line().output, 5, "vendor goods only") eq(#char.learn, 0, "no recipes to learn")
  local wage = char.plan.wage G.ns.Time.Trip = function() return { stop = "far", seconds = 5000 } end
  core.MakePlan() eq(char.plan.wage < wage, true, "a long way earns less an hour")
end
do -- crafting time counts, but not for a crafter
  G.start() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") local core, char = G.ns.Core, OneButtonGoldCharDB
  G.ns.Sources.CastTime = function() return 60 end core.MakePlan() local wage = char.plan.wage
  core.SetMode("crafter") core.MakePlan() eq(#core.Lines(), 1, "planned") eq(char.plan.wage > wage, true, "crafting time is free")
end

do -- a round done anyway uses the gold and the goods of now, not of when it was set aside
  local function aside() local core = S.flip() OneButtonGoldCharDB.rounds = { n = 9, wage = 1e9, at = G.clock } core.MakePlan() G.eq(#core.Lines(), 0, "set aside") return core end
  local core = aside() G.gold = 1000 core.Anyway() G.eq(OneButtonGoldCharDB.plan.spend <= core.Budget(), true, "within the gold of now")
  core = aside() G.bag[5] = 100 core.Anyway() G.eq(#core.Lines(), 0, "enough of it by now")
end
