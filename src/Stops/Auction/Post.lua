-- Posts planned goods at the Auction House.
local _, ns = ...
local A = ns.Auction

local silent = {} -- by item: when we gave up waiting for the price of goods to post. They stay in the bags until it comes
local posting -- when we last asked to post and its button text, until the goods leave the bags
local waitingSince -- first goods seen in this wait that the game does not let us post yet, independent of price lookups
local stuck = {} -- why, by item: "asked" once their data was asked for, true once the log says it
function A.WaitingForPostData() return waitingSince ~= nil end
local priced = {} -- by item: goods whose price came for this run. It may be too old by their turn
local running, done = false, 0 -- whether all prices came, and how many posts were made since
local function newRun() priced, running, done = {}, false, 0 end

local ours -- true while we post: posts made by hand in Blizzard's window go through the same functions

local awaited = {} -- posts whose goods have not all left the bags, oldest first: { id, loc, sent, text, left, unit, cost, gain, loss, answer }
local refused = 0 -- how many of those the game refused. It does not say which
local multisell -- the tracked post in Blizzard's multisell, if any
local function late(p) return not ns.Recent(p.sent) end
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
  for _, p in ipairs(awaited) do if not ids[p.id] then ns.Watch(p.id, nil, "post") end end
  awaited = kept
end
-- The goods of a post made just before the Auction House closed can still leave the bags.
function A.ForgetPosts()
  posting, silent, waitingSince, stuck = nil, {}, nil, {}
  newRun()
  forget(late)
end

-- Nothing more of this post will leave the bags.
local function ended(p)
  if posting == p then posting = nil end
  if p.answer then p.answer() end -- the next auction of these goods needs no new lookup
end

-- This many goods of a post left the bags.
local function left(p, n)
  p.left = p.left - n
  if p.left == 0 then
    if p.run then done = done + 1 end
    ended(p)
  end
  A.Recount()
  -- Now, because the Auction House can close before our auctions are counted again.
  A.CountPost(p.id, n, p.unit or p.bid)
  -- By item, not by line: a new plan may have replaced the line meanwhile.
  ns.Posted(p.id, n)
  ns.Ledger.Posted(p.id, n, p.cost, p.gain, p.loss, ns.TakeOwn(p.id, n), p.deposit)
  ns.Log("posted", { id = p.id, qty = n, unit = p.unit })
end
-- Goods left the bags: those of the post with just as many, else of the oldest first. Returns how many are of no post.
local function leave(id, n)
  for _, p in ipairs(awaited) do if p.id == id and p.left == n then left(p, n) return 0 end end
  for _, p in ipairs(awaited) do
    local part = p.id == id and math.min(n, p.left) or 0
    if part > 0 then left(p, part) n = n - part end
  end
  return n
end

-- What one of these goods cost us, as Earned counts it. The line can hold more: its floor is never below the plan.
local function bookedCost(line) return ns.char.paid[line.output] or line.unitCost end

