-- How fresh Auction House scans affect the plan.
local _, ns = ...
local P, C = ns.Planner, ns.Core

local TRIES = 3 -- how often one request may get lost
-- The scan in progress: all pages of a search for everything. Searches by item key are quicker to ask, but leave out most goods on sale.
-- sent: when we last asked. more: there are pages left to ask for. found: { price, listed } by item, so far. lost: how often this request got no answer.
-- again: the whole answer was doubtful, once. since: the last answer. began: when it started, or went on after a wait.
-- rows: the item keys read so far, as text. twice: something was asked twice, so a late answer may still come.
-- doubt: one came, so the game may have left out a page.
-- note: what is kept of it in ns.char.scan, also when it is cut off: { at, last, found, lost, took, ended }.
-- at: when it started. found: how many goods are on sale. last: the same of the last complete scan. took: seconds of work, without waits.
-- ended: "done", "closed", "busy" or "lost", nil when the game was reloaded.
local scan
local asking -- true while we search ourselves
-- The search of the player or another addon, whose results ours would replace: { at, full, late }. at: its last sign of life.
-- full: all of it was read. A scan like Auctionator's asks for page after page, for minutes. The game does not tell when one is given up.
-- late: our own search was still to be answered, so the first answer may be ours.
local other
local function waiting() return other and ns.Recent(other.at, other.full and 1) end -- a second to use what it read

-- Blizzard checks the selected item's deposit on every request. It can compare nil with our gold.
local function sellDraft()
  local ah = AuctionHouseFrame
  for _, frame in ipairs({ ah.CommoditiesSellFrame, ah.ItemSellFrame }) do
    if frame:IsVisible() and frame:GetItem() then return true end
  end
end

function C.Scanning() return ns.at.ah and scan ~= nil end
-- True while the scan has something to ask, and no answer to wait for.
function C.MustAsk() return scan ~= nil and not scan.sent end

-- ended: why no more is asked. Nil while it goes on.
local function note(ended)
  local n = scan.note
  n.took, scan.began, n.ended = n.took + time() - scan.began, time(), ended
end

-- All prices are new, as of this time.
local function priced(at)
  ns.char.scanned = at
  ns.Sources.Prune()
  ns.Deliveries.Scanned()
  C.Recheck()
  C.Fresh()
end

local function stop()
  note("done")
  local n = scan.note
  ns.Say(("Read the prices of %d goods in %d seconds."):format(n.found, n.took))
  if n.took > 0 then FlashClientIcon() end -- only when the game is in the background
  ns.Sources.Scanned(not scan.doubt and scan.found or nil)
  scan = nil
  priced(time())
end

local function fail(why)
  note(why)
  scan, C.waiting, C.arrived = nil, nil, nil
  ns.Say("The Auction House does not answer, so I could not read all prices. Try again in a moment.")
  ns.Refresh()
end

-- Asks what is next, when the game is ready for it. Names and icons are not needed, so we never wait for them.
function C.ScanOn()
  if not C.Scanning() then return end
  if waiting() or sellDraft() or ns.Auction.BeforeScan() then scan.since, scan.began = time(), time() return end
  if ns.Recent(scan.sent) then return end
  if not C_AuctionHouse.IsThrottledMessageSystemReady() then
    if not ns.Recent(scan.since, ns.ANSWER * TRIES) then fail("busy") end
    return
  end
  if scan.sent then
    scan.lost, scan.note.lost = scan.lost + 1, scan.note.lost + 1
    if scan.lost >= TRIES then return fail("lost") end
  end
  scan.sent = time()
  if scan.more then return C_AuctionHouse.RequestMoreBrowseResults() end
  asking, other = true, nil
  C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {}, filters = {}, itemClassFilters = {} })
  asking = false
end

