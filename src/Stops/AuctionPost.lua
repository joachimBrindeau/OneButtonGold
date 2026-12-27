-- The Auction House, second part: posts goods, and counts our running auctions. This file lists real goods.
local _, ns = ...
local A = ns.Auction

local silent = {} -- goods to post whose price did not come in time
local posting -- when we last asked to post and its button text, until the goods leave the bags
local recount -- our running auctions must be counted again: "ask" for them, then "read" the answer
function A.Recount() recount = "ask" end
function A.ForgetPosts() posting, silent = nil, {} end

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
  local answer = A.live and A.live.tiers and A.live
  A.live = nil
  local id = line.output
  posting = { sent = time(), text = ("Posting %d %s..."):format(qty, ns.Name(id)) }
  local cost, gain = line.unitCost, line.price and ns.Planner.Net(line.price) - line.unitCost -- crafting more can change them before these goods leave the bags
  ns.Watch(id, function(change)
    if change >= 0 then return end
    posting = nil
    A.live = A.live or answer -- the next auction of these goods needs no new lookup
    A.Recount()
    -- Now, because the Auction House can close before our auctions are counted again.
    ns.char.listed[id] = (ns.char.listed[id] or 0) - change
    -- By item, not by line: a new plan may have replaced the line meanwhile.
    local l = ns.Line(id)
    if l then l.toPost = math.max(0, l.toPost + change) end
    ns.Mail.Posted(id, -change, cost, gain)
    ns.Log("posted", { id = id, qty = -change, unit = unit })
  end)
  local deposit -- asked after posting, so it can never stop a post
  if C_AuctionHouse.GetItemCommodityStatus(loc) == Enum.ItemCommodityStatus.Commodity then
    if C_AuctionHouse.PostCommodity(loc, 2, qty, unit) then
      AuctionHouseFrame.CommoditiesSellFrame:CachePendingPost(loc, 2, qty, unit)
    end
    deposit = C_AuctionHouse.CalculateCommodityDeposit(id, 2, qty)
  else
    if C_AuctionHouse.PostItem(loc, 2, qty, nil, unit) then
      AuctionHouseFrame.ItemSellFrame:CachePendingPost(loc, 2, qty, nil, unit)
    end
    deposit = C_AuctionHouse.CalculateItemDeposit(loc, 2, qty)
  end
  if deposit then ns.db.deposit[id] = deposit / qty end
end

-- When the Auction House does not answer: the price of the last scan as the only listing. None: the usual price counts.
local function scanned(id)
  local seen = ns.Sources.Price(id)
  return seen and { { price = seen.now, qty = math.huge } } or {}
end

function A.PostStep()
  if posting and time() - posting.sent < ns.ANSWER then return ns.Step("post", posting.text) end
  for _, line in ipairs(ns.Lines()) do
    local loc = ns.ReadyToPost(line) and findInBags(line.output)
    local qty = loc and math.min(line.toPost, C_AuctionHouse.GetAvailablePostCount(loc)) or 0
    if qty > 0 then
      local id = line.output
      local ready = A.Lookup("post", id) -- keeps asking: an answer that comes late still counts
      if not silent[id] and not A.Settled(ready) then return A.CheckingStep("post", id, "Looking up what others ask for it now") end
      silent[id] = not ready or nil
      local unit, low = A.MatchPrice(line, line.toPost, ready and A.live.tiers or scanned(id))
      local margin = ns.Planner.Net(unit or low) - line.unitCost
      if unit then
        local from = low and "Cheapest now: " .. ns.Money(low) or "None on sale now"
        if not ready then from = low and "No answer, so this is from the last scan" or "No answer, so this is its usual price" end
        local count = qty < line.toPost and ("%d of %d"):format(qty, line.toPost) or qty
        return ns.Step("post", ("Post %s %s at %s"):format(count, ns.Name(id), ns.Money(unit)),
          function() post(line, loc, qty, unit) end,
          ("Estimated profit: %s (%s each)\n%s"):format(ns.Signed(margin * qty, ns.Rounded), ns.Signed(margin, ns.Rounded), from))
      end
      line.held = -margin
      ns.Log("held", { id = id, why = ns.LOSS:format(ns.Money(-margin)) })
    end
  end
end

-- The game refused the post: no need to wait for an answer.
local function notPosted()
  if not posting then return end
  posting = nil
  ns.Refresh()
end
ns.On("AUCTION_HOUSE_SHOW_ERROR", notPosted)
ns.On("AUCTION_HOUSE_POST_ERROR", notPosted)

-- Our running auctions, so that a new plan does not make the same goods again. Sold ones no longer count.
ns.On("AUCTION_HOUSE_AUCTION_CREATED", A.Recount)
ns.On("AUCTION_CANCELED", A.Recount)
ns.On("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", A.Recount) -- such as a sale
ns.On("OWNED_AUCTIONS_UPDATED", function() recount = recount or "read" end)
function A.CountListed()
  if recount == "ask" and C_AuctionHouse.IsThrottledMessageSystemReady() then
    recount = nil
    C_AuctionHouse.QueryOwnedAuctions({})
  elseif recount == "read" and C_AuctionHouse.HasFullOwnedAuctionResults() then -- until then the old count stays
    recount = nil
    local listed, sold = {}, {}
    for i = 1, C_AuctionHouse.GetNumOwnedAuctions() do
      local a = C_AuctionHouse.GetOwnedAuctionInfo(i)
      local id = a.itemKey.itemID
      if a.status == Enum.AuctionStatus.Active then listed[id] = (listed[id] or 0) + a.quantity else sold[#sold + 1] = a end
    end
    ns.char.listed = listed
    if not ns.Mail.CountSold(sold) then recount = "read" end
  end
end
