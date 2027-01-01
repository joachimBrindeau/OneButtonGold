-- How fresh Auction House scans affect the plan.
local _, ns = ...
local P, C = ns.Planner, ns.Core

C.BATCH = 100 -- the most items the game takes in one search. More can disconnect the player
local TRIES = 3 -- how often one search may get lost
local LOADING = 3 -- seconds that item levels get to load
-- The scan in progress. ids: all items to ask for. from: where the current search starts in ids. batch: its items. rows: its answer so far.
-- sent: when we last asked. more: the rest of the answer is still to ask. lost, empty: how often this search got no answer, or an empty one.
-- since: the last answer. began: when it started, or went on after a break.
-- loading: the item whose level the next batch still needs.
-- note: what is kept of it in ns.char.scan, also when it is cut off: { at, items, found, lost, took, ended, done }.
-- at: when it started. took: seconds of work, without breaks. ended: "done", "closed", "busy" or "lost", nil when the game was reloaded.
-- done: the items read so far, or known to be bound, so that the next scan asks only for others.
local scan
local asking -- true while we search ourselves
-- The search of the player or another addon, whose results ours would replace: { at, full }. at: its last sign of life.
-- full: all of it was read. A scan like Auctionator's asks for page after page, for minutes. The game does not tell when one is given up.
local other
local function waiting() return other and time() - other.at < (other.full and 1 or ns.ANSWER) end -- a second to use what it read

function C.Scanning() return ns.at.ah and scan ~= nil end
-- True while the scan has something to ask, and no answer to wait for.
function C.MustAsk() return scan ~= nil and not scan.sent end

-- ended: why no more is asked. Nil while it goes on.
local function note(ended)
  local n = scan.note
  n.took, scan.began, n.ended = n.took + time() - scan.began, time(), ended
end

local function stop()
  note("done")
  local n = scan.note
  ns.Say(("Read the prices of %d items in %d seconds. %d are on sale."):format(n.items, n.took, n.found))
  if n.took > 0 then FlashClientIcon() end -- only when the game is in the background
  scan = nil
  ns.char.scanned = time()
  ns.Sources.Prune()
  ns.Deliveries.Scanned()
  C.Recheck()
  C.Fresh()
end

local function fail(why)
  note(why)
  scan, C.waiting, C.arrived = nil, nil, nil
  ns.Say("The Auction House does not answer, so I could not read all prices. The next scan goes on from here. Try again in a moment.")
  ns.Refresh()
end

