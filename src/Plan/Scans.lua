-- How fresh Auction House scans affect the plan.
local _, ns = ...
local P, C = ns.Planner, ns.Core

local BATCH = 100 -- the most items the game takes in one search. More can disconnect the player
local TRIES = 3 -- how often one search may get lost
-- The scan in progress: { ids, began, found, from, batch, sent, more, lost }. found: how many are on sale. from: where the current search starts in ids.
-- batch: its items. sent: when it was asked. more: the rest of its answer is still to ask.
local scan

function C.Scanning() return ns.at.ah and scan ~= nil end

local function stop()
  local items = #scan.ids
  ns.Say(("Read the prices of %d items in %d seconds. %d are on sale."):format(items, time() - scan.began, scan.found))
  scan = nil
  ns.Sources.Scanned(items)
  ns.Sources.Prune()
  C.Recheck()
  C.Fresh()
end

local function fail()
  scan, C.waiting, C.arrived = nil, nil, nil
  ns.Say("The Auction House does not answer, so I could not read all prices. Try again in a moment.")
  ns.Refresh()
end

-- Asks what is next, when the game is ready for it. Names and icons are not needed, so we never wait for them.
function C.ScanOn()
  if not C.Scanning() or scan.sent and time() - scan.sent < ns.ANSWER then return end
  if not C_AuctionHouse.IsThrottledMessageSystemReady() then return end
  if scan.sent then -- lost: search again from the start of this batch
    scan.lost, scan.more = scan.lost + 1, nil
    if scan.lost >= TRIES then return fail() end
  end
  scan.sent = time()
  if scan.more then return C_AuctionHouse.RequestMoreBrowseResults() end
  local keys = {}
  scan.batch = {}
  for i = scan.from, math.min(scan.from + BATCH - 1, #scan.ids) do
    scan.batch[scan.ids[i]] = true
    keys[#keys + 1] = ns.Sources.ItemKey(scan.ids[i])
  end
  C_AuctionHouse.SearchForItemKeys(keys, {})
end

local function answered()
  if not C.Scanning() or not scan.sent then return end
  local found = {}
  for _, row in ipairs(C_AuctionHouse.GetBrowseResults()) do
    local id = row.itemKey.itemID
    if not scan.batch[id] then return end -- the answer to another search, such as one by hand
    if row.totalQuantity > 0 and row.minPrice > 0 then
      local f = found[id] or { price = row.minPrice, listed = 0 }
      found[id] = f
      f.price, f.listed = math.min(f.price, row.minPrice), f.listed + row.totalQuantity
    end
  end
  scan.sent, scan.more = nil, not C_AuctionHouse.HasFullBrowseResults()
  if not scan.more then
    for id, f in pairs(found) do
      ns.Sources.Seen(id, f.price, f.listed)
      scan.found = scan.found + 1
    end
    scan.from, scan.lost = scan.from + BATCH, 0
    if scan.from > #scan.ids then return stop() end
  end
  if ns.UI then ns.UI.ShowStep() end -- the list stays the same
  C.ScanOn()
end

function C.Scan()
  if ns.at.ah and not scan then
    scan = { ids = ns.Sources.Wanted(), began = time(), found = 0, from = 1, lost = 0 }
    if #scan.ids == 0 then return stop() end
    C.ScanOn()
  end
  ns.Refresh()
end

-- Meanwhile we look up nothing else: the game answers one search at a time.
function C.ScanStep()
  local done, all = C.Progress()
  return ns.Step("plan", ("Reading prices for your next plan (%d%%)..."):format(100 * (scan.from - 1) / #scan.ids), nil,
    C.waiting and "Your plan follows by itself"
    or all > 0 and done == all and "Nothing left to sell. You can leave, or wait for the next plan" or "Only what you can make, buy or resell")
end

local function tooOld() return (ns.Sources.ScanAge() or math.huge) > ns.Sources.OLD end
-- True when a new plan needs prices that only the Auction House has.
function C.Outdated() return not ns.at.ah and tooOld() end
local function freshen()
  if (ns.Sources.ScanAge() or math.huge) >= ns.Sources.NEW or #ns.Sources.Wanted() > (ns.char.scannedItems or 0) then C.Scan() end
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
local function arriving() return C.arrived == "new" end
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

ns.On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED AUCTION_HOUSE_BROWSE_RESULTS_ADDED", answered)
ns.On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", C.ScanOn)
-- Refused: asked again on the next look.
ns.On("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED AUCTION_HOUSE_BROWSE_FAILURE", function() if scan and scan.sent then scan.sent = 0 end end)
-- "new" until prices and the plan are looked at, then "planning" until the plan is made.
ns.On("AUCTION_HOUSE_CLOSED", function() C.waiting, scan, C.arrived = nil, nil, nil ns.Refresh() end) -- this ends a scan
