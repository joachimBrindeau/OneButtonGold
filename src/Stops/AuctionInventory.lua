-- Counts the player's auctions.
local _, ns = ...
local A = ns.Auction

local recount -- our running auctions must be counted again: "ask" for them, then "read" the answer
function A.Recount() recount = "ask" end

-- Our running auctions, so that a new plan does not make the same goods again. Sold ones no longer count.
-- A notification: such as a sale.
ns.On("AUCTION_HOUSE_AUCTION_CREATED AUCTION_CANCELED AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", A.Recount)
ns.On("OWNED_AUCTIONS_UPDATED", function() recount = recount or "read" end)
function A.CountListed()
  if recount == "ask" and C_AuctionHouse.IsThrottledMessageSystemReady() then
    recount = nil
    C_AuctionHouse.QueryOwnedAuctions({})
  elseif recount == "read" and C_AuctionHouse.HasFullOwnedAuctionResults() then -- until then the old count stays
    recount = nil
    local listed, sold, owned = {}, {}, {}
    for _, a in ipairs(C_AuctionHouse.GetOwnedAuctions()) do
      local id = a.itemKey.itemID
      if a.status == Enum.AuctionStatus.Active then
        listed[id], owned[#owned + 1] = (listed[id] or 0) + a.quantity, a
      else sold[#sold + 1] = a end
    end
    ns.char.listed, A.owned = listed, owned
    if not ns.Mail.CountSold(sold) then recount = "read" end
  end
end
