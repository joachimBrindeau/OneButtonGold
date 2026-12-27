-- Exercises which prices the plan uses.
local G, S = ...
local eq = G.eq
local said, flip = S.said, S.flip
local C

local function planned() C.MakePlan() return #C.Lines() end

C = flip() G.age = 1 eq(planned(), 1, "yesterday's price") G.age = 2 eq(planned(), 0, "an old price") G.age = nil eq(planned(), 0, "a price of unknown age")
-- Auctionator's price history has changed shape: keep the plan we have, and say so.
for what, history in pairs({ gone = false, ["nothing"] = function() end, empty = function() return {} end,
  ["other names"] = function() return { { lowest = 1000, available = 5000 } } end, ["an error"] = function() error("changed") end }) do
  C = flip() local before = NextGoldCharDB.plan
  Auctionator.Database.GetPriceHistory = history or nil
  local ok = pcall(C.MakePlan)
  eq(ok, true, "no Lua error: " .. what) eq(said("Auctionator has changed"), true, "says so: " .. what) eq(NextGoldCharDB.plan, before, "keeps the plan: " .. what)
end
for _, bind in ipairs({ 1, 4 }) do C = flip() G.bind = bind eq(planned(), 0, "cannot be sold: " .. bind) end

-- Sales and scan times of one ruleset and faction say nothing about another.
do
  C = G.start() local S = G.ns.Sources S.AddSales("Item5", 10, 0, 100) eq(S.ScanAge(), 100, "scanned here")
  Auctionator.State.CurrentRealm = "PvE Horde" C = G.login() S = G.ns.Sources
  eq((S.Sales("Item5")), 0, "not sold there") eq(S.ScanAge(), nil, "nor scanned") S.AddSales("Item5", 3, 0, 100)
  Auctionator.State.CurrentRealm = "PvP" C = G.login() eq((G.ns.Sources.Sales("Item5")), 10, "kept apart")
end
