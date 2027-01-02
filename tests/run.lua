-- Runs the test suites in their prescribed order.
-- Optional price replay: lua5.1 tests/run.lua CONTEXT [SNAPSHOTS].
local print = print -- the simulated game captures the addon's messages
local function suite(name, ...)
  local run, err = loadfile("tests/" .. name .. ".lua")
  if not run then error(err, 2) end
  return run(...)
end

local G = dofile("tests/Game/Game.lua")
G.new()
local P = G.planner()
local most = P.BASE.maxListed
local fixtures = suite("Planner/Fixtures", G, P)
for _, name in ipairs({ "Lines", "Selection", "Profiles", "Materials", "Chains", "Wage", "Skill", "Capacity", "Lessons", "Route", "Parts", "Supply", "Worlds",
  "Earning" }) do
  suite("Planner/" .. name, G, P, fixtures)
end
P.BASE.maxListed = most
suite("Rounds/SnapshotPricesTest", P)
suite("Rounds/Replay", P, arg[1], print, arg[2])
suite("Rounds/Cycle", G)
suite("Rounds/Speed", G)
suite("Rounds/Deliveries", G)
suite("Rounds/Exchanges", G)

suite("Rounds/Isolation", G)
local scenarios = suite("Game/Scenarios", G)
for _, name in ipairs({
  "Stops/Merchant",
  "Stops/Delivery",
  "Stops/Auction/Post",
  "Stops/Auction/Deposit",
  "Stops/Auction/PostPrice",
  "Stops/Auction/Buy",
  "Stops/Auction/Quote",
  "Stops/Auction/Receipt",
  "Stops/Auction/Lookup",
  "Stops/Auction/Checks",
  "Stops/Auction/Inventory",
  "Stops/Auction/Reprice",
  "Stops/Auction/Limits",
  "Stops/Mail/Mail",
  "Stops/Ledger",
  "Stops/Craft/Craft",
  "Stops/Craft/Search",
  "Stops/Craft/Chains",
  "Stops/Craft/Batch",
  "Stops/Craft/Requirements",
  "Stops/Craft/Enchants",
  "Plan/Core",
  "Plan/Setup",
  "Plan/Steps",
  "Plan/Scans",
  "Plan/Rounds",
  "Plan/Leveler",
  "Plan/Guide",
  "Data/Recipes/Lessons",
  "Data/Recipes/Bags",
  "Plan/Collector",
  "Plan/Cleaner",
  "Base/Form",
  "Base/Structure",
  "Base/Events",
  "Data/Recipes/Known",
  "Addons/RecipeSources",
  "Addons/Exchanges",
  "Data/Exchanges/Balances",
  "Data/Exchanges/Rewards",
  "Data/Exchanges/Known",
  "Data/Exchanges/Facts",
  "Data/Exchanges/Market",
  "Data/Recipes/Ways",
  "Data/Market/Prices",
  "Data/Market/History",
  "Data/Market/Catalogue",
  "Data/Market/Sales",
  "Data/Stock/Bags",
  "Plan/Needs",
  "Data/Stock/Costs",
  "Data/Travel/Vendors",
  "Data/Travel/Time",
  "Rounds/Travel",
  "Data/Published",
  "Rounds/Random",
  "UI/StepButton",
  "UI/Timing",
  "Base/Text",
  "UI/Log/LogWindow",
}) do
  suite(name, G, scenarios)
end
suite("UI/Window", G)
suite("UI/Shared/Frames", G)
print("all tests passed")
