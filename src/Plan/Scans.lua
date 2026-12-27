-- How fresh Auction House scans affect the plan.
local _, ns = ...
local P, C = ns.Planner, ns.Core

local progress -- of a scan by Auctionator, in percent

-- Auctionator's scan, which exists once the Auction House was open.
local function scanner() return Auctionator.State.IncrementalScanFrameRef end
function C.Scanning() return ns.at.ah and progress ~= nil end

function C.Scan()
  if ns.at.ah and scanner() and not C.Scanning() then scanner():InitiateScan() end
  ns.Refresh()
end

-- Meanwhile we search for nothing: Auctionator would drop the prices it has read so far.
function C.ScanStep()
  local done, all = C.Progress()
  return ns.Step("plan", ("Reading prices for your next plan (%d%%)..."):format(progress), nil, C.waiting and "Your plan follows by itself"
    or all > 0 and done == all and "Nothing left to sell. You can leave, or wait for the next plan" or "Auctionator is reading all prices")
end

local function tooOld() return (ns.Sources.ScanAge() or math.huge) > ns.Sources.OLD end
-- True when a new plan needs prices that only the Auction House has.
function C.Outdated() return not ns.at.ah and tooOld() end
-- Scans when prices are old: over a day, of another market, or when Auctionator finds so.
local function freshen()
  if tooOld() or ns.Sources.ScannedElsewhere() or scanner() and scanner():IsAutoscanReady() then C.Scan() end
end

-- True when there are newer prices than those of this time.
local function newer(at)
  local age = ns.Sources.ScanAge()
  return at and age and not C.Scanning() and time() - age > at or false
end
-- True when there are newer prices than the plan was made with.
function C.Stale() return newer(ns.char.plan and ns.char.plan.at) end

-- True while a plan that was begun still leads to a vendor. It stays then, for a day at most: posting a full load is no
-- reason to change it. What the Auction House sells needs a new plan at each visit, with its price checks.
function C.GoesOn()
  local plan, money = ns.char.plan, GetMoney()
  if not plan or not plan.counted or time() - (plan.at or 0) > ns.Sources.OLD then return false end
  local vendor = false
  for _, s in ipairs(ns.Shortages()) do
    if s.source == "ah" then return false end
    vendor = vendor or s.unit <= math.min(s.limit, money)
  end
  for _, l in ipairs(plan.lines) do vendor = vendor or l.kind == "vendor" and l.left > 0 and l.unitCost <= money end
  return vendor
end

-- Work in progress, which a new plan must not replace: goods in the bags to post, a plan that goes on,
-- and materials paid in this visit.
local function busy()
  if C.GoesOn() then return true end
  for _, l in ipairs(ns.Lines()) do if ns.ReadyToPost(l) and ns.Bags(l.output) > 0 then return true end end
  return not C.arrived and C.InUse()
end

-- A plan that newer prices may replace by themselves, also a finished one. Not after a reset, until the next visit: then it has no time.
local function open() return ns.char and ns.char.plan and not busy() end
-- A plan in progress stays, at the new prices. Once per scan: what we look up later is newer.
local function reprice()
  local plan = ns.char and ns.char.plan
  if not plan or not newer(plan.priced or plan.at) then return end
  plan.priced = time()
  for _, l in ipairs(plan.lines) do
    local sale = not l.part and ns.Sources.Price(l.output)
    if sale then
      local _, _, unit, sales = ns.Sources.Sales(ns.Name(l.output))
      P.Reprice(l, P.Ask(sale, unit, sales))
    end
  end
end
function C.Fresh()
  if C.waiting or open() and C.Stale() then return C.MakePlan() end
  reprice()
  ns.Refresh()
end

-- Only the first plan needs a click. After a reset, the next visit makes a new one. A rolling plan waits for the visit before buying.
local function arriving() return C.arrived == "new" and scanner() end
function C.ArrivalStep()
  if arriving() and ns.char.plan then return ns.Step("plan", "Making your plan...") end
end

-- At the Auction House, once per visit: post what can be posted here, count our auctions, then scan and plan. A plan that goes on stays.
function C.Arrive()
  if not arriving() or C.Scanning() or ns.Auction.PostStep() or not ns.Auction.Counted() then return end
  local stays = C.GoesOn()
  C.arrived = not stays and "planning" or nil
  freshen()
  if ns.char.plan and not stays then C.MakePlan() else C.Fresh() end
end

-- A plan the player asks for. After a scan when prices are old.
function C.NewPlan()
  freshen()
  C.MakePlan()
end

-- Prices may have changed, at a new visit or after a scan: goods on hold are looked at again.
function C.Recheck()
  for _, l in ipairs(ns.Lines()) do P.Recheck(l, ns.Bags(l.output) + ns.Bank(l.output)) end
end

-- Both kinds of scan, whoever started it. Before the next one, which must find the scan done.
local summary, full = Auctionator.IncrementalScan.Events, Auctionator.FullScan.Events
Auctionator.EventBus:Register({ ReceiveEvent = function(_, event, part)
  local before = progress
  local complete = event == summary.ScanComplete or event == full.ScanComplete
  if ns.at.ah and complete then ns.Sources.Scanned() C.Recheck() end
  progress = not complete and math.floor((part or 0) * 100) or nil
  if before and progress then
    if progress ~= before and ns.UI then ns.UI.ShowStep() end -- the list stays the same
  else ns.Refresh() end
end }, { summary.ScanStart, summary.ScanProgress, summary.ScanComplete, full.ScanStart, full.ScanProgress, full.ScanComplete })
Auctionator.API.v1.RegisterForDBUpdate("OneButtonGold", C.Fresh)
-- "new" until prices and the plan are looked at, then "planning" until the plan is made.
ns.On("AUCTION_HOUSE_CLOSED", function() C.waiting, progress, C.arrived = nil, nil, nil ns.Refresh() end) -- this ends a scan
