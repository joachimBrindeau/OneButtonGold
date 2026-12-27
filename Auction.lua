-- The Auction House: looks up prices, posts goods, buys materials. This file spends and lists real gold and goods.
local _, ns = ...
local A = {}
ns.Auction = A

local live -- current lookup: { id, phase, sent }, then its answer: { tiers, commodity }. Nil during a purchase or a post
local purchase -- commodity purchase waiting for an answer or a confirmation: { id, qty, limit, sent, total, confirmed }
local unanswered = 0 -- quotes and payments the server still has to answer. Its answers do not say which one they are for
local checked = {} -- plan lines and materials whose price was checked before the first purchase
local blocked -- the item of a lookup that could not be asked yet: the game says when it can
local checkingSince -- when we started to wait for the price of a product or of goods to post
local silent = {} -- goods to post whose price did not come in time
local posting -- when we last asked to post and its button text, until the goods leave the bags
local recount -- our running auctions must be counted again: "ask" for them, then "read" the answer
local function recountListed() recount = "ask" end

-- Drop a quote nobody confirmed. A confirmed purchase is already paid for.
local function dropQuote()
  live = nil
  if purchase and not purchase.confirmed then
    C_AuctionHouse.CancelCommoditiesPurchase()
    purchase = nil
  end
end

-- The Auction House opened or closed: nothing asked before still counts.
local function forget() live, purchase, posting, unanswered, silent = nil, nil, nil, 0, {} end

-- The plan changed.
function A.Reset()
  checked, checkingSince = {}, nil
  dropQuote()
end

---------------------------------------------------------------- lookup

-- True when live.tiers has the listings of this item. Otherwise ask if the game is ready.
local function lookup(phase, id)
  local lasts = live and live.tiers and 30 or ns.ANSWER / 2 -- a request that got lost is asked once more
  local asked = live and live.id == id and live.phase == phase and time() - live.sent < lasts
  if asked then return live.tiers ~= nil end
  local key = C_AuctionHouse.MakeItemKey(id)
  local info = C_AuctionHouse.IsThrottledMessageSystemReady() and C_AuctionHouse.GetItemKeyInfo(key)
  blocked = not info and id or nil
  if not info then return end
  live = { id = id, phase = phase, sent = time() }
  -- Gear is listed by item level, and only this search finds all of them. Blizzard's sell window does the same.
  -- Not for what is sold in bulk, such as throwing weapons.
  local search = info.isEquipment and not info.isCommodity and C_AuctionHouse.SendSellSearchQuery or C_AuctionHouse.SendSearchQuery
  -- What is sold one by one has no unit price to sort by. Blizzard and Auctionator sort it by buyout.
  local order = Enum.AuctionHouseSortOrder
  search(key, { { sortOrder = info.isCommodity and order.Price or order.Buyout, reverseSort = false } }, false)
end

-- False while an answer may still come. True when it is there, or has taken too long: nothing may block the rest.
local function settled(ready)
  checkingSince = checkingSince or time()
  if not ready and time() - checkingSince < ns.ANSWER then return false end
  checkingSince = nil
  return true
end

