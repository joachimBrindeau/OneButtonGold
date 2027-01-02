-- Takes back our auctions that others undercut, when posting them again still pays.
local _, ns = ...
local A = ns.Auction

local checked = {} -- when we looked at each auction during this visit
-- Auctions being cancelled, until the game answers: auctionID -> { id, qty, ours, sent, order, gone, sold }. ours: goods we posted.
-- sold: a count showed it sold, so the cancel can only be refused.
-- sent: nil once refused, or when the Auction House closed long after. order: several can be sent in one second.
local cancelling = {}
local cancels = 0
local priced = {} -- auctions whose price came for this run. It may be too old by their turn
local done = 0 -- how many cancels this run sent
local checkingSince -- one wait for all the prices of this run
local function newRun() priced, done, checkingSince = {}, 0, nil end
local assumed = {} -- requests counted as done because the Auction House closed: their answer can still come
local function waiting(c) return ns.Recent(c.sent) end
-- The game does not name the auction when it answers our own cancel (it says 0) or refuses one: that is the oldest one
-- that waits. test: which of these requests count.
local function oldest(requests, test)
  local first
  for auctionID, c in pairs(requests) do
    if test(c) and (not first or c.order < requests[first].order) then first = auctionID end
  end
  return first
end
-- The oldest cancel the game still has to answer, if any.
function A.Cancelling() return cancelling[oldest(cancelling, waiting)] end
-- True when the game named another auction while we wait, or its answer can be for an older cancel: only a count tells whether
-- ours is gone, so that one cannot wait.
function A.CancelUnclear()
  local c = A.Cancelling()
  return c ~= nil and (c.unclear or c.ambiguous) == true
end

-- The goods come back by mail. char.returning: how many of each, until a visit to a mailbox that leaves none there.
local function cancelled(auctionID)
  local c = cancelling[auctionID]
  if not c then return end
  cancelling[auctionID] = nil
  A.RemoveOwned(auctionID)
  ns.char.undercut[auctionID] = nil
  if c.ours then ns.Count("returning", c.id, c.qty) end -- others are the player's own
  if not c.gone then ns.Count("listed", c.id, -c.qty) end -- now, or they count twice until our auctions are read again
end

-- Our auctions were counted again. gone: the count no longer has this one, so the answer must not lower it again.
function A.UpdateCancels(owned, sold)
  for _, c in pairs(cancelling) do c.gone = true end
  local before = ns.char.undercut
  ns.char.undercut = {}
  for _, a in ipairs(owned) do
    ns.char.undercut[a.auctionID] = before[a.auctionID]
    if cancelling[a.auctionID] then cancelling[a.auctionID].gone = nil end
  end
  for _, a in ipairs(sold) do
    local c = cancelling[a.auctionID]
    if c then c.sold, c.unclear = true, nil end
    if c and c.ambiguous then cancelling[a.auctionID] = nil end
  end
  for auctionID, c in pairs(cancelling) do
    local unsure = c.ambiguous or c.unclear
    if unsure and c.gone then
      if c.unclear then assumed[auctionID] = c end -- its own answer can still come
      cancelled(auctionID)
    elseif not waiting(c) then c.ambiguous = nil
    elseif unsure then -- this count can be older than the cancel: look again, but not at every answer
      C_Timer.After(1, function() if cancelling[auctionID] == c and waiting(c) then A.Recount() A.Look() end end)
    end
  end
end

-- The answer can be lost when the Auction House closes: take a recent, unchallenged request as a yes.
-- Otherwise stop waiting, but the game can still confirm it later by ID.
function A.FinishCancels()
  for auctionID, c in pairs(cancelling) do
    if waiting(c) and not (c.ambiguous or c.sold) then assumed[auctionID] = c cancelled(auctionID)
    else c.sent, c.unclear = nil, nil end -- by the next visit it can be gone because it sold
  end
  A.ForgetOwned()
  checked = {}
  newRun()
end
ns.On("PLAYER_LOGOUT", A.FinishCancels) -- a /reload closes the Auction House without telling. This comes just before saving

local function expired(auctionID)
  ns.char.undercut[auctionID or 0] = nil
  if not (ns.at.ah and auctionID) then return end
  local a = A.RemoveOwned(auctionID)
  if a then
    cancelling[auctionID] = nil
    ns.Count("listed", a.itemKey.itemID, -a.quantity)
    ns.Count("expired", a.itemKey.itemID, a.quantity)
  end
  A.Recount()
end
ns.On("AUCTION_HOUSE_AUCTIONS_EXPIRED", expired)
ns.On("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", function(kind, _, auctionID)
  ns.char.undercut[auctionID or 0] = nil -- such as sold, also away from the Auction House
  if kind == Enum.AuctionHouseNotification.AuctionExpired then expired(auctionID) end
end)

