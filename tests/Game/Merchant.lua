-- Simulates merchant inventory, prices, purchases.
local G = ...

return function()
  local filter = 1 -- not all goods, as the game may start
  LE_LOOT_FILTER_ALL = 0
  GetMerchantFilter = function() return filter end SetMerchantFilter = function(f) filter = f end
  GetMerchantNumItems = function() return #G.goods end
  GetMerchantItemID = function(i) return G.goods[i].id end
  GetMerchantItemMaxStack = function() return 20 end
  C_MerchantFrame = { GetItemInfo = function(i) -- the price is for a whole stack
    local g = G.goods[i]
    return { price = g.price * (g.stack or 1), stackCount = g.stack or 1, numAvailable = g.stock,
      hasExtendedCost = g.extended, isPurchasable = not g.forbidden }
  end }
  ERR_INV_FULL, ERR_BAG_FULL, ERR_NOT_ENOUGH_MONEY, ERR_ITEM_MAX_COUNT = "Inventory is full.", "Bag full", "Not enough money", "Too many"
  ERR_PURCHASE_LEVEL_TOO_LOW = "You must reach level %d to purchase that item."
  BuyMerchantItem = function(i, n)
    local g = G.goods[i]
    n = n or g.stack or 1 -- one pack
    if g.refused then return G.fire("UI_ERROR_MESSAGE", 1, g.refused) end
    G.gold = G.gold - n * g.price
    if g.stock > 0 then g.stock = g.stock - n end
    if not G.slow then G.add(g.id, n) end
  end
end
