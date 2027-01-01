-- Looks up current Auction House listings.
local _, ns = ...
local A = {}
ns.Auction = A -- shared by the Auction files

local live -- current lookup: { id, key, phase, sent, since }, then its answer: { tiers, commodity }
local checkingSince -- when we started to wait for the current price
local looking -- what we wait for: each lookup has a wait of its own
local blocked -- the item of a lookup that could not be asked yet: the game says when it can
local repeated = {} -- the items we asked for twice, as their first answer was empty
local others = {} -- lookups of other items, by ID: asked ahead, or answered and still good
local early, more = {}, false -- items asked ahead in this visit, and whether the button waits for the game to be ready
local queued -- more to ask ahead, once the game is ready

local FRESH = 30 -- seconds that live listings count as those of now
-- False once an answer is too old, or a request got lost.
local function fresh(l) return l and not l.dropped and ns.Recent(l.sent, l.tiers and FRESH or ns.ANSWER / 2) end

-- Asks for the listings of an item. Nil when the game is not ready. lost: the request before, when it got no answer.
local function ask(phase, id, lost)
  local key = C_AuctionHouse.MakeItemKey(id)
  local info = C_AuctionHouse.IsThrottledMessageSystemReady() and C_AuctionHouse.GetItemKeyInfo(key)
  if not info then return end
  -- Gear is listed by item level, and only this search finds all of them. Blizzard's sell window does the same.
  -- Not for what is sold in bulk, such as throwing weapons.
  local gear = info.isEquipment and not info.isCommodity
  if gear then key = AuctionHouseUtil.ConvertItemSellItemKey(key) end -- without an item level, or the game may not answer
  local search = gear and C_AuctionHouse.SendSellSearchQuery or C_AuctionHouse.SendSearchQuery
  -- What is sold one by one has no unit price to sort by. Blizzard and Auctionator sort it by buyout.
  local order = Enum.AuctionHouseSortOrder
  search(key, { { sortOrder = info.isCommodity and order.Price or order.Buyout, reverseSort = false } }, false)
  return { id = id, key = key, phase = phase, sent = time(), since = lost and (lost.since or lost.sent) }
end

local function lookupOf(id) return live and live.id == id and live or others[id] end
-- The tiers when A.Lookup would have the answer at once, without changing the current lookup.
function A.Known(phase, id)
  local l = lookupOf(id)
  return l and l.phase == phase and fresh(l) and l.tiers or nil
end

-- Take the post's quote out of circulation until its goods leave the bags.
function A.TakePostPrice(id)
  local l = lookupOf(id)
  if not (l and l.phase == "post" and l.tiers) then return end
  A.ForgetPrices(id)
  return function()
    if not lookupOf(id) then others[id] = l end
  end
end

-- The current listings and whether they are for a commodity. If not ready, ask and return no listings.
function A.Lookup(phase, id)
  if looking ~= phase .. id then looking, checkingSince = phase .. id, nil end
  if not live or live.id ~= id then
    if live then others[live.id] = live end
    live, others[id] = others[id], nil
  end
  if live and live.phase ~= phase then live = nil end -- a price for posting is not reused for buying
  -- Asked ahead twice without an answer: that wait counts, or each item would add its own.
  if live and not live.tiers and live.since then checkingSince = checkingSince or live.since end
  if fresh(live) then blocked = nil return live.tiers, live.commodity end
  if live and live.tiers then live, checkingSince = nil, nil end -- too old: a new wait. A late answer to a lost request still counts
  local asked = ask(phase, id)
  blocked = not asked and id or nil
  live = asked or live
end

function A.HasListings() return live and live.tiers ~= nil end
-- Starting or dropping an order gives up the focused lookup, not the wait or prices of other items.
function A.DropLookup() live = nil end
-- A replan keeps waiting for an outstanding buying lookup. A scan restarts the wait regardless.
function A.ResetPriceWait(keepBuying)
  if not (keepBuying and live and live.phase == "ah" and not live.tiers) then checkingSince = nil end
end

-- Asks for prices we need soon, as fast as the game allows, so that they are there when it is their turn.
-- Once per visit for each item, and once more when it got lost: the player may stay away from the button for long.
function A.Ahead(phase, ids)
  if blocked and not C_AuctionHouse.IsThrottledMessageSystemReady() then return end
  for _, id in ipairs(ids) do
    local l = others[id]
    local lost = l and l.phase == phase and not l.tiers and (l.dropped or not l.since) and l
    if (lost or not early[id]) and not fresh(l) and not (live and live.id == id) then
      local asked = ask(phase, id, lost)
      if asked then early[id], others[id] = true, asked else queued = true end -- one that still loads does not hold up the rest
    end
  end
end
-- Posts and cancels go in runs: first the prices of all, then one click each. Between those clicks the game must stay
-- free for the next one, so nothing is asked that can wait. Not for long, as the player may stop halfway.
local offered -- whether the button has something to click, now or as soon as the game is ready
local clicked -- when the last click of a run was, while more follow
function A.Clicked(remaining) clicked, offered = remaining > 1 and time() or nil, nil end
function A.InRun() return ns.Recent(clicked) end
-- The prices of the rest got too old: they may be asked ahead once more, together.
function A.AskAgain(ids)
  clicked = nil
  for _, id in ipairs(ids) do
    early[id] = nil
    if live and live.id == id and not fresh(live) then others[id], live = live, nil end -- A.Ahead leaves the current lookup alone
  end
