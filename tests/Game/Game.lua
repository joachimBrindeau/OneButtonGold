-- Assembles a simulated game for each set of test suites.
local G = {}
local function none() end

function G.eq(a, b, what) if a ~= b then error(("%s: expected %s, got %s"):format(what, tostring(b), tostring(a)), 2) end end
function G.has(s, part) if not s:find(part, 1, true) then error(("expected %q in %q"):format(part, s), 2) end end

-- Random numbers that are the same on every machine: 1 to n each.
function G.random(seed)
  return function(n) seed = (seed * 16807) % 2147483647 return seed % n + 1 end
end

-- The player leaves every window he is at.
function G.leave()
  for where, event in pairs({ ah = "AUCTION_HOUSE_CLOSED", merchant = "MERCHANT_CLOSED" }) do if G.ns.at[where] then G.fire(event) end end
  if G.ns.at.mail then G.closeMail() end
  if G.profession then G.closeProfession() end
end

local function model(name, ...)
  local chunk, err = loadfile("tests/Game/" .. name .. ".lua")
  if not chunk then error(err, 2) end
  return chunk(G, ...)
end

model("Loader")
local frames = model("Frames", none)
local scan = model("Scan")
local professions = model("Professions")
local merchant = model("Merchant")
local auctionHouse = model("Auctions", none)
local mailbox = model("Mailbox")
local map = model("Map")
local clock = model("Clock")
local bags = model("Bags", none)
local world = model("World", map, clock, bags)

-- Without the window, unless asked: a refresh would then ask for the next step by itself.
function G.start(window, setup) G.new() return G.login(window, setup) end

-- A /reload replaces the addon's runtime, not the simulated game world or saved variables.
function G.login(window, setup)
  frames(true) auctionHouse() G.tickers = {}
  local ns = G.load({}, function(f) return window or not G.window(f) end)
  G.ns = ns
  G.knownPrices(ns.Sources)
  G.quietVisits(ns)
  if setup then setup(ns) end
  G.fire("MERCHANT_SHOW") -- must be harmless before login
  G.fire("PLAYER_LOGIN")
  ns.Core.Lines = ns.Lines -- for the tests
  ns.Planner.MAX_SLIPPAGE = ns.Planner.SLIPPAGE -- a fixed limit of 10%, except where the tests set the real one
  ns.Planner.BASE.maxListed = ns.Planner.BASE.listed -- the same for how much of a product is made
  G.usualSales, ns.Sources.UsualSales = ns.Sources.UsualSales, none -- all goods sell, except where the tests set the real one
  return ns.Core
end

-- Keep the same fixture handle for suites, but never carry their state into a new world.
local helpers = {}
function G.new()
  for k in pairs(G) do G[k] = nil end
  for k, v in pairs(helpers) do G[k] = v end
  world() frames() scan() professions() merchant() auctionHouse() mailbox()
  return G
end
for k, v in pairs(G) do helpers[k] = v end

return G
