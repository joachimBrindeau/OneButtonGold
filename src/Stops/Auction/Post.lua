-- Posts planned goods at the Auction House.
local _, ns = ...
local A = ns.Auction

local silent = {} -- goods to post whose price did not come in time
local posting -- when we last asked to post and its button text, until the goods leave the bags
local waitingSince -- first goods seen in this wait that the game does not let us post yet, independent of price lookups
local stuck = {} -- why, by item: "asked" once their data was asked for, true once the log says it
function A.WaitingForPostData() return waitingSince ~= nil end

local ours -- true while we post: posts made by hand in Blizzard's window go through the same functions

local awaited = {} -- posts whose goods have not all left the bags, oldest first: { id, loc, sent, text, left, unit, cost, gain, loss, answer }
local refused = 0 -- how many of those the game refused. It does not say which
local function late(p) return not ns.Awaiting(p.sent) end
-- Stops waiting for the posts that pass the test, and for all once only refused ones are left: goods that leave the
-- bags after that were used or sold elsewhere.
local function forget(test, cancelled)
  local kept, ids = {}, {}
  for _, p in ipairs(awaited) do
    if not test(p) then kept[#kept + 1] = p
    elseif p ~= cancelled and p.left > 0 then refused = math.max(0, refused - 1) end -- an unresolved post may be the refused one
  end
  if #kept <= refused then kept, refused = {}, 0 end
  for _, p in ipairs(kept) do ids[p.id] = true end
  for _, p in ipairs(awaited) do if not ids[p.id] then ns.Watch(p.id) end end
  awaited = kept
end
-- The goods of a post made just before the Auction House closed can still leave the bags.
function A.ForgetPosts()
  posting, silent, waitingSince, stuck = nil, {}, nil, {}
  forget(late)
end

-- This many goods of a post left the bags.
local function left(p, n)
  p.left = p.left - n
  if posting == p then posting = nil end -- other goods may still be on their way
  if p.answer then p.answer() end -- the next auction of these goods needs no new lookup
  A.Recount()
  -- Now, because the Auction House can close before our auctions are counted again.
  ns.Count("listed", p.id, n)
  -- By item, not by line: a new plan may have replaced the line meanwhile.
  ns.Posted(p.id, n)
  ns.Ledger.Posted(p.id, n, p.cost, p.gain, p.loss)
  ns.Log("posted", { id = p.id, qty = n, unit = p.unit })
end
-- Goods left the bags: those of the post with just as many, else of the oldest first.
local function leave(id, n)
  for _, p in ipairs(awaited) do if p.id == id and p.left == n then return left(p, n) end end
  for _, p in ipairs(awaited) do
    local part = p.id == id and math.min(n, p.left) or 0
    if part > 0 then left(p, part) n = n - part end
  end
end

-- Waits until posted goods leave the bags, and counts them then.
local function await(line, loc, qty, unit)
  local id = line.output
  forget(function(p) return p.id == id and late(p) end) -- a newer one of the same goods can still be on its way
  -- What they really cost, as in the gold at work: the plan may have expected more. Crafting more can change both before these goods leave the bags.
  local cost, gain = ns.char.paid[id] or line.unitCost, line.price and ns.Planner.Net(line.price) - line.unitCost
  posting = { id = id, loc = loc, sent = time(), text = "Posting " .. ns.Goods(qty, id) .. "...", left = qty,
    unit = unit, cost = cost, gain = gain, loss = line.loss, answer = A.TakePostPrice(id) }
  awaited[#awaited + 1] = posting
  ns.Watch(id, function(change)
    forget(function(p) return not ns.at.ah and late(p) end)
    if change < 0 then leave(id, -change) end
    forget(function(p) return p.left == 0 end)
  end)
end

local function post(line, loc, qty, unit, status)
  await(line, loc, qty, unit)
  ours = true
  if status == Enum.ItemCommodityStatus.Commodity then
    if C_AuctionHouse.PostCommodity(loc, 2, qty, unit) then
      AuctionHouseFrame.CommoditiesSellFrame:CachePendingPost(loc, 2, qty, unit)
    end
  elseif C_AuctionHouse.PostItem(loc, 2, qty, nil, unit) then
    AuctionHouseFrame.ItemSellFrame:CachePendingPost(loc, 2, qty, nil, unit)
  end
  ours = nil
end

-- The line whose goods these are when posted by hand: of the plan, or skipped. Else what we paid for, such as materials left over.
local function lineOf(id)
  return ns.LinesToPost(id)[1] or ns.char.paid[id] and { output = id, unitCost = ns.char.paid[id] }
end
-- After every post, ours too: what its deposit is. By hand, goods we paid for count as when we post them, or their cost
-- would leave the gold at work. Others are the player's own.
local function posted(id, loc, qty, unit, deposit)
  if deposit then ns.db.deposit[id] = deposit / qty end
  local line = not ours and lineOf(id)
  if line then await(line, loc, ns.char.paid[id] and qty or math.min(qty, ns.ToPost(id)), unit) end
end
hooksecurefunc(C_AuctionHouse, "PostCommodity", function(loc, duration, qty, unit)
  local id = ns.char and C_Item.GetItemID(loc)
  if id then posted(id, loc, qty, unit, C_AuctionHouse.CalculateCommodityDeposit(id, duration, qty)) end
end)
hooksecurefunc(C_AuctionHouse, "PostItem", function(loc, duration, qty, _, unit)
  local id = ns.char and C_Item.GetItemID(loc)
  if id then posted(id, loc, qty, unit, C_AuctionHouse.CalculateItemDeposit(loc, duration, qty)) end
end)

-- Blizzard confirms the cached location before the goods leave the bags.
local function confirmed(loc)
  if posting and posting.loc == loc then posting.sent, posting.confirmed = time(), true end
end
hooksecurefunc(C_AuctionHouse, "ConfirmPostCommodity", confirmed)
hooksecurefunc(C_AuctionHouse, "ConfirmPostItem", confirmed)

hooksecurefunc("StaticPopup_OnHide", function(dialog)
  if dialog.which ~= "AUCTION_HOUSE_POST_WARNING" or not posting then return end
  -- Accept confirms before hiding and clears its cache. A dismissed post is still cached by Blizzard: cleared here, or
  -- accepting a later post of the other kind could confirm this one.
  for _, frame in ipairs({ AuctionHouseFrame.CommoditiesSellFrame, AuctionHouseFrame.ItemSellFrame }) do
    local cancelled = posting
    if cancelled and not cancelled.confirmed and frame.pendingPost and frame.pendingPost[1] == cancelled.loc then
      posting, frame.pendingPost = nil, nil
      forget(function(p) return p == cancelled end, cancelled)
      if cancelled.answer then cancelled.answer() end
    end
  end
  ns.RefreshStep()
end)

-- The goods we can post here, for A.Ahead.
function A.PostsSoon()
  local ids = {}
  for _, l in ipairs(ns.Lines()) do if ns.ReadyToPost(l) and select(2, ns.Postable(l.output)) then ids[#ids + 1] = l.output end end
  return ids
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

local function postStep(known)
  local unknown, reasons = nil, {}
  local function wait(id, why)
    unknown, reasons[id], waitingSince = unknown or id, why, waitingSince or time()
    if not stuck[id] then stuck[id] = "asked" C_Item.RequestLoadItemDataByID(id) end
  end
  for _, line in ipairs(ns.Lines()) do
    local n, loc = 0, nil
    if ns.ReadyToPost(line) then n, loc = ns.Postable(line.output) end
    local qty = loc and math.min(line.toPost, C_AuctionHouse.GetAvailablePostCount(loc)) or 0
    if n > 0 and qty == 0 then wait(line.output, loc and "The game says none can be posted" or "Locked in your bags")
    elseif qty > 0 then
      local id = line.output
      local status = C_AuctionHouse.GetItemCommodityStatus(loc)
      local tiers = A.Known("post", id)
      if status == Enum.ItemCommodityStatus.Unknown then
        wait(id, "The game has no item data")
      elseif not known or tiers then
        if not tiers then
          tiers = A.Lookup("post", id) -- keeps asking: an answer that comes late still counts
          if not silent[id] and not A.Settled(tiers) then return A.CheckingStep("post", id, "Looking up what others ask for it now") end
          silent[id] = not tiers or nil
        end
        local ready = not not tiers
        -- No answer: take the last scan as the only listing. Without a scan, the usual price counts.
        local seen = not ready and ns.Sources.Price(id)
        local unit, low = A.MatchPrice(line, line.toPost, tiers or seen and { { price = seen.now, qty = math.huge } } or {})
        local margin = ns.Planner.Net(unit or low) - line.unitCost
        if unit then
          local from = low and "Cheapest now: " .. ns.Money(low) or "None on sale now"
          if not ready then from = low and "No answer, so this is from the last scan" or "No answer, so this is its usual price" end
          local count = qty < line.toPost and ("%d of %d"):format(qty, line.toPost) or qty
          return ns.Step("post", ("Post %s at %s"):format(ns.Goods(count, id), ns.Money(unit)),
            function() post(line, loc, qty, unit, status) end,
            ("Estimated profit: %s (%s each)\n%s"):format(ns.Signed(margin * qty, ns.Rounded), ns.Signed(margin, ns.Rounded), from))
        end
        ns.Planner.Hold(line, -margin)
        ns.Log("held", { id = id, why = ns.LOSS:format(ns.Money(-margin)) })
      end
    end
  end
  if known then return end
  if not unknown then waitingSince = nil
  elseif ns.Awaiting(waitingSince) then return A.CheckingStep("post", unknown, "Waiting for item data")
  else
    for id, why in pairs(reasons) do
      if stuck[id] ~= true then stuck[id] = true ns.Log("held", { id = id, why = why }) end
    end
  end
end

function A.PostStep()
  if posting then
    if StaticPopup_FindVisible("AUCTION_HOUSE_POST_WARNING") then
      return ns.Step("post", "Review the Auction House warning", nil, "Accept or cancel the post in the popup.")
    end
    if ns.Awaiting(posting.sent) then return ns.Step("post", posting.text) end
  end
  return postStep(true) or postStep()
end

-- The game refused a post, but does not say which: with several on their way, the others must still count.
ns.On("AUCTION_HOUSE_POST_ERROR", function()
  if #awaited == 0 then return end
  posting, refused = nil, refused + 1
  forget(function() return false end)
  ns.Refresh()
end)