-- Every cancel: ours, and those made by hand in Blizzard's list. Of the player's own goods too, or their answer would
-- count for one of ours.
hooksecurefunc(C_AuctionHouse, "CancelAuction", function(auctionID)
  if A.WasRemoved(auctionID) then return end
  checked[auctionID] = time()
  for _, a in ipairs(C_AuctionHouse.GetOwnedAuctions()) do
    local id = a.itemKey.itemID
    if a.auctionID == auctionID then
      cancels = cancels + 1
      cancelling[auctionID] = { id = id, qty = a.quantity, ours = ns.char.posted[ns.Name(id)] ~= nil, sent = ns.Asked(), order = cancels }
      if ns.char.undercut[auctionID] then ns.char.undercut[auctionID].sent = time() end
    end
  end
end)

-- What one of these goods must bring back: its cost or what a vendor pays, and the deposit that a cancel loses. Nil when we do not know all of it.
local function costOf(id)
  local name = ns.Name(id)
  local unit, deposit = ns.Ledger.UnitCost(name), ns.Ledger.PostingDeposit(name)
  if unit == 0 and not ns.Core.Cleans() then return end -- loot that came back would only fill the bags
  local least = ns.Sources.VendorPays(id) -- can still be loading
  return unit and deposit and least and math.max(unit, least) + deposit or nil
end

-- Whether selling all of it at this price is worth the time to cancel, collect and post it, at what the plan earns.
local function worthTime(unit, qty)
  local terms, T = (ns.char.plan or {}).lessonTerms or {}, ns.Time
  return ns.Planner.Net(unit) * qty > (terms.pace or 0) * (T.Pace("cancel") + T.Pace("collect") + T.Pace("post"))
end

-- The price to ask instead. Nil when too few are cheaper to matter, or when it would not pay, also for our time, or not be free to cancel.
-- The game gives the price of a running auction for one, that of a sold one for all.
local function betterPrice(auction, cost, tiers)
  if not C_AuctionHouse.CanCancelAuction(auction.auctionID) or C_AuctionHouse.GetCancelCost(auction.auctionID) ~= 0 then return end
  local ahead, listed = 0, auction.quantity
  for _, t in ipairs(tiers) do
    listed = listed + t.qty
    if t.price < auction.buyoutAmount then ahead = ahead + t.qty end
  end
  if ahead < A.FEW * listed then return end
  local unit = A.MatchPrice({ unitCost = cost, usual = auction.buyoutAmount }, auction.quantity, tiers)
  return unit and unit < auction.buyoutAmount and ns.Planner.Net(unit) > cost
    and worthTime(unit, auction.quantity) and unit or nil
end

function A.CancelStep()
  local c = A.Cancelling()
  return c and ns.Waiting("cancel", "Cancelling " .. ns.Goods(c.qty, c.id))
end

-- What an auction must bring back when it is worth a lookup: the last scan saw a lower price, and we did not look since.
local function suspect(a)
  if ns.db.keepUndercut then return end
  local at, id, c = checked[a.auctionID], a.itemKey.itemID, cancelling[a.auctionID]
  if c and waiting(c) or ns.Core.Passed(a.auctionID) then return end
  if at and at >= (ns.char.scanned or 0) or not a.buyoutAmount or a.bidder then return end
  local seen = ns.Sources.Price(id)
  return seen and seen.now < a.buyoutAmount and costOf(id) or nil
end

