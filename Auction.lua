-- The Auction House: looks up prices, posts goods, buys materials. This file spends and lists real gold and goods.
local _, ns = ...
local A = {}
ns.Auction = A

local ANSWER = 10 -- seconds the server gets to answer a purchase or a post
local live -- current lookup: { id, phase, sent }, then its answer: { tiers, commodity }. Nil during a purchase or a post
local purchase -- commodity purchase waiting for an answer or a confirmation: { id, qty, limit, sent, total, confirmed }
local unanswered = 0 -- quotes and payments the server still has to answer. Its answers do not say which one they are for
local posting -- when we last asked to post, until the goods leave the bags

-- The plan changed: drop a quote nobody confirmed. A confirmed purchase is already paid for.
function A.Reset()
  live = nil
  if purchase and not purchase.confirmed then
    C_AuctionHouse.CancelCommoditiesPurchase()
    purchase = nil
  end
end

---------------------------------------------------------------- lookup

-- Nil when live.tiers has the listings of this item, otherwise the step to show until it does.
local function lookup(phase, key)
  local id = key.itemID
  local asked = live and live.id == id and live.phase == phase and time() - live.sent < 30
  if asked and live.tiers then return end
  -- When throttled, or while the item is being loaded, the ticker retries.
  if not asked and C_AuctionHouse.IsThrottledMessageSystemReady() and C_AuctionHouse.GetItemKeyInfo(key) then
    live = { id = id, phase = phase, sent = time() }
    C_AuctionHouse.SendSearchQuery(key, { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }, false)
  end
  return { phase = phase, text = "Checking " .. ns.Name(id) .. "...", wait = true }
end

---------------------------------------------------------------- posting

local function findInBags(id)
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == id and not info.isBound and not info.isLocked then
        return ItemLocation:CreateFromBagAndSlot(bag, slot)
      end
    end
  end
end

local function post(line, loc, qty, unit)
  live, posting = nil, time()
  ns.Watch(line.output, function(change)
    if change >= 0 then return end
    posting = nil
    -- By item, not by line: a new plan may have replaced the line meanwhile.
    for _, l in ipairs(ns.Lines()) do
      if l.output == line.output then l.toPost = math.max(0, l.toPost + change) end
    end
  end)
  if C_AuctionHouse.GetItemCommodityStatus(loc) == Enum.ItemCommodityStatus.Commodity then
    if C_AuctionHouse.PostCommodity(loc, 2, qty, unit) then
      AuctionHouseFrame.CommoditiesSellFrame:CachePendingPost(loc, 2, qty, unit)
    end
  elseif C_AuctionHouse.PostItem(loc, 2, qty, nil, unit) then
    AuctionHouseFrame.ItemSellFrame:CachePendingPost(loc, 2, qty, nil, unit)
  end
end

-- The lowest listing worth matching. A few units below our cost sell out soon, so they do not count.
-- Nil when too many are listed below it.
local function matchPrice(line)
  local floor, below, listed, lowest = ns.Planner.Floor(line), 0, 0, nil
  for _, t in ipairs(live.tiers) do
    listed = listed + t.qty
    if t.price < floor then below = below + t.qty else lowest = lowest or t.price end
  end
  if below >= 0.05 * math.max(line.toPost, listed) then return end
  -- Do not follow a lone absurd listing.
  local unit = math.min(lowest or line.usual, math.ceil(line.usual * 1.5))
  if unit >= floor then return unit end
end

local function postStep()
  if posting and time() - posting < ANSWER then return { phase = "post", text = "Posting...", wait = true } end
  for _, line in ipairs(ns.Lines()) do
    local loc = line.toPost > 0 and not line.held and findInBags(line.output)
    local qty = loc and math.min(line.toPost, C_AuctionHouse.GetAvailablePostCount(loc)) or 0
    if qty > 0 then
      local checking = lookup("post", C_AuctionHouse.GetItemKeyFromItem(loc))
      if checking then return checking end
      local unit = matchPrice(line)
      if unit then
        return { phase = "post", text = ("Post %d %s at %s"):format(qty, ns.Name(line.output), ns.Money(unit)),
          run = function() post(line, loc, qty, unit) end }
      end
      line.held = true
      ns.Say(("Holding %s: it now lists below what it cost you."):format(ns.Name(line.output)))
    end
  end
end

---------------------------------------------------------------- buying

local function purchaseStep()
  if purchase.confirmed then
    return { phase = "buy", text = ("Buying %d %s..."):format(purchase.qty, ns.Name(purchase.id)), wait = true }
  end
  if not purchase.total then return { phase = "buy", text = "Getting final price...", wait = true } end
  return { phase = "buy", text = ("Confirm %d %s, %s"):format(purchase.qty, ns.Name(purchase.id), ns.Money(purchase.total)),
    run = function() C_AuctionHouse.ConfirmCommoditiesPurchase(purchase.id, purchase.qty) end }
end

-- These run after every purchase: ours, and those made by hand in another window.
hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function()
  unanswered = unanswered + 1
  if purchase and not purchase.confirmed then purchase = nil end -- the server keeps only the newest quote
end)
hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(id, qty)
  if not ns.char then return end
  unanswered = unanswered + 1
  purchase = { id = id, qty = qty, sent = time(), confirmed = true }
  ns.char.boughtAt = time()
  ns.Await(id, qty) -- now, because the answer can be lost when the Auction House closes
  ns.Refresh()
