-- Exercises which prices the plan uses.
local G, S = ...
local eq = G.eq
local said, flip = S.said, S.flip
local C

flip() G.age = 1 eq(S.planned(), 1, "yesterday's price") G.age = 2 eq(S.planned(), 0, "an old price") G.age = nil eq(S.planned(), 0, "a price of unknown age")
for _, bind in ipairs({ 1, 4 }) do flip() G.bind = bind eq(S.planned(), 0, "cannot be sold: " .. bind) end

-- Sales and scan times of one ruleset and faction say nothing about another.
do
  G.start() local source = G.ns.Sources source.AddSales("Item5", 10, 0, 100) eq(source.ScanAge(), 100, "scanned here")
  G.rules, OneButtonGoldCharDB = {}, nil G.login() source = G.ns.Sources
  eq((source.Sales("Item5")), 0, "not sold there") eq(source.ScanAge(), nil, "nor scanned") source.AddSales("Item5", 3, 0, 100)
  G.rules = { PvPRuleset = true } G.login() eq((G.ns.Sources.Sales("Item5")), 10, "kept apart")
end