-- The goods whose auctions we look at next, for A.Ahead.
function A.RepricesSoon()
  local ids = {}
  for _, a in ipairs(A.OwnedAuctions()) do if suspect(a) then ids[#ids + 1] = a.itemKey.itemID end end
  return ids
end

-- The better price by the listings of now, kept in char.undercut for ns.ToCancel.
local function check(a, cost, tiers)
  local unit = tiers and betterPrice(a, cost, tiers)
  ns.char.undercut[a.auctionID] = unit and { id = a.itemKey.itemID, qty = a.quantity, asked = a.buyoutAmount, unit = unit,
    ends = a.timeLeftSeconds and time() + a.timeLeftSeconds } or nil
  return unit
end

-- Some of these goods sold or expired, and the mail does not tell which auction: we no longer know.
function A.ForgetUndercut(id)
  for auctionID, u in pairs(ns.char.undercut) do if u.id == id then ns.char.undercut[auctionID] = nil end end
end

local function offer(a, unit, cost, remaining)
  local id = a.itemKey.itemID
  return ns.Step("cancel", A.InTurn(done, remaining, ("Cancel %s to repost at %s"):format(ns.Goods(a.quantity, id), ns.Money(unit))), function()
    done = done + 1
    A.Clicked(remaining)
    C_AuctionHouse.CancelAuction(a.auctionID)
  end, ("Undercut: you ask %s. Still earns %s each after the lost deposit"):format(
    ns.Money(a.buyoutAmount), ns.Money(ns.Planner.Net(unit) - cost)), { pass = a.auctionID })
end

function A.RepriceStep()
  local remaining, first, old, open = 0, nil, {}, {}
  for _, a in ipairs(A.OwnedAuctions()) do
    local id, cost = a.itemKey.itemID, suspect(a)
    local tiers = cost and A.Known("post", id)
    if tiers then
      priced[a.auctionID] = true
      local unit = check(a, cost, tiers)
      if unit then
        remaining, first = remaining + 1, first or { a, unit, cost }
      else checked[a.auctionID] = time() end
    elseif cost and priced[a.auctionID] then old[#old + 1], remaining = id, remaining + 1
    elseif cost then open[#open + 1] = a
    else check(a) end -- no longer undercut, as far as we know
  end
  if open[1] then -- those without a price yet hold up only themselves
    checkingSince = checkingSince or time()
    if ns.Recent(checkingSince) then
      local looked, ids = 0, {}
      for i, a in ipairs(open) do ids[i] = a.itemKey.itemID end
      if not (first and A.InRun()) then
        A.Lookup("post", ids[1])
        if not A.MustCount() then A.Ahead("post", ids) end
      end
      if first then return offer(first[1], first[2], first[3], remaining + #open) end
      for _ in pairs(priced) do looked = looked + 1 end
      return A.CheckingStep("cancel", ids[1], "Did someone undercut your auction?",
        looked + 1, looked + #open)
    end
    for _, a in ipairs(open) do check(a) checked[a.auctionID] = time() end -- no answer: leave them on sale
  end
  checkingSince = nil
  if first then return offer(first[1], first[2], first[3], remaining) end
  if old[1] then -- the prices of the rest are too old: ask for all of them again, together
    priced = {}
    A.AskAgain(old)
    return A.RepriceStep()
  end
  newRun()
end

-- The game tells of a cancel twice: with AUCTION_CANCELED, and with the notification behind "Auction canceled." in the chat.
-- Either can come late or not at all. The first one answers, so only the kind that is ahead counts.
local told = { event = 0, notice = 0 }
local function first(kind)
  local answers = math.max(told.event, told.notice)
  told[kind] = told[kind] + 1
  return told[kind] > answers
end
local function answered(auctionID)
  local named = auctionID ~= 0
  if auctionID == 0 then
    for id, c in pairs(assumed) do if not waiting(c) then assumed[id] = nil end end
    auctionID = oldest(assumed, waiting)
    local nextID = oldest(cancelling, function(c) return waiting(c) and not c.sold end)
    -- The older answer could be lost instead of late. Only a fresh count can settle the newer request without another reply.
    if auctionID and nextID then cancelling[nextID].ambiguous = true end
    -- Else one that got no answer in time, else one refused, as that error was about something else.
    auctionID = auctionID or nextID or oldest(cancelling, function(c) return c.sent and not c.sold end) or oldest(cancelling, function(c) return not c.sold end)
  end
  if auctionID then assumed[auctionID] = nil end
  local c = cancelling[auctionID or 0]
  local other = named and not c and A.Cancelling()
  if other then other.unclear = true end
  -- We know what changed when it answers a cancel we wait for. Reading our auctions again would only hold up the next one.
  if not c or not (named or waiting(c)) then A.Recount() end
  if auctionID then cancelled(auctionID) end
  ns.Refresh()
end
ns.On("AUCTION_CANCELED", function(auctionID)
  local ours = auctionID == 0 or cancelling[auctionID] or assumed[auctionID] -- others were sold or bid on
  if not ours or first("event") or auctionID ~= 0 then answered(auctionID) end
end)
ns.On("AUCTION_HOUSE_SHOW_NOTIFICATION", function(kind)
  if kind == Enum.AuctionHouseNotification.AuctionRemoved and first("notice") then answered(0) end
end)
function A.CollectedCancel(id, qty)
  if ns.char.returning[id] then return end -- the mail may belong to a cancel already counted
  local match -- mail has no auction ID, so require a unique match that the owned count no longer shows
  for auctionID, c in pairs(cancelling) do
    if c.id == id and (match or not c.gone or c.qty ~= qty) then return end
    if c.id == id then match = auctionID end
  end
  if match then cancelling[match] = nil end
end
-- The errors that refuse a cancel, as TradeSkillMaster found. Others are about a purchase, a post or a favorite.
ns.On("AUCTION_HOUSE_SHOW_ERROR", function(why)
  local E = Enum.AuctionHouseError
  local auctionID = (why == E.ItemNotFound or why == E.NotEnoughMoney or why == E.DatabaseError) and oldest(cancelling, waiting)
  if not auctionID then return end
  if ns.char.undercut[auctionID] then ns.char.undercut[auctionID].sent = nil end
  cancelling[auctionID].sent = nil -- not forgotten: the error may still be about something else
  cancelling[auctionID].ambiguous = nil
  A.Recount() -- it may have sold
  ns.Refresh()
end)
