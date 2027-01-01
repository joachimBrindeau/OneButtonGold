-- Exercises when a plan begins, and how profiles change it.
local G, S = ...
local eq = G.eq
local flip, bought = S.flip, S.bought

flip() eq(OneButtonGoldCharDB.plan.counted, nil, "a plan alone has not begun")
bought() eq(OneButtonGoldCharDB.plan.counted, true, "a purchase begins it")

do -- choosing a profile plans with it, also in place of work in progress
  local core = flip() local char = OneButtonGoldCharDB local plan = char.plan
  eq(core.Profile().key, "earner", "the default") core.SetProfile("earner") eq(char.plan, plan, "the same one changes nothing")
  core.SetProfile("crafter")
  eq(char.mode, "crafter", "saved") eq(char.plan ~= plan, true, "planned with it")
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
  local gold = base.gold
  eq(core.Budget(), G.gold * gold, "half of the gold") base.gold = 0.25 eq(core.Budget(), G.gold * 0.25, "gold") base.gold = gold
  G.askSettings() eq(OneButtonGoldLoss.shown, true, "skill loss is visible even in Earner") G.invest(300000, true)
  eq(G.settings(), nil, "Enter closes it") eq(char.limit, 300000, "saved") eq(char.loss, 0, "loss defaults to zero")
  G.askSettings() eq(MoneyInputFrame_GetCopper(OneButtonGoldLimit), 300000, "shows the limit") G.settings():Hide() eq(char.limit, 300000, "cancel changes nothing")
  G.askSettings() MoneyInputFrame_SetCopper(OneButtonGoldLimit, 0) MoneyInputFrame_SetCopper(OneButtonGoldLoss, 100)
  OneButtonGoldLoss.copper.scripts.OnEnterPressed(OneButtonGoldLoss.copper)
  eq(G.settings(), nil, "Enter in the loss also closes settings") eq(char.limit, nil, "empty is no limit") eq(char.loss, 100, "loss can be edited in Earner")
end