local function checkingStep(phase, id, about)
  return ns.Step(phase, "Checking " .. ns.Name(id) .. "...", nil, about)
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
  local answer = live and live.tiers and live
  live = nil
  local id = line.output
  posting = { sent = time(), text = ("Posting %d %s..."):format(qty, ns.Name(id)) }
  local cost = line.unitCost -- crafting more can change it before these goods leave the bags
  ns.Watch(id, function(change)
    if change >= 0 then return end
    posting = nil
    ns.Time.Did("post")
    live = live or answer -- the next auction of these goods needs no new lookup
    recountListed()
    -- Now, because the Auction House can close before our auctions are counted again.
    ns.char.listed[id] = (ns.char.listed[id] or 0) - change
    -- By item, not by line: a new plan may have replaced the line meanwhile.
    local l = ns.Line(id)
    if l then l.toPost = math.max(0, l.toPost + change) end
    ns.Mail.Posted(id, -change, cost)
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

-- The lowest listing worth matching. A few units below our cost sell out soon, so they do not count.
-- Nil when that would lose money, with the price we would have to match. Else also the cheapest, nil without listings.
local function matchPrice(line, qty, tiers)
  local floor, below, listed, lowest, cheapest = ns.Planner.Floor(line), 0, 0, nil, nil
  for _, t in ipairs(tiers) do
    listed = listed + t.qty
    if t.qty > 0 then cheapest = cheapest or t.price end
    if t.price < floor then below = below + t.qty else lowest = lowest or t.price end
  end
  if below >= 0.05 * math.max(qty, listed) then return nil, cheapest end
  -- Do not follow a lone absurd listing.
  local unit = math.min(lowest or line.usual, math.ceil(line.usual * 1.5))
  if unit >= floor then return unit, cheapest end
  return nil, unit
end

-- When the Auction House does not answer: the price of the last scan as the only listing. None: the usual price counts.
local function scanned(id)
  local seen = ns.Sources.Price(id)
  return seen and { { price = seen.now, qty = math.huge } } or {}
end

-- How many to post at once. The money of a bulk auction seems to come when all of it is sold, so it is only as large as
-- what other sellers usually list, but at least one full stack, to save clicks. The game itself makes single auctions of
-- all other goods.
local function auctionSize(id, loc, ready)
  if C_AuctionHouse.GetItemCommodityStatus(loc) ~= Enum.ItemCommodityStatus.Commodity then return math.huge end
  return math.max(ready and live.usual or 0, C_Item.GetItemMaxStackSizeByID(id) or math.huge)
end

local function postStep()
  if posting and time() - posting.sent < ns.ANSWER then return ns.Step("post", posting.text) end
  for _, line in ipairs(ns.Lines()) do
    local loc = ns.ReadyToPost(line) and findInBags(line.output)
    local qty = loc and math.min(line.toPost, C_AuctionHouse.GetAvailablePostCount(loc)) or 0
    if qty > 0 then
      local id = line.output
      local ready = lookup("post", id) -- keeps asking: an answer that comes late still counts
      if not silent[id] and not settled(ready) then return checkingStep("post", id, "Looking up what others ask for it now") end
      silent[id] = not ready or nil
      local unit, low = matchPrice(line, line.toPost, ready and live.tiers or scanned(id))
      local margin = ns.Planner.Net(unit or low) - line.unitCost
      if unit then
        local from = low and "Cheapest now: " .. ns.Money(low) or "None on sale now"
        if not ready then from = low and "No answer, so this is from the last scan" or "No answer, so this is its usual price" end
        qty = math.min(qty, auctionSize(id, loc, ready))
        local count = qty < line.toPost and ("%d of %d"):format(qty, line.toPost) or qty
        return ns.Step("post", ("Post %s %s at %s"):format(count, ns.Name(id), ns.Money(unit)),
          function() post(line, loc, qty, unit) end,
          from .. (". You earn %s each"):format(ns.Money(margin)))
      end
      line.held = true
      ns.Log("held", { id = id, why = ("Would lose %s each"):format(ns.Money(-margin)) })
    end
  end
end

---------------------------------------------------------------- buying

local function purchaseStep()
  local goods = ("%d %s"):format(purchase.qty, ns.Name(purchase.id))
  if purchase.confirmed then return ns.Step("ah", "Buying " .. goods .. "...") end
  if not purchase.total then return ns.Step("ah", "Getting final price for " .. goods .. "...") end
  return ns.Step("ah", "Confirm " .. goods .. ", " .. ns.Money(purchase.total),
    function()
      ns.Pay(purchase.id, purchase.total / purchase.qty)
      C_AuctionHouse.ConfirmCommoditiesPurchase(purchase.id, purchase.qty)
    end, "Final price. Your limit is " .. ns.Money(purchase.limit))
end

local function shortages()
  local out = {}
  for _, s in ipairs(ns.Shortages()) do if s.source == "ah" then out[#out + 1] = s end end
  return out
end

local function shortage(id)
  for _, s in ipairs(shortages()) do if s.id == id then return s end end
end

-- These run after every purchase: ours, and those made by hand in another window.
local asked -- what the newest quote is for: { id, qty }, then its total
hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function(id, qty)
  unanswered, asked = unanswered + 1, { id = id, qty = qty }
  if purchase and not purchase.confirmed then purchase = nil end -- the server keeps only the newest quote
end)
hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(id, qty)
  if not ns.char then return end
  unanswered = unanswered + 1
  purchase = { id = id, qty = qty, sent = time(), confirmed = true }
  ns.Mail.Bought()
  ns.Time.Did("ah")
  if shortage(id) then -- by hand too
    ns.char.plan.bought = true
    local total = asked and asked.id == id and asked.qty == qty and asked.total
    ns.Log("bought", { id = id, qty = qty, copper = total and -total or nil })
  end
  ns.Await(id, qty) -- now, because the answer can be lost when the Auction House closes
  ns.Refresh()
end)

