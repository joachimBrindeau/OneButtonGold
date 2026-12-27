-- Looks up current Auction House listings.
local _, ns = ...
local A = {}
ns.Auction = A -- shared by the Auction files

-- A.live: current lookup: { id, key, phase, sent }, then its answer: { tiers, commodity }. Nil during a purchase or a post
-- A.checkingSince: when we started to wait for the price of a product or of goods to post
local looking -- what we wait for: each lookup has a wait of its own
local blocked -- the item of a lookup that could not be asked yet: the game says when it can

-- True when A.live.tiers has the listings of this item. Otherwise ask if the game is ready.
function A.Lookup(phase, id)
  if looking ~= phase .. id then looking, A.checkingSince = phase .. id, nil end
  local lasts = A.live and A.live.tiers and 30 or ns.ANSWER / 2 -- a request that got lost is asked once more
  local asked = A.live and A.live.id == id and A.live.phase == phase and time() - A.live.sent < lasts
  if asked then return A.live.tiers ~= nil end
  local key = C_AuctionHouse.MakeItemKey(id)
  local info = C_AuctionHouse.IsThrottledMessageSystemReady() and C_AuctionHouse.GetItemKeyInfo(key)
  blocked = not info and id or nil
  if not info then return end
  A.live = { id = id, key = key, phase = phase, sent = time() }
  -- Gear is listed by item level, and only this search finds all of them. Blizzard's sell window does the same.
  -- Not for what is sold in bulk, such as throwing weapons.
  local search = info.isEquipment and not info.isCommodity and C_AuctionHouse.SendSellSearchQuery or C_AuctionHouse.SendSearchQuery
  -- What is sold one by one has no unit price to sort by. Blizzard and Auctionator sort it by buyout.
  local order = Enum.AuctionHouseSortOrder
  search(key, { { sortOrder = info.isCommodity and order.Price or order.Buyout, reverseSort = false } }, false)
end

-- False while an answer may still come. True when it is there, or has taken too long: nothing may block the rest.
function A.Settled(ready, started)
  if not started then A.checkingSince = A.checkingSince or time() end
  if not ready and time() - (started or A.checkingSince) < ns.ANSWER then return false end
  if not started then A.checkingSince = nil end
  return true
end

function A.CheckingStep(phase, id, about, progress)
  return ns.Step(phase, "Checking " .. ns.Name(id) .. (progress or "") .. "...", nil, about)
end

-- The part of the listings that is too small to matter: so few sell out soon.
A.FEW = 0.05

-- The lowest listing worth matching. A few units below our cost do not count.
-- Nil when that would lose money, with the price we would have to match. Else also the cheapest, nil without listings.
function A.MatchPrice(line, qty, tiers)
  local floor, below, listed, lowest, cheapest = ns.Planner.Floor(line), 0, 0, nil, nil
  for _, t in ipairs(tiers) do
    listed = listed + t.qty
    if t.qty > 0 then cheapest = cheapest or t.price end
    if t.price < floor then below = below + t.qty else lowest = math.min(lowest or math.huge, math.max(floor, t.price - (t.under or 0))) end
  end
  if below >= A.FEW * math.max(qty, listed) then return nil, cheapest end
  -- Do not follow a lone absurd listing.
  local unit = math.min(lowest or line.usual, math.ceil(line.usual * 1.5))
  if unit >= floor then return unit, cheapest end
  return nil, unit
end

---------------------------------------------------------------- events

-- Asked again on the next look, not here: that could be dropped too, without end.
ns.On("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", function() if A.live and not A.live.tiers then A.live = nil end end)

-- The first answer can be empty although there are listings: then ask once more, or we would price without a comparison.
local repeated -- the item we asked for twice
local function results(has, full, quantity)
  if has and (full or quantity > 0) or repeated == A.live.id then
    repeated = nil
    A.live.tiers = nil
    return {}
  end
  repeated, A.live = A.live.id, nil
  ns.Refresh()
end

-- Not during a scan, which brings these events by the thousand.
local function unblocked(id)
  if not blocked or id and id ~= blocked or ns.Core.Scanning() then return end
  blocked = nil
  ns.Refresh()
end
ns.On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function() unblocked() end)
ns.On("ITEM_KEY_ITEM_INFO_RECEIVED", unblocked)

ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(id)
  if not A.live or A.live.id ~= id then return end
  local tiers = results(C_AuctionHouse.HasSearchResults(C_AuctionHouse.MakeItemKey(id)), C_AuctionHouse.HasFullCommoditySearchResults(id),
    C_AuctionHouse.GetCommoditySearchResultsQuantity(id))
  if not tiers then return end
  for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(id) do
    local r = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
    if not r then return ns.Refresh() end
    tiers[i] = { price = r.unitPrice, qty = r.quantity - (r.numOwnerItems or 0) }
  end
  A.live.tiers, A.live.commodity = tiers, true
  ns.Refresh()
end)

ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(key)
  if not A.live or not AuctionHouseUtil.CompareItemKeys(A.live.key, key) then return end
  local tiers = results(C_AuctionHouse.HasSearchResults(key), C_AuctionHouse.HasFullItemSearchResults(key),
    C_AuctionHouse.GetItemSearchResultsQuantity(key))
  if not tiers then return end
  for i = 1, C_AuctionHouse.GetNumItemSearchResults(key) do
    local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
    if not r then return ns.Refresh() end
    if r.buyoutAmount then -- not when it only takes bids
      -- under: bulk goods sell newest first at the same price, but these may not. So ask 1 copper less than others.
      tiers[#tiers + 1] = { price = r.buyoutAmount, qty = r.containsOwnerItem and 0 or r.quantity, under = r.containsOwnerItem and 0 or 1 }
    end
  end
  table.sort(tiers, function(a, b) return a.price < b.price end)
  A.live.tiers = tiers
  ns.Refresh()
end)
