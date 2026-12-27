-- Shows planned materials in the Auction House window.
local _, ns = ...
local A = ns.Auction

-- All materials still to buy, in Blizzard's own list. What the player buys there is counted by the purchase hooks.
function A.Shop()
  if not ns.at.ah or ns.Core.Scanning() then return end
  local keys = {}
  for _, s in ipairs(A.Shortages()) do
    if #keys < 100 then keys[#keys + 1] = ns.Sources.ItemKey(s.id) end -- the most the game takes
  end
  if #keys == 0 then return end
  AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
  C_AuctionHouse.SearchForItemKeys(keys, {})
end