-- The most we pay for one of a material.
local function limitOf(s) return math.floor(s.limit) end

-- What the listings offer of a material: quantity, total price, and our unit limit.
local function offer(s)
  if not live.commodity then return 0 end
  local limit, qty, total = limitOf(s), 0, 0
  for _, tier in ipairs(live.tiers) do
    if tier.price > limit or qty >= s.qty then break end
    local take = math.min(tier.qty, s.qty - qty)
    qty, total = qty + take, total + take * tier.price
  end
  return qty, total, limit
end

-- Plan only what we can make with this many more of a material.
local function shrink(s, qty)
  local why = "Too expensive"
  if not live.commodity then
    ns.db.single[s.id] = true
    why = "Not sold in bulk"
  elseif qty > 0 then
    why = ("Only %d cheap enough"):format(qty)
  end
  ns.Changed(s.id, why)
  ns.Planner.Shrink(ns.Lines(), s.id, ns.Incoming(s.id) + qty)
end

-- All materials still to buy, in Auctionator's Shopping tab: exact names, quantities and our price limits.
-- What the player buys there is counted by the hooks above.
function A.Shop()
  local terms = {}
  for _, s in ipairs(shortages()) do
    local name = C_Item.GetItemNameByID(s.id)
    if not name then return ns.Say("Item names are still loading. Click again in a moment.") end
    local seen, limit = ns.Sources.Price(s.id), limitOf(s)
    if ns.at.ah and seen and seen.now > limit then
      ns.Say(("%s cost %s in the last scan, above my limit of %s, so Auctionator may show none. Click the plan line at the bottom of the window for a new plan."):format(
        name, ns.Money(seen.now), ns.Money(limit)))
    end
    terms[#terms + 1] = { searchString = name, isExact = true, quantity = s.qty,
      maxPrice = limit + 0.5 } -- half a copper: Auctionator's conversion to gold rounds down
  end
  if ns.at.ah and #terms > 0 then Auctionator.API.v1.MultiSearchAdvanced("Next Gold", terms) end
end

local function uncheckedProduct(line)
  return line.kind == "craft" and not line.part and line.left > 0 and not checked[line]
end

-- How far the checks below are. Everything checked, and what still has to be.
local function progress(id, about)
  local done, total = 0, 0
  for _ in pairs(checked) do done = done + 1 end
  for _, l in ipairs(ns.Lines()) do if uncheckedProduct(l) then total = total + 1 end end
  for _, s in ipairs(shortages()) do if not checked[s.id] then total = total + 1 end end
  return ns.Step("ah", ("Checking %s (%d of %d)..."):format(ns.Name(id), done + 1, done + total), nil, about)
end

-- Before the first purchase: does each product still sell for enough, and can we get all its materials?
-- Not after it: giving up then would strand what is already paid for. Nil when all is checked.
local function checkStep()
  if ns.char.plan.bought then return end
  local P = ns.Planner
  for _, l in ipairs(ns.Lines()) do
    if uncheckedProduct(l) then
      local ready = lookup("ah", l.output)
      if not settled(ready) then return progress(l.output, "Does it still sell for enough?") end
      checked[l] = true
      local price = ready and matchPrice(l, l.left * l.yield, live.tiers)
      if not ready then
        ns.Say("I could not check the price of " .. ns.Name(l.output) .. ", so I trust the last scan.")
      elseif not price or P.Net(price) < l.unitCost * P.SLIPPAGE then
        P.Cut(l, 0)
        ns.Changed(l.output, "Sells too low")
      else
        P.Reprice(l, math.min(l.price, price)) -- sells for less: its materials may cost less too
      end
    end
  end
  local short = shortages()
  for i = #short, 1, -1 do -- the first one last: we buy it next, from the same listings
    local s = short[i]
    if not checked[s.id] then
      if not lookup("ah", s.id) then return progress(s.id, "Are enough on sale at a good price?") end
      checked[s.id] = true
      local qty = offer(s)
      if qty < s.qty then
        shrink(s, qty)
        return checkStep()
      end
    end
  end
