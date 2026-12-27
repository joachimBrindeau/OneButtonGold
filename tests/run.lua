-- Runs every test suite, with an optional price replay: lua5.1 tests/run.lua [folder with ctx.tsv and history.tsv].
local print = print -- the simulated game captures the addon's messages
local function suite(name, ...)
  local run, err = loadfile("tests/" .. name .. ".lua")
  if not run then error(err, 2) end
  return run(...)
end

local G = dofile("tests/game.lua")
local P = suite("Plan/Planner", G)
suite("Plan/Replay", P, arg[1], print)
suite("Plan/Cycle", G)

G = dofile("tests/game.lua")
local scenarios = suite("Scenarios", G)
for _, name in ipairs({
  "Stops/Merchant",
  "Stops/AuctionPost",
  "Stops/AuctionBuy",
  "Stops/AuctionLookup",
  "Stops/AuctionCheck",
  "Stops/Auction",
  "Stops/Mail",
  "Stops/Earnings",
  "Stops/Craft",
  "Plan/Core",
  "Plan/Setup",
  "Plan/Steps",
  "Plan/Scan",
  "Plan/Guide",
  "Plan/Lessons",
  "Data/Recipes",
  "Data/Prices",
  "Data/Sales",
  "Data/Bags",
  "Data/Costs",
  "Data/Vendors",
  "Data/Time",
  "UI/Steps",
  "UI/Items",
  "UI/LogWindow",
}) do
  suite(name, G, scenarios)
end
suite("UI/Window", dofile("tests/game.lua"))
print("all tests passed")