-- Keeps the lowest price and the quantity of each item, over all its variants and pages. Our own auctions are no market:
-- they do not count as listed, and a price that only we ask tells nothing.
-- The game gives one row for each item key. One that comes again, on a late page or as auctions changed meanwhile, does not count.
-- Returns true when most of them came before.
local function keep(rows)
  local known = 0
  for _, row in ipairs(rows) do
    local k = row.itemKey
    local id, key = k.itemID, k.itemID .. ":" .. k.itemLevel .. ":" .. k.itemSuffix .. ":" .. k.battlePetSpeciesID
    if scan.rows[key] then known = known + 1
    elseif row.totalQuantity > 0 and row.minPrice > 0 then
      local f = scan.found[id]
      if not f then
        f = { price = row.minPrice, listed = 0 }
        scan.found[id], scan.note.found = f, scan.note.found + 1
      end
      f.price, f.listed = math.min(f.price, row.minPrice), f.listed + row.totalQuantity
      f.ours = f.ours or row.containsOwnerItem
      f.others = f.listed - (f.ours and ns.Listed(id) or 0)
      if f.others > 0 then ns.Sources.Seen(id, f.price, f.others) end
    end
    scan.rows[key] = true
  end
  note()
  return known > #rows / 2
end

-- added: the next page. Without it, the first page of a new answer.
local function answered(added)
  if other then
    if other.late then other.late = nil else other.at, other.full = time(), C_AuctionHouse.HasFullBrowseResults() end
    return
  end
  if not C.Scanning() then return end
  if not added and scan.more and scan.twice then scan.doubt = true end -- the list of the game started over
  if added and not scan.more or not added and (scan.more or not scan.sent) then return end
  local rows = added or C_AuctionHouse.GetBrowseResults()
  if not added then scan.found, scan.rows, scan.note.found, scan.twice, scan.doubt = {}, {}, 0, nil, nil end
  if keep(rows) and scan.twice then scan.doubt = true end
  scan.twice = scan.twice or scan.lost > 0
  scan.sent, scan.since, scan.lost, scan.more = nil, time(), 0, not C_AuctionHouse.HasFullBrowseResults()
  if not scan.more then
    if scan.again or not scan.doubt and scan.note.found > scan.note.last / 2 then return stop() end
    scan.again = true -- a page may be missing, or far less than last time: may be a late answer to another search. Ask once more
  end
  ns.RefreshStep()
  C.ScanOn()
end

-- Reads all prices. old: only when the last complete scan is old.
local function start(old)
  if ns.at.ah and not scan then
    local n = ns.char.scan
    if old and n and n.ended == "done" and ns.Recent(n.at, ns.Sources.NEW) then return ns.Refresh() end
    n = { at = time(), last = n and (n.ended == "done" and n.found or n.last) or 0, found = 0, lost = 0, took = 0 }
    ns.char.scan = n
    scan = { note = n, began = time(), since = time(), found = {}, lost = 0 }
    note()
    C.ScanOn()
  end
  ns.Refresh()
end

function C.Scan() start() end

-- Meanwhile we look up nothing else: the game answers one search at a time.
function C.ScanStep()
  local done, all = C.Progress()
  if waiting() then
    return ns.Waiting("plan", "Waiting for another addon to finish", nil, "It is searching the Auction House. Reading prices for your plan follows by itself")
  end
  if sellDraft() then
    return ns.Waiting("plan", "Waiting for the Sell form", nil, "Clear the selected item or switch tabs to resume reading prices.")
  end
  local n = scan.note -- the game does not tell how much there is to read, so compare with the last complete scan
  local read = n.last > 0 and FormatPercentageRounded(math.min(n.found / n.last, 0.99)) or ("%d goods"):format(n.found)
  return ns.Waiting("plan", "Reading prices", read,
    C.waiting and "Your plan follows by itself"
    or all > 0 and done == all and "Nothing left to sell. You can leave, or wait for the next plan" or "All goods on sale")
end