end)

local function buyStep()
  local P = ns.Planner
  for _, s in ipairs(P.Shortages(ns.Lines(), ns.Incoming)) do
    if s.source == "ah" then
      local checking = lookup("buy", C_AuctionHouse.MakeItemKey(s.id))
      if checking then return checking end
      local limit, qty, total = math.floor(s.unit * P.SLIPPAGE), 0, 0
      for _, tier in ipairs(live.commodity and live.tiers or {}) do
        if tier.price > limit or qty >= s.qty then break end
        local take = math.min(tier.qty, s.qty - qty)
        qty, total = qty + take, total + take * tier.price
      end
      if qty == 0 then
        if not live.commodity then ns.db.single[s.id] = true end
        ns.Say(ns.Name(s.id) .. (live.commodity and " is no longer cheap enough, so I shrank the plan."
          or " is sold one by one, which I cannot buy, so I shrank the plan."))
        P.Shrink(ns.Lines(), s.id, ns.Incoming(s.id))
        return buyStep()
      end
      if total > GetMoney() then return { phase = "buy", text = "Not enough gold for " .. ns.Name(s.id), wait = true } end
      -- A late answer would be taken for the price of this purchase.
      if unanswered > 0 then return { phase = "buy", text = "No answer yet. Reopen the Auction House to buy", wait = true } end
      return { phase = "buy", text = ("Buy %d %s, %s"):format(qty, ns.Name(s.id), ns.Money(total)), run = function()
        C_AuctionHouse.StartCommoditiesPurchase(s.id, qty)
        live, purchase = nil, { id = s.id, qty = qty, limit = limit * qty, sent = time() }
      end }
    end
  end
end

function A.Step()
  -- No answer: a quote is asked again, a confirmed purchase stays awaited by mail.
  if purchase and (purchase.confirmed or not purchase.total) and time() - purchase.sent >= ANSWER then
    A.Reset()
    purchase = nil
  end
  if purchase then return purchaseStep() end
  return postStep() or buyStep()
end

---------------------------------------------------------------- events

ns.On("AUCTION_HOUSE_SHOW", function()
  live, purchase, posting, unanswered = nil, nil, nil, 0
  for _, l in ipairs(ns.Lines()) do l.held = nil end
  ns.Opened("ah", AuctionHouseFrame)
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
  live, purchase, posting, unanswered = nil, nil, nil, 0
  ns.Closed("ah")
end)

ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(id)
  if not live or live.id ~= id then return end
  live.tiers = {}
  for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(id) do
    local r = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
    live.tiers[i] = { price = r.unitPrice, qty = r.quantity - (r.numOwnerItems or 0) }
  end
  live.commodity = true
  ns.Refresh()
end)

ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(key)
  if not live or live.id ~= key.itemID then return end
  live.tiers = {}
  for i = 1, C_AuctionHouse.GetNumItemSearchResults(key) do
    local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
    if r.buyoutAmount then -- not when it only takes bids
      live.tiers[#live.tiers + 1] = { price = r.buyoutAmount, qty = r.containsOwnerItem and 0 or r.quantity }
    end
  end
  table.sort(live.tiers, function(a, b) return a.price < b.price end)
  ns.Refresh()
end)

local function answered() unanswered = math.max(0, unanswered - 1) end

ns.On("COMMODITY_PRICE_UPDATED", function(_, total)
  answered()
  if not purchase or purchase.confirmed then return ns.Refresh() end
  if total > purchase.limit then
    A.Reset()
    ns.Say("The price just went up, so I cancelled that purchase.")
  else
    purchase.total = total
  end
  ns.Refresh()
end)

local function purchaseFailed()
  answered()
  if not purchase then return ns.Refresh() end
  -- When it may be about another purchase, keep waiting: that is better than buying twice.
  if purchase.confirmed and unanswered == 0 then ns.Await(purchase.id, -purchase.qty) end
  purchase = nil
  ns.Say("That purchase did not go through. Checking the price again.")
  ns.Refresh()
end
ns.On("COMMODITY_PRICE_UNAVAILABLE", purchaseFailed)
ns.On("COMMODITY_PURCHASE_FAILED", purchaseFailed)

ns.On("COMMODITY_PURCHASE_SUCCEEDED", function()
  answered()
  if not purchase or not purchase.confirmed then return ns.Refresh() end
  purchase = nil
  ns.Refresh()
end)

-- Items sold one by one, only ever bought by hand. A bid is not a purchase, so wait until it completes.
local buyouts = {} -- auction -> item
hooksecurefunc(C_AuctionHouse, "PlaceBid", function(auction)
  local info = C_AuctionHouse.GetAuctionInfoByID(auction) -- nil when already sold
  buyouts[auction] = info and info.itemKey.itemID
end)
ns.On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auction)
  local id = buyouts[auction]
  if not id then return end
  buyouts[auction], ns.char.boughtAt = nil, time()
  ns.Await(id, 1)
  ns.Refresh()
end)

-- Lookups can be throttled or lost: try again while the Auction House is open.
C_Timer.NewTicker(1, function() if ns.at.ah and not (live and live.tiers) then ns.Refresh() end end)