-- Waits until posted goods leave the bags, and counts them then.
local function await(line, loc, qty, unit, item, bid, deposit)
  local id = line.output
  forget(function(p) return p.id == id and late(p) end) -- a newer one of the same goods can still be on its way
  -- What they really cost, as in the gold at work: the plan may have expected more. Crafting more can change both before these goods leave the bags.
  local cost, gain = bookedCost(line), line.price and ns.Planner.Net(line.price) - bookedCost(line)
  posting = { id = id, loc = loc, sent = time(), text = "Posting " .. ns.Goods(qty, id), left = qty, qty = qty, item = item,
    unit = unit, bid = bid, cost = cost, gain = gain, loss = line.loss, deposit = deposit, answer = A.TakePostPrice(id) }
  awaited[#awaited + 1] = posting
  ns.Watch(id, function(change)
    forget(function(p) return not ns.at.ah and late(p) end)
    local gone = change < 0 and change + leave(id, -change) or 0
    forget(function(p) return p.left == 0 end)
    return gone
  end, "post")
end

local function depositFor(id, loc, duration, qty, item)
  local total
  if item then total = C_AuctionHouse.CalculateItemDeposit(loc, duration, qty)
  else total = C_AuctionHouse.CalculateCommodityDeposit(id, duration, qty) end
  if total then
    ns.db.deposit[id] = total / qty
    return ns.db.deposit[id]
  end
end

local function post(line, loc, qty, unit, status)
  local item = status ~= Enum.ItemCommodityStatus.Commodity
  await(line, loc, qty, unit, item, nil, depositFor(line.output, loc, ns.POST_FOR, qty, item))
  posting.run = true
  ours = true
  if status == Enum.ItemCommodityStatus.Commodity then
    if C_AuctionHouse.PostCommodity(loc, ns.POST_FOR, qty, unit) then
      AuctionHouseFrame.CommoditiesSellFrame:CachePendingPost(loc, ns.POST_FOR, qty, unit)
    end
  elseif C_AuctionHouse.PostItem(loc, ns.POST_FOR, qty, nil, unit) then
    AuctionHouseFrame.ItemSellFrame:CachePendingPost(loc, ns.POST_FOR, qty, nil, unit)
  end
  ours = nil
end

-- The line whose goods these are when posted by hand: of the plan, or skipped. Else what we paid for, such as materials left over.
local function lineOf(id)
  return ns.LinesToPost(id)[1] or ns.char.paid[id] and { output = id, unitCost = ns.char.paid[id] }
end
-- After every post, ours too: what its deposit is. By hand, goods we paid for count as when we post them, or their cost
-- would leave the gold at work. Others are the player's own.
local function posted(loc, duration, qty, unit, item, bid)
  local id = not ours and ns.char and C_Item.GetItemID(loc)
  if not id then return end
  local deposit = depositFor(id, loc, duration, qty, item)
  local line = lineOf(id)
  if line then await(line, loc, ns.char.paid[id] and qty or math.min(qty, ns.ToPost(id)), unit, item, bid, deposit) end
end
hooksecurefunc(C_AuctionHouse, "PostCommodity", function(loc, duration, qty, unit)
  posted(loc, duration, qty, unit)
end)
hooksecurefunc(C_AuctionHouse, "PostItem", function(loc, duration, qty, bid, unit)
  posted(loc, duration, qty, unit, true, bid)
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
      frame.pendingPost = nil
      forget(function(p) return p == cancelled end, cancelled)
      ended(cancelled)
    end
  end
  ns.RefreshStep()
end)

-- The goods we can post here, for A.Ahead.
function A.PostsSoon()
  local ids = {}
  for _, l in ipairs(ns.Lines()) do
    if ns.ReadyToPost(l) then
      local n, loc = ns.PostingStock(l.output)
      if n > 0 and loc then ids[#ids + 1] = l.output end
    end
  end
  return ids
end

-- The part of the listings that is too small to matter: so few sell out soon.
A.FEW = 0.05
local ABSURD = 1.5 -- times the usual price: we never ask more

-- The lowest listing worth matching. A few units below our cost do not count.
-- vendor: what a vendor pays for one, when he can have them instead.
-- Nil when that would lose money, with the price we would have to match. Else also the cheapest, nil without listings.
function A.MatchPrice(line, qty, tiers, vendor)
  local floor, below, listed, lowest, cheapest = ns.Planner.Floor(line, vendor), 0, 0, nil, nil
  for _, t in ipairs(tiers) do
    listed = listed + t.qty
    if t.qty > 0 then cheapest = cheapest or t.price end
    if t.price < floor then below = below + t.qty else lowest = math.min(lowest or math.huge, math.max(floor, t.price - (t.under or 0))) end
  end
  if below >= A.FEW * math.max(qty, listed) then return nil, cheapest end
  -- Do not follow a lone absurd listing.
  local unit = math.min(lowest or line.usual, math.ceil(line.usual * ABSURD))
  if unit >= floor then return unit, cheapest end
  return nil, unit
end

-- The goods the game lets us post now: { line, id, loc, qty, status } each. Also the first that must wait, and why, by item.
local function postable()
  local out, unknown, reasons = {}, nil, {}
  local function wait(id, why)
    unknown, reasons[id], waitingSince = unknown or id, why, waitingSince or time()
    if not stuck[id] then stuck[id] = "asked" C_Item.RequestLoadItemDataByID(id) end
  end
  for _, line in ipairs(ns.Lines()) do
    local id, n, loc = line.output, 0, nil
    if ns.ReadyToPost(line) then n, loc = ns.PostingStock(id) end
    local qty = loc and n > 0 and math.min(n, line.toPost, C_AuctionHouse.GetAvailablePostCount(loc)) or 0
    if n > 0 and qty == 0 then wait(id, loc and "The game says none can be posted" or "Locked in your bags")
    elseif qty > 0 then
      local status = C_AuctionHouse.GetItemCommodityStatus(loc)
      if status == Enum.ItemCommodityStatus.Unknown then wait(id, "The game has no item data")
      else out[#out + 1] = { line = line, id = id, loc = loc, qty = qty, status = status } end
    end
  end
  return out, unknown, reasons
end

-- Asks for the prices of all goods, and waits while none is known. Nil once one is, or when all came or took too long.
-- Asking makes the game busy, so the first click still waits until all are asked, but not for their answers.
local function priceStep(goods)
  local known, rest = false, {}
  for _, g in ipairs(goods) do
    if A.Known("post", g.id) then known = true
    elseif not (priced[g.id] or silent[g.id]) then rest[#rest + 1] = g.id end
  end
  if known and A.InRun() then return end -- nothing is asked between two clicks
  for i, g in ipairs(goods) do
    if A.Known("post", g.id) then priced[g.id], silent[g.id] = true, nil
    elseif not (priced[g.id] or silent[g.id]) then
      local tiers = A.Lookup("post", g.id)
      if not A.Settled(tiers) then
        if known then
          if not A.MustCount() then A.Ahead("post", rest) end
          return
        end
        return A.CheckingStep("post", g.id, "Looking up what others ask for it now", done + i, done + #goods)
      end
      priced[g.id], silent[g.id] = tiers and true, not tiers and time() or nil
    end
  end
  running = true
end

-- What to ask for these goods. Nil when it would lose money: then they are put on hold.
local function priceOf(g, tiers)
  local vendor = ns.Sources.VendorPays(g.id) or 0
  local unit, low = A.MatchPrice(g.line, g.line.toPost, tiers, vendor)
  g.unit, g.margin = unit, ns.Planner.Net(unit or low) - g.line.unitCost
  g.from = low and "Cheapest now: " .. ns.Money(low) or "None on sale now"
  if unit then return true end
  -- A vendor pays more: no longer to post, so that he gets it.
  if vendor > ns.Planner.Least(g.line) then
    if low then ns.Sources.live[g.id] = { price = low } end
    return ns.Planner.Recheck(g.line, 0)
  end
  ns.Planner.Hold(g.line, -g.margin)
  ns.Log("held", { id = g.id, why = ns.LOSS:format(ns.Money(-g.margin)) })
end

local function offer(g, remaining)
  local line = g.line
  local each = ns.Planner.Net(g.unit) - bookedCost(line)
  local count = g.qty < line.toPost and ns.Of(g.qty, line.toPost) or g.qty
  return ns.Step("post", A.InTurn(done, remaining, ("Post %s at %s"):format(ns.Goods(count, g.id), ns.Money(g.unit))),
    function()
      A.Clicked(remaining)
      post(line, g.loc, g.qty, g.unit, g.status)
    end,
    ("Profit if all sell: %s (%s each)\n%s"):format(ns.Signed(each * g.qty, ns.Rounded), ns.Signed(each, ns.Rounded), g.from), { line = line })
end

-- Goods without a price hold up nothing, and are never posted at a guess: asked again now and then, behind all else.
local function askSilent(goods)
  local again = {}
  for _, g in ipairs(goods) do
    if silent[g.id] and not ns.Recent(silent[g.id]) then again[#again + 1], silent[g.id] = g.id, time() end
  end
  if again[1] then A.AskAgain(again) end
end
-- The line whose goods wait for a price the longest.
function A.SilentPost()
  local first
  for _, l in ipairs(ns.Lines()) do
    local at = ns.ReadyToPost(l) and silent[l.output]
    if at and (not first or at < silent[first.output]) then first = l end
  end
  return first
end

local function postStep()
  local goods, unknown, reasons = postable()
  local checking = not running and priceStep(goods)
  if checking then return checking end
  local remaining, known, old, open = 0, nil, {}, nil
  for _, g in ipairs(goods) do
    local tiers = A.Known("post", g.id)
    if tiers then
      silent[g.id] = nil -- a late answer: once it is too old, it is asked again
      if priceOf(g, tiers) then known, remaining = known or g, remaining + 1 end
    elseif not silent[g.id] then
      remaining = remaining + 1
      if priced[g.id] then old[#old + 1] = g.id else open = open or g end -- open: still on its way
    end
  end
  if known then return offer(known, remaining) end
  if open and running then -- new goods, or a late answer that got too old: nothing asks for their price any more
    running = false
    return postStep()
  end
  if open then return A.CheckingStep("post", open.id, "Looking up what others ask for it now", done + 1, done + remaining) end
  if old[1] then -- the prices of the rest are too old: ask for all of them again, together
    priced, running = {}, false
    A.AskAgain(old)
    return postStep()
  end
  newRun()
  askSilent(goods)
  if not unknown then waitingSince = nil
  elseif ns.Recent(waitingSince) then return A.CheckingStep("post", unknown, "Waiting for item data")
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
    if ns.Recent(posting.sent) then return ns.Waiting("post", posting.text) end
  end
  return postStep()
end

-- The game refused a post, but does not say which: with several on their way, the others must still count.
ns.On("AUCTION_HOUSE_POST_ERROR", function()
  if #awaited == 0 then return end
  posting, refused = nil, refused + 1
  forget(function() return false end)
  ns.Refresh()
end)

ns.On("AUCTION_MULTISELL_START", function()
  multisell = posting and posting.item and not late(posting) and posting or nil
  if multisell then multisell.sold = 0 end
end)
ns.On("AUCTION_MULTISELL_UPDATE", function(n, total)
  if n == total then multisell = nil elseif multisell then multisell.sold = n end
end)
ns.On("AUCTION_MULTISELL_FAILURE", function()
  local p = multisell
  multisell = nil
  if not p or p.left == 0 then return end
  p.left = math.min(p.left, math.max(0, p.sold - (p.qty - p.left)))
  if p.left == 0 then
    forget(function(other) return other == p end, p)
    ended(p)
  end
  ns.Refresh()
end)