local function tooOld() return not ns.Recent(ns.char.scanned, ns.Sources.OLD) end
-- True when a new plan needs prices that only the Auction House has.
function C.Outdated() return not ns.at.ah and tooOld() end
-- True when a new plan has to wait for them.
local function needsPrices() return C.UsesPrices() and C.Outdated() end

-- True when there are newer prices than those of this time.
local function newer(at)
  local scanned = ns.char.scanned
  return at and scanned and not C.Scanning() and scanned > at or false
end
-- True when there are newer prices than the plan was made with.
function C.Stale() return newer(ns.char.plan and (ns.char.plan.scanned or ns.char.plan.at)) end

-- True when the Auction House has work that no plan knows of yet: goods to sell before any scan, or that the next plan posts.
function C.Unsold()
  if not C.Cleans() or ns.at.ah then return false end
  if not ns.char.scanned then
    for id in pairs(ns.ForSale()) do if not C.Passed(ns.SellKey(id)) then return true end end
  end
  for _, i in ipairs(ns.LeftOver()) do if i.act == "post" and not C.Passed(i.pass) then return true end end
  return false
end

-- True while a plan that was begun still leads to a vendor. It stays then, for a day at most: posting a full load is no
-- reason to change it. What the Auction House sells needs a new plan at each visit, with its price checks.
-- So does a vendor on another continent: a new plan tells whether the journey still pays.
function C.GoesOn()
  if ns.Deliveries.HoldsPlan() then return true end
  local plan = ns.char.plan
  if not plan or not plan.counted or not ns.Recent(plan.at, ns.Sources.OLD) then return false end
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

-- True while the plan has something left to buy or make.
local function unfinished()
  for _, l in ipairs(ns.Lines()) do if l.left > 0 then return true end end
  return false
end

-- Nothing in the plan can be done now, or there is none. Not when the player skipped something: then it waits for the next visit.
local function idle()
  for _, l in ipairs(ns.Lines()) do if l.left > 0 or ns.ReadyToPost(l) then return false end end
  return not (ns.char.plan and ns.char.plan.skipped)
end
-- A plan in progress stays, at the new prices. Once per scan: what we look up later is newer.
local function reprice()
  local plan = ns.char and ns.char.plan
  if not plan or not newer(plan.priced or plan.scanned or plan.at) then return end
  plan.priced = ns.char.scanned
  P.Total(plan)
  local before, points = plan.profit, C.Points()
  for _, l in ipairs(plan.lines) do
    local sale = l.output and not l.part and ns.Sources.Price(l.output)
    if sale then
      local _, _, unit, sales = ns.Sources.Sales(ns.Name(l.output))
      local skilled = l.recipe and points(ns.char.recipes[l.recipe] or l) > 0 -- as the planner asks: not when only a part gives skill
      P.Reprice(l, P.Ask(sale, unit, sales, skilled and C.Profile()))
    end
  end
  P.Total(plan)
  plan.lost = (plan.lost or 0) + before - plan.profit
end
-- Why the player may want a new plan in place of the one he works on, nil without a reason. Only what matters: something
-- changed that the plan does not know (plan.news), or new prices took more from it than a check at the Auction House lets pass.
function C.Suggestion()
  local plan = ns.char.plan
  if not plan or C.Planning() or C.Scanning() or needsPrices() or not unfinished() then return end
  local lost = plan.lost or 0
  return plan.news or lost > (1 - P.FILLED) * math.abs(plan.profit + lost) and "Sells for " .. ns.Money(lost) .. " less now" or nil
end
-- A recipe was learned, or a setting changed: plan with it, unless the plan was begun. Then the player is told why he may
-- want a new one, and the next plan has it anyway. With old prices, the next visit to the Auction House makes it.
function C.Replan(why)
  local begun = unfinished() and not C.Unbegun()
  if C.Planning() or not (begun or busy() or needsPrices()) then return C.NewPlan() end
  if ns.char.plan then ns.char.plan.news = why or ns.char.plan.news end
  ns.Collector.Refresh()
  ns.Refresh()
