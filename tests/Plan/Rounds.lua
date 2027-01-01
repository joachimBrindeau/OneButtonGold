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
eq(n, 0, "less than half is not offered") has(text(), "Nothing worth doing now. Click to do it anyway") eq(phase("vendor"), nil, "nothing to buy")
C.Run() eq(#C.Lines(), 1, "a click does it anyway") has(text(), "Buy ")

C = after(5, 1) line().toPost = 2 OneButtonGoldCharDB.rounds.wage = OneButtonGoldCharDB.rounds.wage * 3 C.MakePlan()
eq(phase("post")[1].qty, 2, "goods are still posted") eq(line().left, 0, "but no more are bought")
C.Anyway() eq(#C.Lines(), 1, "one line for the same goods") eq(line().toPost, 2, "still to post") eq(line().left > 0, true, "and to buy")

flip() eq(OneButtonGoldCharDB.rounds, nil, "a plan alone is no round")
bought() eq(OneButtonGoldCharDB.rounds.n, 1, "many purchases, one round") eq(OneButtonGoldCharDB.rounds.wage, OneButtonGoldCharDB.plan.wage, "what it should earn")
G.ns.Core.Began({ wage = OneButtonGoldCharDB.plan.wage * 3 })
eq(OneButtonGoldCharDB.rounds.n, 2, "another round") eq(math.abs(OneButtonGoldCharDB.rounds.wage / OneButtonGoldCharDB.plan.wage - 2) < 0.001, true, "the average of both")

do -- choosing a profile plans with it, also in place of work in progress
  local core = flip() local char = OneButtonGoldCharDB local plan = char.plan
  eq(core.Profile().key, "earner", "the default") core.SetProfile("earner") eq(char.plan, plan, "the same one changes nothing")
  char.rounds = { n = 9, wage = 1e9, at = G.clock } core.SetProfile("crafter")
  eq(char.mode, "crafter", "saved") eq(char.plan ~= plan, true, "planned with it") eq(char.rounds, nil, "the usual gold per hour starts again")
  char.mode = "balanced" eq(core.Profile().key, "earner", "a key from before is the default")
  core = bought() char = OneButtonGoldCharDB plan = char.plan core.SetProfile("crafter")
  eq(char.plan ~= plan, true, "also with paid materials")
  bought() char = OneButtonGoldCharDB plan = char.plan local had = G.ns.Incoming(2)
  G.askSettings() G.invest() eq(char.plan, plan, "saving settings keeps a plan with paid materials")
  G.askSettings() MoneyInputFrame_SetCopper(OneButtonGoldLimit, 300000) G.refreshPlan()
  eq(char.plan ~= plan, true, "the button replaces it") eq(char.limit, 300000, "with what was filled in") eq(G.settings(), nil, "and closes")
  eq(G.ns.Incoming(2), had, "what was paid for still counts")
  core = flip() char = OneButtonGoldCharDB plan = char.plan G.clock = G.clock + 3 * 24 * 3600
  core.RefreshPlan() eq(char.plan, plan, "old prices cannot make a plan, so it stays")
end
do -- with old prices the plan is cleared too: goods to post stay, and no vendor gets the paid materials before the next plan
  local core = bought() local char = OneButtonGoldCharDB
  char.scanned = G.clock - G.ns.Sources.OLD - 1 core.SetProfile("crafter")
  eq(#core.Lines(), 1, "only the goods to post") eq(core.Lines()[1].toPost, 100, "all of them") eq(core.Lines()[1].left, 0, "nothing more to buy")
  core = bought() char = OneButtonGoldCharDB char.scanned = G.clock - G.ns.Sources.OLD - 1
  G.ns.Planner.Retire(core.Lines()[1], 0) core.SetProfile("crafter") eq(#core.Lines(), 0, "nothing to post: empty")
  for _, i in ipairs(G.ns.LeftOver()) do eq(i.act ~= "vendor", true, "not sold before the next plan") end
end
do -- what the profile sets outside the planner
  local core, char = flip(), OneButtonGoldCharDB local base = G.ns.Planner.BASE
  local gold, worth = base.gold, base.worth
  eq(core.Budget(), G.gold * gold, "half of the gold") base.gold = 0.25 eq(core.Budget(), G.gold * 0.25, "gold") base.gold = gold
  char.rounds = { n = 9, wage = char.plan.wage * 3, at = G.clock } eq(core.Poor(char.plan), true, "too poor")
  base.worth = 0.1 eq(core.Poor(char.plan), false, "worth") base.worth = worth
  G.askSettings() eq(OneButtonGoldLoss.shown, true, "skill loss is visible even in Earner") G.invest(300000, true)
  eq(G.settings(), nil, "Enter closes it") eq(char.limit, 300000, "saved") eq(char.loss, 0, "loss defaults to zero")
  G.askSettings() eq(MoneyInputFrame_GetCopper(OneButtonGoldLimit), 300000, "shows the limit") G.settings():Hide() eq(char.limit, 300000, "cancel changes nothing")
  G.askSettings() MoneyInputFrame_SetCopper(OneButtonGoldLimit, 0) MoneyInputFrame_SetCopper(OneButtonGoldLoss, 100)
  OneButtonGoldLoss.copper.scripts.OnEnterPressed(OneButtonGoldLoss.copper)
  eq(G.settings(), nil, "Enter in the loss also closes settings") eq(char.limit, nil, "empty is no limit") eq(char.loss, 100, "loss can be edited in Earner")
end
do -- crafting time counts, but not for a crafter
  G.start() G.learn() G.meetMerchant() local core, char = G.ns.Core, OneButtonGoldCharDB
  G.ns.Sources.CastTime = function() return 60 end core.MakePlan() local wage = char.plan.wage
  core.SetProfile("crafter") core.MakePlan() eq(#core.Lines(), 1, "planned") eq(char.plan.wage > wage, true, "crafting time is free")
end

do -- a round done anyway uses the gold and the goods of now, not of when it was set aside
  local function aside() local core = S.flip() OneButtonGoldCharDB.rounds = { n = 9, wage = 1e9, at = G.clock } core.MakePlan() G.eq(#core.Lines(), 0, "set aside") return core end
  local core = aside() G.gold = 1000 core.Anyway() G.eq(OneButtonGoldCharDB.plan.spend <= core.Budget(), true, "within the gold of now")
  core = aside() G.bag[5] = 100 core.Anyway() G.eq(#core.Lines(), 0, "enough of it by now")
end