end

local function buyStep()
  if not shortages()[1] then return end
  local checking = checkStep()
  if checking then return checking end
  local s = shortages()[1] -- the check may have shrunk the plan
  if not s then return end
  if not lookup("ah", s.id) then return checkingStep("ah", s.id, "Looking up its price again before you buy") end
  local qty, total, limit = offer(s)
  if qty == 0 then
    shrink(s, 0)
    return buyStep()
  end
  local affordable = total <= GetMoney()
  -- A late answer could be taken for this price.
  if affordable and unanswered > 0 then return ns.Step("ah", "No answer yet. Reopen the Auction House to buy") end
  local goods = ("%d %s, %s"):format(qty, ns.Name(s.id), ns.Money(total))
  if not affordable then return ns.Step("ah", "Not enough gold for " .. goods) end
  return ns.Step("ah", "Buy " .. goods, function()
    C_AuctionHouse.StartCommoditiesPurchase(s.id, qty)
    live, purchase = nil, { id = s.id, qty = qty, limit = limit * qty, sent = time() }
  end, ("%s each now, your limit is %s"):format(ns.Money(total / qty), ns.Money(limit)))
end

function A.Step()
  -- No answer: a quote is asked again, a confirmed purchase stays awaited by mail.
  -- The server only holds a quoted price for a short time: look at the listings again once it expires.
  if purchase and (purchase.total and C_AuctionHouse.GetQuoteDurationRemaining() <= 0
    or not purchase.total and time() - purchase.sent >= ns.ANSWER) then
    dropQuote()
    purchase = nil
  end
  if purchase then return purchaseStep() end
  if ns.Core.Scanning() then
    checkingSince = nil -- the wait for a price starts again after it
    return ns.Core.ScanStep()
  end
  return postStep() or buyStep()
end

---------------------------------------------------------------- events

ns.On("AUCTION_HOUSE_SHOW", function()
  forget()
  A.Reset()
  recountListed()
  for _, l in ipairs(ns.Lines()) do
    l.held = nil
    l.toPost = math.min(l.toPost, ns.Bags(l.output) + ns.Bank(l.output)) -- the player may have sold some by hand
  end
  ns.Opened("ah", AuctionHouseFrame)
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
  forget()
  ns.Closed("ah")
end)

-- The game refused the post, or dropped the lookup: no need to wait for an answer.
local function notPosted()
  if not posting then return end
  posting = nil
  ns.Refresh()
end
ns.On("AUCTION_HOUSE_SHOW_ERROR", notPosted)
ns.On("AUCTION_HOUSE_POST_ERROR", notPosted)
-- Asked again on the next look, not here: that could be dropped too, without end.
ns.On("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", function() if live and not live.tiers then live = nil end end)

