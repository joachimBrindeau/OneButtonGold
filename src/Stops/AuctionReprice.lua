-- Takes back our auctions that others undercut, when posting them again still pays.
local _, ns = ...
local A = ns.Auction

local checked = {} -- auctions we looked at during this visit
local cancelling -- the auction being cancelled, until the game answers: { auctionID, id, qty, sent }
function A.ForgetOwned() A.owned, checked, cancelling = nil, {}, nil end

-- What one of these goods must bring back: its cost, and the deposit that a cancel loses. Nil when we do not know both.
local function costOf(id)
  local posted, deposit = ns.char.posted[ns.Name(id)], ns.db.deposit[id]
  return posted and deposit and posted.cost / posted.qty + deposit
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

function A.RepriceStep()
  if cancelling and time() - cancelling.sent < ns.ANSWER then
    return ns.Step("post", "Cancelling " .. ns.Goods(cancelling.qty, cancelling.id) .. "...")
  end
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
          checked[a.auctionID], cancelling = true, { auctionID = a.auctionID, id = id, qty = a.quantity, sent = time() }
          C_AuctionHouse.CancelAuction(a.auctionID)
          C_Timer.After(ns.ANSWER, ns.Refresh) -- move on even when the game never answers
        end, ("Undercut: you ask %s. Still earns %s each after the lost deposit"):format(
          ns.Money(a.buyoutAmount), ns.Money(ns.Planner.Net(unit) - cost)))
      end
      checked[a.auctionID] = true
    end
  end
end

-- The goods come back by mail. char.returning: how many of each, until a visit to a mailbox that leaves none there.
ns.On("AUCTION_CANCELED", function(auctionID)
  if not cancelling or cancelling.auctionID ~= auctionID then return end
  local back = ns.char.returning
  back[cancelling.id] = (back[cancelling.id] or 0) + cancelling.qty
  local listed = (ns.char.listed[cancelling.id] or 0) - cancelling.qty -- now, or they count twice until our auctions are read again
  ns.char.listed[cancelling.id] = listed > 0 and listed or nil
  cancelling = nil
  ns.Refresh()
end)
ns.On("AUCTION_HOUSE_SHOW_ERROR", function() cancelling = nil end)
ns.On("MAIL_CLOSED", function()
  local back = ns.char.returning
  for id, n in pairs(back) do
    local left = math.min(n, ns.Mail.Cancelled(id))
    back[id] = left > 0 and left or nil
  end
end)
