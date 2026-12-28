-- Takes back our auctions that others undercut, when posting them again still pays.
local _, ns = ...
local A = ns.Auction

local checked = {} -- auctions we looked at during this visit
A.expired = {} -- auction IDs already moved to the mail, even if a stale count still shows them
local cancelling = {} -- auctions being cancelled, until the game answers: auctionID -> { id, qty, sent, gone }
local function waiting(c) return c.sent and time() - c.sent < ns.ANSWER end
-- A cancel the game still has to answer, if any.
function A.Cancelling()
  for _, c in pairs(cancelling) do if waiting(c) then return c end end
end

-- The goods come back by mail. char.returning: how many of each, until a visit to a mailbox that leaves none there.
local function cancelled(auctionID)
  local c = cancelling[auctionID]
  if not c then return end
  cancelling[auctionID] = nil
  ns.Count("returning", c.id, c.qty)
  if not c.gone then ns.Count("listed", c.id, -c.qty) end -- now, or they count twice until our auctions are read again
end

-- Our auctions were counted again. gone: the count no longer has this one, so the answer must not lower it again.
function A.Owned(owned)
  A.owned = owned
  for _, c in pairs(cancelling) do c.gone = true end
  for _, a in ipairs(owned) do if cancelling[a.auctionID] then cancelling[a.auctionID].gone = nil end end
end

-- The answer can be lost when the Auction House closes: take a recent, unchallenged request as a yes.
-- Otherwise stop waiting, but the game can still confirm it later by ID.
function A.ForgetOwned()
  for auctionID, c in pairs(cancelling) do
    if waiting(c) then cancelled(auctionID) else c.sent = nil end
  end
  A.owned, A.expired, checked = nil, {}, {}
end
ns.On("PLAYER_LOGOUT", A.ForgetOwned) -- a /reload closes the Auction House without telling. This comes just before saving

local function expired(auctionID)
  if not (ns.at.ah and auctionID) then return end
  for i, a in ipairs(A.owned or {}) do
    if a.auctionID == auctionID then
      A.expired[auctionID], cancelling[auctionID] = true, nil
      table.remove(A.owned, i)
      ns.Count("listed", a.itemKey.itemID, -a.quantity)
      ns.Count("expired", a.itemKey.itemID, a.quantity)
      break
    end
  end
  A.Recount()
end
ns.On("AUCTION_HOUSE_AUCTIONS_EXPIRED", expired)
ns.On("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", function(kind, _, auctionID)
  if kind == Enum.AuctionHouseNotification.AuctionExpired then expired(auctionID) end
end)

-- Every cancel: ours, and those made by hand in Blizzard's list. Only of goods we posted, others are the player's own.
hooksecurefunc(C_AuctionHouse, "CancelAuction", function(auctionID)
  if A.expired[auctionID] then return end
  checked[auctionID] = true
  for _, a in ipairs(C_AuctionHouse.GetOwnedAuctions()) do
    local id = a.itemKey.itemID
    if a.auctionID == auctionID and ns.char.posted[ns.Name(id)] then
      cancelling[auctionID] = { id = id, qty = a.quantity, sent = time() }
      C_Timer.After(ns.ANSWER, ns.Refresh) -- move on even when the game never answers
    end
  end
end)

-- What one of these goods must bring back: its cost, and the deposit that a cancel loses. Nil when we do not know both.
local function costOf(id)
  local unit, deposit = ns.Mail.UnitCost(ns.Name(id)), ns.db.deposit[id]
  return unit and deposit and unit + deposit
end

-- The price to ask instead. Nil when too few are cheaper to matter, or when it would not pay.
-- The game gives the price of a running auction for one, that of a sold one for all.
local function betterPrice(auction, cost, tiers)
  local ahead, listed = 0, auction.quantity
  for _, t in ipairs(tiers) do
    listed = listed + t.qty
    if t.price < auction.buyoutAmount then ahead = ahead + t.qty end
  end
  if ahead < A.FEW * listed then return end
  local unit = A.MatchPrice({ unitCost = cost, usual = auction.buyoutAmount }, auction.quantity, tiers)
  return unit and unit < auction.buyoutAmount and ns.Planner.Net(unit) > cost and unit or nil
end

function A.CancelStep()
  local c = A.Cancelling()
  return c and ns.Step("post", "Cancelling " .. ns.Goods(c.qty, c.id) .. "...")
end

function A.RepriceStep()
  for _, a in ipairs(A.owned or {}) do
    local id = a.itemKey.itemID
    local cost = not checked[a.auctionID] and a.buyoutAmount and not a.bidder and costOf(id)
    local seen = cost and ns.Sources.Price(id)
    if seen and seen.now < a.buyoutAmount then -- the last scan tells which are worth a lookup
      local ready = A.Lookup("post", id)
      if not A.Settled(ready) then return A.CheckingStep("post", id, "Did someone undercut your auction?") end
      local unit = ready and betterPrice(a, cost, A.live.tiers)
      if unit and C_AuctionHouse.CanCancelAuction(a.auctionID) and C_AuctionHouse.GetCancelCost(a.auctionID) == 0 then
        return ns.Step("post", ("Cancel %s to repost at %s"):format(ns.Goods(a.quantity, id), ns.Money(unit)), function()
          C_AuctionHouse.CancelAuction(a.auctionID)
        end, ("Undercut: you ask %s. Still earns %s each after the lost deposit"):format(
          ns.Money(a.buyoutAmount), ns.Money(ns.Planner.Net(unit) - cost)))
      end
      checked[a.auctionID] = true
    end
  end
end

-- The game answers our own cancel with 0 instead of the auction: that is the oldest one that waits, else one given up before.
local function oldest()
  local first, best
  for auctionID, c in pairs(cancelling) do
    local rank = waiting(c) and c.sent or math.huge
    if not first or rank < best then first, best = auctionID, rank end
  end
  return first
end
ns.On("AUCTION_CANCELED", function(auctionID)
  if auctionID == 0 then auctionID = oldest() end
  if auctionID then cancelled(auctionID) end
  ns.Refresh()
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
ns.On("AUCTION_HOUSE_SHOW_ERROR", function()
  for _, c in pairs(cancelling) do c.sent = nil end -- no auction ID: stop waiting without discarding a real cancel
end)
