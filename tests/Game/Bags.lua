-- Simulates item info, inventory, bag slots.
local G, none = ...

function G.add(id, n) G.bag[id] = (G.bag[id] or 0) + n G.fire("BAG_UPDATE_DELAYED") end

return function()
  C_Item = { GetItemNameByID = function(id) return "Item" .. id end, GetItemCount = function(id, bank) id = tonumber(id) or tonumber(id:match("%d+$")) return (G.bag[id] or 0) + (bank and G.bank[id] or 0) end,
    GetItemIconByID = function() return 1 end, GetItemQualityByID = function(id) return id == 3 and 3 or 1 end, RequestLoadItemDataByID = none,
    GetItemInfoInstant = function(item)
      local id = tonumber(item) or tonumber(item:match("^Item(%d+)$"))
      return id, nil, nil, nil, nil, G.items[id] and 4 or 7
    end,
    GetDetailedItemLevelInfo = function(id) if G.levels[id] == nil then return 1 end return G.levels[id] or nil end,
    GetItemInfo = function() return unpack({ [1] = "x", [2] = "link", [11] = G.sells, [14] = G.bind }, 1, 14) end }
  NUM_TOTAL_EQUIPPED_BAG_SLOTS = 0
  NUM_BAG_SLOTS, G.slots = 4, 1000 -- empty slots in the backpack. The other bags take herbs only
  C_Item.GetItemMaxStackSizeByID = function() return G.stack end
  G.family, G.cast = {}, 0 C_Item.GetItemFamily = function(id) return G.family[id] or 0 end
  bit = bit or { band = function(a, b)
    local both, place = 0, 1
    while a > 0 and b > 0 do
      if a % 2 == 1 and b % 2 == 1 then both = both + place end
      a, b, place = math.floor(a / 2), math.floor(b / 2), place * 2
    end
    return both
  end }
  C_Container = { GetContainerNumFreeSlots = function(b) return b == 0 and G.slots or 9, b == 0 and 0 or 32 end, GetContainerNumSlots = function() return 30 end, -- item N lies in slot N
    GetContainerItemInfo = function(_, s) if (G.bag[s] or 0) > 0 then return { itemID = s, stackCount = G.bag[s], isBound = G.bound[s], isLocked = G.locked[s] } end end }
  ItemLocation = { CreateFromBagAndSlot = function(_, _, s) return { id = s } end }
end
