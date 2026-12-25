-- The Auction House: looks up prices, posts goods, buys materials. This file spends and lists real gold and goods.
local _, ns = ...
local A = {}
ns.Auction = A

local ANSWER = 10 -- seconds the server gets to answer a purchase or a post
local live -- current lookup: { id, mode, sent, ready, tiers, commodity }
local purchase -- commodity purchase waiting for a price or a confirmation: { id, qty, limit, sent, total, confirmed }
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

local function lookup(id, mode, key)
  if live and live.id == id and live.mode == mode and time() - live.sent < 30 then return live.ready end
  if not C_AuctionHouse.IsThrottledMessageSystemReady() then return false end
  key = key or C_AuctionHouse.MakeItemKey(id)
  if not C_AuctionHouse.GetItemKeyInfo(key) then return false end -- being loaded, the ticker retries
  live = { id = id, mode = mode, sent = time() }
  C_AuctionHouse.SendSearchQuery(key, { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }, false)
  return false
end

local function checking(phase, id)
  return { phase = phase, text = "Checking " .. ns.Name(id) .. "...", wait = true }
end

---------------------------------------------------------------- posting

local function findInBags(id)
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5 do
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
  if below > 0 and below >= 0.05 * math.max(line.toPost, listed) then return end
  -- Do not follow a lone absurd listing.
  local unit = math.min(lowest or line.usual, math.ceil(line.usual * 1.5))
  return unit >= floor and unit or nil
end

local function postStep()
  if posting and time() - posting < ANSWER then return { phase = "post", text = "Posting...", wait = true } end
  for _, line in ipairs(ns.Lines()) do
    local loc = line.toPost > 0 and not line.held and findInBags(line.output)
    if loc then
      if not lookup(line.output, "post", C_AuctionHouse.GetItemKeyFromItem(loc)) then return checking("post", line.output) end
      local unit = matchPrice(line)
      if not unit then
        line.held = true
        ns.Say(("Holding %s: it now lists below what it cost you."):format(ns.Name(line.output)))
      else
        local qty = math.min(line.toPost, C_AuctionHouse.GetAvailablePostCount(loc) or 0)
        if qty > 0 then
          return { phase = "post", text = ("Post %d %s at %s"):format(qty, ns.Name(line.output), ns.Money(unit)),
            run = function() post(line, loc, qty, unit) end }
        end
      end
    end
  end
end

---------------------------------------------------------------- buying

local function purchaseStep()
  if not purchase.total then return { phase = "buy", text = "Getting final price...", wait = true } end
  return { phase = "buy", text = ("Confirm %d %s, %s"):format(purchase.qty, ns.Name(purchase.id), ns.Money(purchase.total)),
    wait = purchase.confirmed, run = function()
      purchase.confirmed, purchase.sent, ns.char.boughtAt = true, time(), time()
      ns.Await(purchase.id, purchase.qty) -- now, because the answer can be lost when the Auction House closes
      C_AuctionHouse.ConfirmCommoditiesPurchase(purchase.id, purchase.qty)
    end }
end

local function buyStep()
  local P = ns.Planner
  for _, s in ipairs(P.Shortages(ns.Lines(), ns.Incoming)) do
    if s.source == "ah" then
      if not lookup(s.id, "buy") then return checking("buy", s.id) end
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
      return { phase = "buy", text = ("Buy %d %s, %s"):format(qty, ns.Name(s.id), ns.Money(total)), run = function()
        live, purchase = nil, { id = s.id, qty = qty, limit = limit * qty, sent = time() }
        C_AuctionHouse.StartCommoditiesPurchase(s.id, qty)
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
  live, purchase, posting = nil, nil, nil
  for _, l in ipairs(ns.Lines()) do l.held = nil end
  ns.Opened("ah", AuctionHouseFrame)
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
  live, purchase, posting = nil, nil, nil
  ns.Closed("ah")
end)

ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(id)
  if not live or live.id ~= id then return end
  live.tiers = {}
  for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(id) do
    local r = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
    if r then live.tiers[#live.tiers + 1] = { price = r.unitPrice, qty = r.quantity - (r.numOwnerItems or 0) } end
  end
  live.commodity, live.ready = true, true
  ns.Refresh()
end)

ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(key)
  if not live or live.id ~= key.itemID then return end
  live.tiers = {}
  for i = 1, C_AuctionHouse.GetNumItemSearchResults(key) do
    local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
    if r and r.buyoutAmount then
      live.tiers[#live.tiers + 1] = { price = r.buyoutAmount, qty = r.containsOwnerItem and 0 or r.quantity or 1 }
    end
  end
  table.sort(live.tiers, function(a, b) return a.price < b.price end)
  live.ready = true
  ns.Refresh()
end)

ns.On("COMMODITY_PRICE_UPDATED", function(_, total)
  if not purchase or purchase.confirmed then return end
  if total > purchase.limit then
    C_AuctionHouse.CancelCommoditiesPurchase()
    ns.Say("The price just went up, so I cancelled that purchase.")
    purchase, live = nil, nil
  else
    purchase.total = total
  end
  ns.Refresh()
end)

local function purchaseFailed()
  if not purchase then return end
  if purchase.confirmed then ns.Await(purchase.id, -purchase.qty) end
  purchase, live = nil, nil
  ns.Say("That purchase did not go through. Checking the price again.")
  ns.Refresh()
end
ns.On("COMMODITY_PRICE_UNAVAILABLE", purchaseFailed)
ns.On("COMMODITY_PURCHASE_FAILED", purchaseFailed)

ns.On("COMMODITY_PURCHASE_SUCCEEDED", function()
  if not purchase or not purchase.confirmed then return end
  purchase, live = nil, nil
  ns.Refresh()
end)

-- Lookups can be throttled or lost: try again while the Auction House is open.
C_Timer.NewTicker(1, function() if ns.at.ah and not (live and live.ready) then ns.Refresh() end end)