-- The first answer can be empty although there are listings: then ask once more, or we would price without a comparison.
local repeated -- the item we asked for twice
local function empty(has, full, quantity)
  if has and (full or quantity > 0) or repeated == live.id then
    repeated = nil
    return false
  end
  repeated, live = live.id, nil
  ns.Refresh()
  return true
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
  if not live or live.id ~= id then return end
  if empty(C_AuctionHouse.HasSearchResults(C_AuctionHouse.MakeItemKey(id)), C_AuctionHouse.HasFullCommoditySearchResults(id),
    C_AuctionHouse.GetCommoditySearchResultsQuantity(id)) then return end
  live.tiers = {}
  local lots = {} -- what one seller lists, at each price
  for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(id) do
    local r = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
    local others = r.quantity - (r.numOwnerItems or 0)
    live.tiers[i] = { price = r.unitPrice, qty = others }
    local sellers = r.totalNumberOfOwners - (r.containsOwnerItem and 1 or 0)
    if others > 0 and sellers > 0 then lots[#lots + 1] = math.ceil(others / sellers) end
  end
  table.sort(lots)
  live.usual = lots[math.ceil(#lots / 2)] -- the median: one huge listing does not count for more
  live.commodity = true
  ns.Refresh()
end)

ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(key)
  if not live or live.id ~= key.itemID then return end
  if empty(C_AuctionHouse.HasSearchResults(key), C_AuctionHouse.HasFullItemSearchResults(key),
    C_AuctionHouse.GetItemSearchResultsQuantity(key)) then return end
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
  if asked then asked.total = total end
  if purchase and not purchase.confirmed then
    if total > purchase.limit then
      dropQuote()
      ns.Say("The price just went up, so I cancelled that purchase.")
    else
      purchase.total = total
    end
  elseif not purchase and asked then -- bought by hand: only a warning
    local s = shortage(asked.id)
    local limit = s and limitOf(s) * asked.qty
    if limit and total > limit then
      ns.Say(("Careful: %s for %d %s is above my limit of %s."):format(ns.Money(total), asked.qty, ns.Name(s.id), ns.Money(limit)))
    end
  end
  ns.Refresh()
end)

local function purchaseFailed()
  answered()
  if not purchase then return ns.Refresh() end
  -- When it may be about another purchase, keep waiting: that is better than buying twice.
  if purchase.confirmed and unanswered == 0 then
    ns.Await(purchase.id, -purchase.qty)
    ns.Log("failed", { id = purchase.id, qty = purchase.qty })
  end
  purchase = nil
  ns.Say("That purchase did not go through. Checking the price again.")
  ns.Refresh()
end
ns.On("COMMODITY_PRICE_UNAVAILABLE", purchaseFailed)
ns.On("COMMODITY_PURCHASE_FAILED", purchaseFailed)

ns.On("COMMODITY_PURCHASE_SUCCEEDED", function()
  answered()
  if purchase and purchase.confirmed then purchase = nil end
  ns.Refresh()
end)

-- Items sold one by one, only ever bought by hand. A bid is not a purchase, so wait until it completes.
local buyouts = {} -- auction -> { id, copper }
hooksecurefunc(C_AuctionHouse, "PlaceBid", function(auction, copper)
  local info = C_AuctionHouse.GetAuctionInfoByID(auction) -- nil when already sold
  buyouts[auction] = info and { id = info.itemKey.itemID, copper = copper }
end)
ns.On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auction)
  local bought = buyouts[auction]
  if not bought then return end
  buyouts[auction] = nil
  ns.Mail.Bought()
  if shortage(bought.id) then ns.Log("bought", { id = bought.id, qty = 1, copper = bought.copper and -bought.copper }) end
  ns.Await(bought.id, 1)
  ns.Refresh()
end)

-- Our running auctions, so that a new plan does not make the same goods again. Sold ones no longer count.
ns.On("AUCTION_HOUSE_AUCTION_CREATED", recountListed)
ns.On("AUCTION_CANCELED", recountListed)
ns.On("OWNED_AUCTIONS_UPDATED", function() recount = recount or "read" end)
local function countListed()
  if recount == "ask" and C_AuctionHouse.IsThrottledMessageSystemReady() then
    recount = nil
    C_AuctionHouse.QueryOwnedAuctions({})
  elseif recount == "read" and C_AuctionHouse.HasFullOwnedAuctionResults() then -- until then the old count stays
    recount = nil
    local listed = {}
    for i = 1, C_AuctionHouse.GetNumOwnedAuctions() do
      local a = C_AuctionHouse.GetOwnedAuctionInfo(i)
      local id = a.itemKey.itemID
      if a.status == Enum.AuctionStatus.Active then listed[id] = (listed[id] or 0) + a.quantity end
    end
    ns.char.listed = listed
  end
end

-- Requests can be throttled, and lookups can be lost: try again while the Auction House is open.
C_Timer.NewTicker(1, function()
  if not ns.at.ah then return end
  countListed()
  ns.Core.Arrive()
  if ns.Core.Scanning() then
    if ns.UI then ns.UI.ShowStep() end
  elseif not (live and live.tiers) then ns.Refresh() end
end)