end
-- A profession was read. why: what changed in its recipes, nil for nothing. opened: the player just opened it. Then a plan that
-- does not know all news is made again, also when it was begun: goods and paid materials come along. Never during a craft,
-- a delivery or an arrival: the news waits for the next opening. Without a plan there is nothing to update: the window asks for the first.
-- One that is being made may have read the recipes before: it starts again.
function C.RecipesRead(opened, why)
  if why and C.Planning() then return C.MakePlan() end
  local plan = ns.char.plan
  if not plan then return end
  plan.news = plan.news or why
  if not opened or C.arrived or C.Planning() or C.Scanning() or needsPrices() or ns.Deliveries.HoldsPlan() or ns.Craft.Busy() then return end
  if plan.news then return C.NewPlan() end
  C.Fresh()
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
-- Something may have changed: plans when there is nothing to do, or when prices are newer. Away from the Auction House those
-- come at any moment, so a plan with work left stays: the player is on his way, or crafts.
function C.Fresh()
  local newPrices = C.Stale() and (ns.at.ah or not unfinished())
  if C.waiting or not (C.Planning() or busy()) and (newPrices or idle() and not tooOld()) then return C.MakePlan() end
  reprice()
  ns.Collector.Refresh()
  ns.Refresh()
end

-- Each visit makes a new plan, which waits for that before buying.
local function arriving() return C.arrived == "new" end
function C.ArrivalStep()
  if not arriving() then return end
  return ns.Waiting("plan", "Counting your auctions", nil, nil, function() return not (ns.Auction.CountPending() or ns.Auction.HeldUp()) end)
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
  for _, l in ipairs(ns.Lines()) do if l.output then P.Recheck(l, ns.PlanAtHand(l.output)) end end
end

-- The program beside the game brings the list Blizzard publishes of this Auction House each hour: a scan without a visit.
-- Not during our own scan, nor when ours is newer. Our own auctions are no market here either.
ns.Link.On("prices", function(a)
  if a.market ~= ns.market or scan or a.at <= (ns.char.scanned or 0) then return end
  local found = {}
  for id, p in pairs(a.prices) do
    local others = p[2] - ns.Listed(id)
    found[id] = { others = others }
    if others > 0 then ns.Sources.Seen(id, p[1], others) end
  end
  ns.Sources.Scanned(found)
  priced(a.at)
end)
ns.On("PLAYER_LOGIN", function() ns.Link.Ask("prices " .. ns.market) end)

ns.On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function() answered() end)
ns.On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", answered)
-- A search by the player or another addon replaces ours. Leave it alone until it is done, then ask again from the first page.
-- Seen without a scan too, as it may start first.
for _, name in ipairs({ "SearchForItemKeys", "SendBrowseQuery", "SearchForFavorites", "ReplicateItems" }) do
  hooksecurefunc(C_AuctionHouse, name, function()
    if asking then return end
    if C.Scanning() and not waiting() then note() end -- the wait is no work
    other = { at = time(), late = scan and scan.sent }
    if scan then scan.sent, scan.more = nil, nil end
  end)
end
hooksecurefunc(C_AuctionHouse, "RequestMoreBrowseResults", function() if other then other.at, other.full = time(), nil end end)
ns.On("REPLICATE_ITEM_LIST_UPDATE", function() if other then other.at, other.full = time(), true end end)
ns.On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", C.ScanOn)
-- Refused: asked again on the next look.
ns.On("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED AUCTION_HOUSE_BROWSE_FAILURE", function() if scan and scan.sent then scan.sent = 0 end end)
-- "new" until prices and the plan are looked at, then "planning" until the plan is made.
ns.On("AUCTION_HOUSE_CLOSED", function() -- this ends a scan
  if scan then note("closed") end
  C.waiting, scan, C.arrived, other = nil, nil, nil, nil
  ns.Refresh()
end)
