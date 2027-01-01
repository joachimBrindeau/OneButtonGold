-- Shows planned materials in the Auction House window.
local _, ns = ...
local A = ns.Auction

local MOST = 100 -- items in one search by key. More can disconnect the player

-- The Auction House lists gear by item level. Other goods have none.
local function itemKey(id)
  local class = select(6, C_Item.GetItemInfoInstant(id))
  local gear = class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor
  return C_AuctionHouse.MakeItemKey(id, gear and C_Item.GetDetailedItemLevelInfo(id) or 0)
end

-- The materials still to buy, in Blizzard's own list, which knows no price limits: we say which cost too much.
-- What the player buys there is counted by the purchase hooks.
function A.Shop()
  if not ns.at.ah or ns.Core.Scanning() then return end
  local keys = {}
  for _, s in ipairs(A.Shortages()) do
    local seen, limit = ns.Sources.Price(s.id), ns.BuyLimit(s)
    if seen and seen.now > limit then
      ns.Say(("%s cost %s in the last scan, above my limit of %s. I only buy it within that limit."):format(
        ns.Name(s.id), ns.Money(seen.now), ns.Money(limit)))
    end
    if #keys == MOST then
      ns.Say(("The list shows the first %d materials. Click again when you have bought some."):format(MOST))
      break
    end
    keys[#keys + 1] = itemKey(s.id)
  end
  if #keys == 0 then return end
  AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
  C_AuctionHouse.SearchForItemKeys(keys, {})
end
