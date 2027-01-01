-- Shows planned materials in the Auction House window.
local _, ns = ...
local A = ns.Auction

local MOST = 100 -- items in one search by key. More can disconnect the player

-- The Auction House lists gear by item level. Other goods have none. Nil while the level of gear is loading.
local function itemKey(id)
  local class = select(6, C_Item.GetItemInfoInstant(id))
  local gear = class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor
  local level = not gear and 0 or C_Item.GetDetailedItemLevelInfo(id)
  return level and C_AuctionHouse.MakeItemKey(id, level)
end

-- The materials still to buy, in Blizzard's own list, which knows no price limits: we say which cost too much.
-- What the player buys there is counted by the purchase hooks.
function A.Shop()
  if not ns.at.ah or ns.Core.Scanning() then return end
  local keys = {}
  for _, s in ipairs(A.Shortages()) do
    local seen, limit = ns.Sources.Price(s.id), ns.BuyLimit(s)
    if seen and seen.now > limit then
      ns.Say(("%s cost %s in the last scan, above your limit of %s. I only buy it within that limit."):format(
        ns.Name(s.id), ns.Money(seen.now), ns.Money(limit)))
    end
    if #keys == MOST then
      ns.Say(("The list shows the first %d materials. Click again when you have bought some."):format(MOST))
      break
    end
    local key = itemKey(s.id)
    if key then keys[#keys + 1] = key
    else ns.Say(ns.Name(s.id) .. " is not in the list yet, as the game is still loading it. Click again in a moment.") end
  end
  if #keys == 0 then return end
  AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
  C_AuctionHouse.SearchForItemKeys(keys, {})
end
