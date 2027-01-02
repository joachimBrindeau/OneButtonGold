-- Exercises which prices the plan uses.
local G, S = ...
local eq = G.eq
local flip = S.flip

flip() G.age = 1 eq(S.planned(), 1, "yesterday's price") G.age = 2 eq(S.planned(), 0, "an old price") G.age = nil eq(S.planned(), 0, "a price of unknown age")
for _, bind in ipairs({ 1, 4 }) do flip() G.bind = bind G.login() eq(S.planned(), 0, "cannot be sold: " .. bind) end

-- Sales and scan times of one ruleset and faction say nothing about another.
do
  G.start() local source = G.ns.Sources source.AddSales("Item5", 10, 0, 100) eq(OneButtonGoldCharDB.scanned, G.clock - 100, "scanned here")
  G.rules, OneButtonGoldCharDB = {}, nil G.login() source = G.ns.Sources
  eq((source.Sales("Item5")), 0, "not sold there") eq(OneButtonGoldCharDB.scanned, nil, "nor scanned") source.AddSales("Item5", 3, 0, 100)
  G.rules = { PvPRuleset = true } G.login() eq((G.ns.Sources.Sales("Item5")), 10, "kept apart")
  for name, rules in pairs({ PvE = {}, PvP = { "PvP" }, RP = { "RP" }, RPPvP = { "PvP", "RP" }, HC = { "Hardcore" } }) do
    G.rules = {} for _, rule in ipairs(rules) do G.rules[rule .. "Ruleset"] = true end
    G.login() eq(G.ns.market, name .. " Horde", "the market of these realms")
  end
end

-- What a check found since the scan counts when it is lower, never when it is higher.
do
  flip() local source = G.ns.Sources local scanned = source.Price(5).now
  source.live[5] = { price = scanned - 1 } eq(source.Price(5).now, scanned - 1, "fell since the scan")
  source.live[5] = { price = scanned + 1 } eq(source.Price(5).now, scanned, "rose since the scan")
end

do -- what a vendor pays: unknown while the item loads, 0 only when he pays nothing
  G.start() local pays = G.ns.Sources.VendorPays
  G.sells = 25 eq(pays(5), 25, "his price") G.sells = 0 eq(pays(5), 0, "nothing")
  C_Item.GetItemInfo = function() end eq(pays(6), nil, "never loaded: unknown")
end
