-- Simulates merchant inventory, prices, purchases.
local G = ...

function G.meetMerchant() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") end

return function()
  G.gossip = {}
  Enum.GossipOptionStatus = { Available = 0, Unavailable = 1 }
  IsShiftKeyDown = function() return G.shift end
  C_GossipInfo = {
    GetOptions = function() return G.gossip end,
    GetNumAvailableQuests = function() return G.offeredQuests or 0 end,
    GetNumActiveQuests = function() return G.activeQuests or 0 end,
    ForceGossip = function() return G.forceGossip end,
    SelectOptionByIndex = function(index, text, confirmed)
      assert(text == nil and confirmed == nil, "only open the shop")
      G.selectedGossip = index
      G.fire("MERCHANT_SHOW")
    end,
  }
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
  -- What a vendor can give back: { id, quantity } each. The goods come later, by G.add.
  G.buyback = {}
  C_MerchantFrame.GetBuybackItemID = function(i) return G.buyback[i] and G.buyback[i][1] end
  GetBuybackItemInfo = function(i) local b = G.buyback[i] if b then return "Item" .. b[1], 1, b[2] * G.sells, b[2] end end
  BuybackItem = function(i) G.gold = G.gold - G.buyback[i][2] * G.sells end
  -- costs: { id, quantity, name of the currency, nil for an item } each, for a whole stack
  MAX_ITEM_COST = 3
  GetMerchantItemCostInfo = function(i)
    local g = G.goods[i]
    return g.costCount or (g.costs and #g.costs or 1)
  end
  GetMerchantItemCostItem = function(i, n)
    local cost = (G.goods[i].costs or { { 3402, 1, "Token" } })[n]
    if cost then return 1, cost[2], G.goods[i].unloaded and "" or (cost[3] and "currency:" or "item:") .. cost[1], cost[3] end
  end
  C_CurrencyInfo = { GetCurrencyInfo = function() end }
  C_CurrencyInfo.GetCurrencyIDFromLink = function(link) return tonumber(link:match("^currency:(%d+)")) or 0 end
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