-- Asks what is next, when the game is ready for it. Names and icons are not needed, so we never wait for them.
function C.ScanOn()
  if not C.Scanning() then return end
  if waiting() or ns.Auction.BeforeScan() then scan.since, scan.began = time(), time() return end
  if scan.sent and ns.Awaiting(scan.sent) then return end
  if not C_AuctionHouse.IsThrottledMessageSystemReady() then
    if time() - scan.since >= ns.ANSWER * TRIES then fail("busy") end
    return
  end
  if scan.sent then -- lost: search again from the start of this batch
    scan.lost, scan.note.lost = scan.lost + 1, scan.note.lost + 1
    scan.sent, scan.more = nil, nil
    if scan.lost >= TRIES then return fail("lost") end
  end
  if scan.more then
    scan.sent = time()
    return C_AuctionHouse.RequestMoreBrowseResults()
  end
  local keys, batch = {}, {}
  scan.loading = nil
  for i = scan.from, math.min(scan.from + C.BATCH - 1, #scan.ids) do
    local id = scan.ids[i]
    local key, loading = ns.Sources.ItemKey(id)
    if loading and time() - scan.since < LOADING then scan.loading = id return end
    batch[id], keys[#keys + 1] = true, key
  end
  scan.sent, scan.batch, scan.rows, asking, other = time(), batch, nil, true, nil
  C_AuctionHouse.SearchForItemKeys(keys, {})
  asking = false
end

-- Keeps the lowest price and the quantity of each item in the answer.
local function keep()
  local found = {}
  for _, row in ipairs(scan.rows) do
    if row.totalQuantity > 0 and row.minPrice > 0 then
      local id = row.itemKey.itemID
      local f = found[id] or { price = row.minPrice, listed = 0 }
      found[id] = f
      f.price, f.listed = math.min(f.price, row.minPrice), f.listed + row.totalQuantity
    end
  end
  for id, f in pairs(found) do
    ns.Sources.Seen(id, f.price, f.listed)
    scan.note.found = scan.note.found + 1
  end
  for id in pairs(scan.batch) do
    scan.note.done[id], ns.Sources.live[id] = true, nil
    if not found[id] then ns.Sources.Gone(id) end
  end
  note()
end

-- added: the next part of an answer. Without it, a new answer.
local function answered(added)
  local rows, batch = added or C_AuctionHouse.GetBrowseResults(), scan and scan.batch
  local ours = batch ~= nil
  for _, row in ipairs(rows) do ours = ours and batch[row.itemKey.itemID] end
  if other then -- a late answer to ours says nothing about the other search
    if not ours or #rows == 0 then other.at, other.full = time(), C_AuctionHouse.HasFullBrowseResults() end
    return
  end
  if not (C.Scanning() and ours and (added and scan.rows or not added and scan.sent)) then return end
  if not added then scan.rows = {} end
  tAppendAll(scan.rows, rows)
  scan.sent, scan.since, scan.more = nil, time(), not C_AuctionHouse.HasFullBrowseResults()
  if not scan.more then
    if #scan.rows == 0 and scan.empty == 0 then scan.empty = 1 -- may be a late answer to another search: ask once more
    else
      keep()
      scan.from, scan.lost, scan.empty = scan.from + C.BATCH, 0, 0
      if scan.from > #scan.ids then return stop() end
    end
  end
  ns.RefreshStep()
  C.ScanOn()
end

-- Reads all prices, or the rest when the last scan was cut off less than 15 minutes ago.
-- missing: after a complete scan too, ask only for what it did not read, if anything.
local function start(missing)
  if ns.at.ah and not scan then
    local n, ids, wanted, bound = ns.char.scan, {}, ns.Sources.Wanted(ns.Lines(), C.Cleans() and ns.ForSale())
    if not (n and n.done and time() - n.at < ns.Sources.NEW and (missing or n.ended ~= "done")) then n = { at = time(), found = 0, lost = 0, took = 0, done = {} } end
    for _, id in ipairs(bound) do n.done[id] = true end -- after a reload the game may not know that yet
    for _, id in ipairs(wanted) do if not n.done[id] then ids[#ids + 1] = id end end
    if #ids == 0 and n.ended == "done" then return ns.Refresh() end
    ns.char.scan, n.items = n, #wanted
    scan = { ids = ids, note = n, began = time(), since = time(), from = 1, lost = 0, empty = 0 }
    note()
    if #scan.ids == 0 then return stop() end
    C.ScanOn()
  end
  ns.Refresh()
end

function C.Scan() start() end

-- Meanwhile we look up nothing else: the game answers one search at a time.
function C.ScanStep()
  local done, all = C.Progress()
  local items = scan.note.items
  if waiting() then
    return ns.Waiting("plan", "Waiting for another addon to finish...", "It is searching the Auction House. Reading prices for your plan follows by itself")
  end
  return ns.Waiting("plan", ("Reading prices for your next plan (%d%%)..."):format(100 * (items - #scan.ids + scan.from - 1) / items),
    C.waiting and "Your plan follows by itself"
    or all > 0 and done == all and "Nothing left to sell. You can leave, or wait for the next plan" or "Only what you can make, buy or resell")
end

local function tooOld() return (ns.Sources.ScanAge() or math.huge) > ns.Sources.OLD end
-- True when a new plan needs prices that only the Auction House has.
function C.Outdated() return not ns.at.ah and tooOld() end
-- True when a new plan has to wait for them. A route needs no prices.
local function needsPrices() return not C.Collects() and C.Outdated() end

-- True when there are newer prices than those of this time.
local function newer(at)
  local age = ns.Sources.ScanAge()
  return at and age and not C.Scanning() and time() - age > at or false
end
-- True when there are newer prices than the plan was made with.
function C.Stale() return newer(ns.char.plan and ns.char.plan.at) end

-- True when the Auction House has work that no plan knows of yet: goods to sell that no scan read, or that the next plan posts.
function C.Unsold()
  if not C.Cleans() or ns.at.ah then return false end
  local read = (ns.char.scan or {}).done or {}
  for id in pairs(ns.ForSale()) do if not (read[id] or C.Passed("sell" .. id)) then return true end end
  for _, i in ipairs(ns.LeftOver()) do if i.act == "post" and not C.Passed(i.pass) then return true end end
  return false
end

-- True while a plan that was begun still leads to a vendor. It stays then, for a day at most: posting a full load is no
-- reason to change it. What the Auction House sells needs a new plan at each visit, with its price checks.
-- So does a vendor on another continent: a new plan tells whether the journey still pays.
function C.GoesOn()
  if ns.Deliveries.HoldsPlan() then return true end
  local plan = ns.char.plan
  if not plan or not plan.counted or time() - (plan.at or 0) > ns.Sources.OLD then return false end
  local shortages = ns.Shortages(nil, ns.Lines()) -- only regular work can keep the plan once the delivery hold ends
  for _, s in ipairs(shortages) do if s.source == "ah" then return false end end
  for _, shop in ipairs((ns.ToBuy(shortages))) do if not ns.Overseas(shop.id) then return true end end
  return false
end

-- Work in progress, which a new plan must not replace: goods in the bags to post, a plan that goes on,
-- and materials paid in this visit.
local function busy()
  if C.GoesOn() then return true end
  for _, l in ipairs(ns.Lines()) do if ns.ReadyToPost(l) and ns.PostingStock(l.output) > 0 then return true end end
  return not C.arrived and C.InUse()
end

-- Nothing in the plan can be done now, or there is none. Not when the player skipped something: then it waits for the next visit.
local function idle()
  for _, l in ipairs(ns.Lines()) do if l.left > 0 or ns.ReadyToPost(l) then return false end end
  return not (ns.char.plan and ns.char.plan.skipped)
end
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
-- A recipe was learned, or a setting changed: plan with it, unless there is work in progress. Then the next plan has it.
-- With old prices, the next visit to the Auction House makes it.
function C.Replan()
  if C.Planning() or not busy() and not needsPrices() then return C.NewPlan() end
  ns.Collector.Refresh()
  ns.Refresh()
end
-- The player asks for a new plan: also in place of one that was begun. Goods and paid materials come along.
-- Old prices would only empty it, so then it stays until the next visit to the Auction House.
function C.RefreshPlan()
  if not needsPrices() then return C.NewPlan() end
  if ns.char.plan then ns.char.plan.refresh = true end
  ns.Say("Prices are too old for a new plan. It follows at your next visit to the Auction House.")
  ns.Refresh()
end
-- For the open window: there is no plan yet, or every product is done. The next one follows by itself. True when it does.
local followed -- the plan it was tried after, once: one that cannot be made would be tried for ever
function C.Continue()
  local plan, done, all = ns.char.plan or "none", C.Progress()
  if followed == plan or ns.char.plan and (all == 0 or done < all or plan.skipped) then return end
  if C.arrived or C.Planning() or C.Scanning() or ns.Deliveries.HoldsPlan() or tooOld() or ns.Sources.UnreadProfession() then return end
  followed = plan
  C.MakePlan()
  return true
end
-- Something may have changed: plans when prices are newer, or when there is nothing to do.
function C.Fresh()
  if C.waiting or not (C.Planning() or busy()) and (C.Stale() or idle() and not tooOld()) then return C.MakePlan() end
  reprice()
  ns.Collector.Refresh()
  ns.Refresh()
end

-- Each visit makes a new plan, which waits for that before buying.
local function arriving() return C.arrived == "new" end
function C.ArrivalStep()
  if not arriving() then return end
  local step = C.PlanningStep()
  step.ours = function() return not (ns.Auction.CountPending() or ns.Auction.HeldUp()) end
  return step
end

-- At the Auction House, once per visit: post what can be posted here, count our auctions, then scan and plan. A plan that goes on stays.
function C.Arrive()
  if not arriving() or C.Scanning() or ns.Auction.BeforeScan() or not ns.Auction.Counted() then return end
  local plan = ns.char.plan
  local stays = not (plan and plan.refresh) and C.GoesOn()
  C.arrived = not stays and "planning" or nil
  start(true)
  if not stays then C.MakePlan() else C.Fresh() end
end

-- A plan at today's prices: after a scan when they are old.
function C.NewPlan()
  start(true)
  C.MakePlan()
end

-- Prices may have changed, at a new visit or after a scan: goods on hold are looked at again.
function C.Recheck()
  for _, l in ipairs(ns.Lines()) do P.Recheck(l, ns.PlanAtHand(l.output)) end
end

ns.On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function() answered() end)
ns.On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", answered)
-- A search by the player or another addon replaces ours. Leave it alone until it is done, then ask this batch again.
-- Seen without a scan too, as it may start first.
for _, name in ipairs({ "SearchForItemKeys", "SendBrowseQuery", "SearchForFavorites", "ReplicateItems" }) do
  hooksecurefunc(C_AuctionHouse, name, function()
    if asking then return end
    if C.Scanning() and not waiting() then note() end -- the wait is no work
    other = { at = time() }
    if scan then scan.sent, scan.more, scan.rows = nil, nil, nil end
  end)
end
hooksecurefunc(C_AuctionHouse, "RequestMoreBrowseResults", function() if other then other.at, other.full = time(), nil end end)
ns.On("REPLICATE_ITEM_LIST_UPDATE", function() if other then other.at, other.full = time(), true end end)
ns.On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", C.ScanOn)
ns.On("ITEM_DATA_LOAD_RESULT", function(id, success)
  if success and scan and scan.loading == id then
    scan.loading = nil
    C.ScanOn()
  end
end)
-- Refused: asked again on the next look.
ns.On("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED AUCTION_HOUSE_BROWSE_FAILURE", function() if scan and scan.sent then scan.sent = 0 end end)
-- "new" until prices and the plan are looked at, then "planning" until the plan is made.
ns.On("AUCTION_HOUSE_CLOSED", function() -- this ends a scan
  if scan then note("closed") end
  C.waiting, scan, C.arrived, other = nil, nil, nil, nil
  ns.Refresh()
end)