end
function A.Offer(step) offered = step ~= nil and step.run ~= nil return step end
-- A click goes before what can wait.
function A.Offers() return offered end
-- A click while the game is still busy with a lookup could get lost: the button waits for it.
function A.WhenReady(step)
  A.Offer(step)
  more = step and step.run and not C_AuctionHouse.IsThrottledMessageSystemReady() or false
  if more then step.run, step.waits, step.busy = nil, true, true end
  return step
end
function A.Waits() return more end
-- True while the throttle holds up what comes next: a click, a price, the scan or the count of a new visit.
function A.HeldUp()
  if C_AuctionHouse.IsThrottledMessageSystemReady() then return false end
  if ns.Core.Scanning() then return ns.Core.MustAsk() end
  return more or blocked ~= nil or ns.Core.arrived == "new" and A.MustCount()
end
-- Several of the same: which one this is, first, as a long text is cut at its end.
function A.InTurn(done, remaining, text)
  return done + remaining > 1 and ("%d of %d: %s"):format(done + 1, done + remaining, text) or text
end
-- id: only the prices of this item, as we just bought some.
function A.ForgetPrices(id)
  if id then
    others[id] = nil
    if live and live.id == id then live, checkingSince = nil, nil end
  else
    live, clicked = nil, nil
    others, early, repeated, more, blocked, queued, offered = {}, {}, {}, false, nil, nil, nil
  end
end

-- False while an answer may still come. True when it is there, or has taken too long: nothing may block the rest.
function A.Settled(tiers)
  checkingSince = checkingSince or time()
  if not tiers and ns.Recent(checkingSince) then return false end
  checkingSince = nil
  return true
end

-- The button stays calm: which item it is goes in the tooltip.
-- at, all: which of how many this is, told when there are several.
function A.CheckingStep(phase, id, about, at, all)
  return ns.Waiting(phase, "Checking prices" .. ((all or 1) > 1 and (" (%d of %d)"):format(at, all) or "") .. "...", ns.Name(id) .. ": " .. about)
end

---------------------------------------------------------------- events

-- Asked again on the next look, not here: that could be dropped too, without end.
ns.On("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", function()
  if live and not live.tiers then live.dropped = true end
  for _, l in pairs(others) do if not l.tiers then l.dropped = true end end -- the game does not say which one
end)

-- The first answer can be empty although there are listings: then ask once more, or we would price without a comparison.
local function results(l, has, full, quantity)
  if has and (full or quantity > 0) or repeated[l.id] then
    repeated[l.id], l.tiers, l.dropped = nil, nil, nil
    return {}
  end
  repeated[l.id], others[l.id] = true, nil
  if l == live then live = nil end
  ns.Refresh()
end

-- Not during a scan, which brings these events by the thousand.
local function unblocked(id)
  if ns.Core.Scanning() or not (queued or blocked and (not id or id == blocked)) then return end
  if not id or id == blocked then blocked = nil end
  queued = nil
  ns.Refresh()
end
ns.On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
  if more and not blocked and ns.at.ah and not ns.Core.Scanning() then
    more = false
    ns.RefreshStep()
  end
  unblocked()
end)
ns.On("ITEM_KEY_ITEM_INFO_RECEIVED", unblocked)
-- Any request can make the game busy after the button was drawn, and a click would be lost. On the next frame, as our own
-- lookups are sent while the button is being drawn.
local redraw = ns.Once(function() ns.RefreshStep() end)
ns.On("AUCTION_HOUSE_THROTTLED_MESSAGE_SENT", function()
  if ns.at.ah and not ns.Core.Scanning() then redraw() end
end)

ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(id)
  local l = lookupOf(id)
  if not l then return end
  local tiers = results(l, C_AuctionHouse.HasSearchResults(C_AuctionHouse.MakeItemKey(id)), C_AuctionHouse.HasFullCommoditySearchResults(id),
    C_AuctionHouse.GetCommoditySearchResultsQuantity(id))
  if not tiers then return end
  for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(id) do
    local r = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
    if not r then return ns.Refresh() end
    tiers[i] = { price = r.unitPrice, qty = r.quantity - (r.numOwnerItems or 0) }
  end
  l.tiers, l.commodity = tiers, true
  ns.Refresh()
end)

ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(key)
  local l = lookupOf(key.itemID)
  if not l or not AuctionHouseUtil.CompareItemKeys(l.key, key) then return end
  local tiers = results(l, C_AuctionHouse.HasSearchResults(key), C_AuctionHouse.HasFullItemSearchResults(key),
    C_AuctionHouse.GetItemSearchResultsQuantity(key))
  if not tiers then return end
  for i = 1, C_AuctionHouse.GetNumItemSearchResults(key) do
    local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
    if not r then return ns.Refresh() end
    if r.buyoutAmount then -- not when it only takes bids
      -- under: bulk goods sell newest first at the same price, but these may not. So ask 1 copper less than others.
      tiers[#tiers + 1] = { auction = r.auctionID, price = r.buyoutAmount, qty = r.containsOwnerItem and 0 or r.quantity, under = r.containsOwnerItem and 0 or 1 }
    end
  end
  table.sort(tiers, function(a, b) return a.price < b.price end)
  l.tiers = tiers
  ns.Refresh()
end)
