-- Runs the test suites in their prescribed order.
-- Optional price replay: lua5.1 tests/run.lua [folder containing ctx.tsv plus history.tsv].
local print = print -- the simulated game captures the addon's messages
local function suite(name, ...)
  local run, err = loadfile("tests/" .. name .. ".lua")
  if not run then error(err, 2) end
  return run(...)
end

local G = dofile("tests/game.lua")
G.new()
local P = G.planner()
local most = P.BASE.maxListed
local fixtures = suite("Plan/Planner/Fixtures", G, P)
for _, name in ipairs({ "Lines", "Selection", "Profiles", "Shortages", "Chains", "Wage", "Skill", "Capacity", "Lessons", "Route", "Parts", "Supply", "Worlds" }) do
  suite("Plan/Planner/" .. name, G, P, fixtures)
end
P.BASE.maxListed = most
suite("Plan/Replay", P, arg[1], print)
suite("Plan/Cycle", G)

suite("Game/Isolation", G)
local scenarios = suite("Scenarios", G)
for _, name in ipairs({
  "Stops/Merchant",
  "Stops/AuctionPost",
  "Stops/AuctionDeposit",
  "Stops/AuctionPostPrice",
  "Stops/AuctionBuy",
  "Stops/AuctionQuote",
  "Stops/AuctionReceipt",
  "Stops/AuctionLookup",
  "Stops/AuctionCheck",
  "Stops/Auction",
  "Stops/AuctionReprice",
  "Stops/Mail",
  "Stops/Earnings",
  "Stops/Craft",
  "Stops/CraftChains",
  "Stops/CraftBatch",
  "Stops/CraftRequirements",
  "Plan/Core",
  "Plan/Setup",
  "Plan/Steps",
  "Plan/Scan",
  "Plan/Rounds",
  "Plan/Leveler",
  "Plan/Guide",
  "Plan/Lessons",
  "Plan/Bags",
  "Plan/Collector",
  "Data/Events",
  "Data/Recipes",
  "Data/RecipeSources",
  "Data/RecipeWays",
  "Data/Prices",
  "Data/History",
  "Data/Sales",
  "Data/Bags",
  "Data/LeftOver",
  "Data/Costs",
  "Data/Vendors",
  "Data/Time",
  "Plan/Random",
  "UI/Steps",
  "UI/Items",
  "UI/LogWindow",
}) do
  suite(name, G, scenarios)
end
suite("UI/Window", G)
print("all tests passed")
