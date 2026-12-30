-- Counts the player's auctions.
local _, ns = ...
local A = ns.Auction

local owned = {}
local removed = {} -- auctions moved to mail that a stale snapshot may still show
function A.OwnedAuctions() return owned end -- read only
function A.WasRemoved(auctionID) return removed[auctionID] end
function A.ForgetOwned() owned, removed = {}, {} end

function A.RemoveOwned(auctionID)
  removed[auctionID] = true
  ns.char.undercut[auctionID] = nil
  for i, a in ipairs(owned) do
    if a.auctionID == auctionID then return table.remove(owned, i) end
  end
end

local recount -- our running auctions must be counted again: "ask" for them, wait once "asked", then "read" the answer
local since = 0 -- when this visit first needed a new count
local sent -- the last query, separate from the planning deadline
local dirty -- something changed while the last query was out; its answer cannot be counted
function A.Recount(fresh)
  if fresh or not recount then since = time() end
  if not fresh and sent and (recount == "asked" or recount == "read" and not C_AuctionHouse.HasFullOwnedAuctionResults()) then
    dirty = true
  else
    recount, sent, dirty = "ask", nil, nil
  end
end
-- True while that count still has to be asked for: it goes before prices we only need later.
function A.MustCount() return recount == "ask" or dirty == true end
-- True while the game still has to answer: that count, or a cancel.
function A.CountPending()
  return A.Cancelling() ~= nil or recount == "asked" or recount == "read" and not C_AuctionHouse.HasFullOwnedAuctionResults()
end
-- Neither a throttled request nor a missing answer blocks planning forever. Goods being cancelled are in no count yet.
function A.Counted() return not A.Cancelling() and (not recount or not ns.Awaiting(since)) end

-- Average proceeds per listed unit, before any deposit refund. Active auction quotes and new posts are gross.
local function addListing(listed, asked, id, qty, unit)
  local n = listed[id] or 0
  asked[id] = ((asked[id] or 0) * n + ns.Planner.Net(unit or 0) * qty) / (n + qty)
  listed[id] = n + qty
end
function A.CountPost(id, qty, unit) addListing(ns.char.listed, ns.char.asked, id, qty, unit) end

-- Our running auctions, so that a new plan does not make the same goods again. Sold ones no longer count.
-- A notification: such as a sale. AuctionReprice does it for a cancel, when needed.
ns.On("AUCTION_HOUSE_AUCTION_CREATED AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", function() A.Recount() end)
ns.On("OWNED_AUCTIONS_UPDATED", function() if recount ~= "ask" then recount = "read" end end)
function A.CountListed()
  if recount and A.InRun() then since = time() end -- asked after its last click, and the plan still waits for it
  -- A click goes first, but not for ever. The plan of a new visit needs the count now.
  local later = A.InRun() or A.Offers() and ns.Core.arrived ~= "new" and ns.Awaiting(since)
  local complete = recount == "read" and C_AuctionHouse.HasFullOwnedAuctionResults()
  if (recount == "ask" or dirty and complete or recount and not complete and sent and not ns.Awaiting(sent))
    and not (ns.Core.Scanning() or later) and C_AuctionHouse.IsThrottledMessageSystemReady() then
    recount, sent, dirty = "asked", time(), nil
    C_AuctionHouse.QueryOwnedAuctions({})
  end
  if not dirty and recount == "read" and C_AuctionHouse.HasFullOwnedAuctionResults() then -- until then the old count stays
    recount = nil
    local listed, sold, active, asked = {}, {}, {}, {}
    for _, a in ipairs(C_AuctionHouse.GetOwnedAuctions()) do
      local id = a.itemKey.itemID
      if not removed[a.auctionID] then
        if a.status == Enum.AuctionStatus.Active then
          addListing(listed, asked, id, a.quantity, a.buyoutAmount or a.bidAmount)
          active[#active + 1] = a
        else sold[#sold + 1] = a end
      end
    end
    ns.char.listed, ns.char.asked = listed, asked
    owned = active
    A.UpdateCancels(owned, sold)
    if not ns.Ledger.CountSold(sold) then recount = "read" end
    ns.Refresh() -- what waited for the count goes on
  end
end
