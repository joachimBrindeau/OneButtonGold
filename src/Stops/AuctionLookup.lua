-- Looks up current Auction House listings.
local _, ns = ...
local A = {}
ns.Auction = A -- shared by the Auction files

-- A.live: current lookup: { id, key, phase, sent }, then its answer: { tiers, commodity }. Nil during a purchase or a post
-- A.checkingSince: when we started to wait for the price of a product or of goods to post
local looking -- what we wait for: each lookup has a wait of its own
local blocked -- the item of a lookup that could not be asked yet: the game says when it can
local others = {} -- lookups of other items, by ID: asked ahead, or answered and still good
local early, more = {}, false -- items asked ahead in this visit, and whether the button waits for the game to be ready

-- False once an answer is too old, or a request got lost.
local function fresh(l) return l and time() - l.sent < (l.tiers and 30 or ns.ANSWER / 2) end

-- Asks for the listings of an item. Nil when the game is not ready.
local function ask(phase, id)
  local key = C_AuctionHouse.MakeItemKey(id)
  local info = C_AuctionHouse.IsThrottledMessageSystemReady() and C_AuctionHouse.GetItemKeyInfo(key)
  if not info then return end
  -- Gear is listed by item level, and only this search finds all of them. Blizzard's sell window does the same.
  -- Not for what is sold in bulk, such as throwing weapons.
  local search = info.isEquipment and not info.isCommodity and C_AuctionHouse.SendSellSearchQuery or C_AuctionHouse.SendSearchQuery
  -- What is sold one by one has no unit price to sort by. Blizzard and Auctionator sort it by buyout.
  local order = Enum.AuctionHouseSortOrder
  search(key, { { sortOrder = info.isCommodity and order.Price or order.Buyout, reverseSort = false } }, false)
  return { id = id, key = key, phase = phase, sent = time() }
end

-- True when A.live.tiers has the listings of this item. Otherwise ask if the game is ready.
function A.Lookup(phase, id)
  if looking ~= phase .. id then looking, A.checkingSince = phase .. id, nil end
  if not A.live or A.live.id ~= id then
    if A.live then others[A.live.id] = A.live end
    A.live, others[id] = others[id], nil
  end
  if A.live and A.live.phase ~= phase then A.live = nil end -- a price for posting is not reused for buying
  if fresh(A.live) then blocked = nil return A.live.tiers ~= nil end
  if A.live and A.live.tiers then A.live = nil end -- too old. A late answer to a lost request still counts
  local asked = ask(phase, id)
  blocked = not asked and id or nil
  A.live = asked or A.live
end

-- Asks for prices we need soon, as fast as the game allows, so that they are there when it is their turn.
-- Once per visit for each item: the player may stay away from the button for long.
function A.Ahead(phase, ids)
  if blocked then return end -- what we need now goes first
  for _, id in ipairs(ids) do
    if not early[id] and not fresh(others[id]) and not (A.live and A.live.id == id) then
      local asked = ask(phase, id)
      if not asked then return end
      early[id], others[id] = true, asked
    end
  end
end
-- A click while the game is still busy with a lookup could get lost: the button waits for it.
function A.WhenReady(step)
  more = step and step.run and not C_AuctionHouse.IsThrottledMessageSystemReady() or false
  if more then step.run = nil end
  return step
end
function A.Waits() return more end
-- id: only the prices of this item, as we just bought some.
function A.ForgetPrices(id)
  if id then others[id] = nil else others, early, more, blocked = {}, {}, false, nil end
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
ns.On("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", function()
  if A.live and not A.live.tiers then A.live = nil end
  for id, l in pairs(others) do if not l.tiers then others[id] = nil end end -- the game does not say which one
end)

-- The first answer can be empty although there are listings: then ask once more, or we would price without a comparison.
local repeated = {} -- the items we asked for twice
local function results(l, has, full, quantity)
  if has and (full or quantity > 0) or repeated[l.id] then
    repeated[l.id], l.tiers = nil, nil
    return {}
  end
  repeated[l.id], others[l.id] = true, nil
  if l == A.live then A.live = nil end
  ns.Refresh()
end
local function lookupOf(id) return A.live and A.live.id == id and A.live or others[id] end

-- Not during a scan, which brings these events by the thousand.
local function unblocked(id)
  if not blocked or id and id ~= blocked or ns.Core.Scanning() then return end
  blocked = nil
  ns.Refresh()
end
ns.On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
  if more and not blocked and ns.at.ah and not ns.Core.Scanning() then
    more = false
    if ns.UI then ns.UI.ShowStep() end
  end
  unblocked()
end)
ns.On("ITEM_KEY_ITEM_INFO_RECEIVED", unblocked)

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
      tiers[#tiers + 1] = { price = r.buyoutAmount, qty = r.containsOwnerItem and 0 or r.quantity, under = r.containsOwnerItem and 0 or 1 }
    end
  end
  table.sort(tiers, function(a, b) return a.price < b.price end)
  l.tiers = tiers
  ns.Refresh()
end)
