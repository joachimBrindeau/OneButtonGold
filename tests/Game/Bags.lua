-- Simulates item info, inventory, bag slots.
local G, none = ...

function G.add(id, n)
  local before = G.bag[id] or 0
  if G.trackSlots then -- opt in when the order of inventory changes affects free backpack space
    G.slots = G.slots + math.ceil(before / G.stack) - math.ceil((before + n) / G.stack)
  end
  G.bag[id] = before + n G.fire("BAG_UPDATE_DELAYED")
end
-- How many in the bags are not soulbound. G.bound: how many are, or true for all.
function G.unbound(id) return G.bound[id] == true and 0 or math.max(0, (G.bag[id] or 0) - (G.bound[id] or 0)) end

return function()
  -- By item. quality: 0 is poor. suffix: of random gear. quest, sets: true for a quest item, or one in an equipment set.
  -- bankBound: true when what lies in the bank is soulbound.
  G.quality, G.suffix, G.quest, G.sets, G.bankBound = {}, {}, {}, {}, {}
  Enum.ItemQuality = Enum.ItemQuality or { Poor = 0 }
  Enum.ItemBind = Enum.ItemBind or { OnAcquire = 1, Quest = 4 }
  local function quality(id) return G.quality[id] or id == 3 and 3 or 1 end
  local function stack(id, n, bound)
    return { itemID = id, stackCount = n, isBound = bound, isLocked = G.locked[id], quality = quality(id), hyperlink = "|h[Item" .. id .. (G.suffix[id] or "") .. "]|h" }
  end
  C_Item = { GetItemID = function(loc) return loc.id end, GetItemNameByID = function(id) return "Item" .. id end, GetItemCount = function(id, bank) id = tonumber(id) or tonumber(id:match("%d+$")) return (G.bag[id] or 0) + (bank and G.bank[id] or 0) end,
    GetItemIconByID = function() return 1 end, GetItemQualityByID = quality, RequestLoadItemDataByID = none,
    GetItemClassInfo = function(class) return class == Enum.ItemClass.Recipe and "Recipe" or "Class" .. class end,
    GetItemInfoInstant = function(item)
      local id = tonumber(item) or tonumber(item:match("^Item(%d+)$") or item:match("^item:(%d+)"))
      if not id then return end
      if G.bags[id] then return id, nil, "Bag", nil, nil, 1, 0 end
      if G.ns and (G.ns.Published.recipes or {})[id] then return id, nil, nil, nil, nil, Enum.ItemClass.Recipe end
      return id, nil, nil, nil, nil, G.items[id] and 4 or 7
    end,
    GetDetailedItemLevelInfo = function(id) if G.levels[id] == nil then return 1 end return G.levels[id] or nil end,
    GetItemInfo = function() return unpack({ [1] = "x", [2] = "link", [11] = G.sells, [14] = G.bind }, 1, 14) end }
  C_Item.GetItemLocation = function(guid)
    local g = G.gear[guid] -- bag: where it lies, when it is not worn
    return g and { guid = guid, IsEquipmentSlot = function() return not g.bag end, GetBagAndSlot = function() return g.bag, 1 end } or nil
  end
  C_Item.IsBound = function(loc) return G.gear[loc.guid].bound end
  C_Item.GetItemLink = function(loc) return ("|Hitem:50:%s:::|h[%s]|h"):format(G.gear[loc.guid].enchant or "", loc.guid) end
  NUM_TOTAL_EQUIPPED_BAG_SLOTS = 0
  CONTAINER_SLOTS, G.bags, G.worn = "%d Slot %s", {}, {} -- bags: slots by item. worn: slots of the bags for all goods, by place
  C_Item.EquipItemByName = none -- nothing in Blizzard's UI wears a bag with it
  -- A bag is worn from the cursor, but never in place of the one it lies in. G.lies: the bag an item is in, when not the backpack.
  local held
  G.lies = {}
  ClearCursor = function() held = nil end
  PutItemInBag = function(place)
    local id = held
    if not id or (G.lies[id] or 0) == place - 30 then return id ~= nil end
    held, G.bag[id], G.worn[place - 30] = nil, G.bag[id] - 1, G.bags[id]
    G.fire("BAG_UPDATE_DELAYED")
    return true
  end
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
  -- At a vendor this sells the stack, elsewhere it uses it.
  G.vendored = {}
  local function sell(_, s) G.vendored[#G.vendored + 1] = { s, G.bag[s] } G.gold = G.gold + G.bag[s] * G.sells G.add(s, -G.bag[s]) end
  -- The bank has one tab, 6: item N lies in slot N, all of it in one stack. Taken goods leave it when the game answers.
  C_Bank = { FetchPurchasedBankTabIDs = function() return { 6 } end }
  local function use(b, s)
    if b ~= 6 then return sell(b, s) end
    local n = G.bank[s] G.bank[s] = nil G.add(s, n)
  end
  local function pickup(b, s)
    if held then
      assert(not C_Container.GetContainerItemInfo(b, s), "only into an empty slot")
      G.lies[held], held = b, nil
      return G.fire("BAG_UPDATE_DELAYED")
    end
    held = assert(C_Container.GetContainerItemInfo(b, s), "nothing there").itemID
  end
  C_Container = { UseContainerItem = use, PickupContainerItem = pickup, ContainerIDToInventoryID = function(b) return 30 + b end,
    GetContainerNumFreeSlots = function(b) return b == 0 and G.slots or G.worn[b] and 0 or 9, (b == 0 or G.worn[b]) and 0 or 32 end, GetContainerNumSlots = function(b) return b == 6 and 98 or G.worn[b] or 30 end, -- item N lies in slot N
    -- Soulbound ones lie ten slots further.
    GetContainerItemInfo = function(b, s)
      if b == 6 then return (G.bank[s] or 0) > 0 and stack(s, G.bank[s], G.bankBound[s] or false) or nil end
      local id = s > 10 and s - 10 or s
      if (G.bag[id] or 0) == 0 then return end -- asked for every slot, all the time
      local n = s > 10 and (G.bag[id] or 0) - G.unbound(id) or s <= 10 and G.unbound(id) or 0
      if n > 0 and (G.lies[id] or 0) == b then return stack(id, n, s > 10) end
    end,
    GetContainerItemQuestInfo = function(b, s) return { isQuestItem = G.quest[b ~= 6 and s > 10 and s - 10 or s] or false } end,
    GetContainerItemEquipmentSetInfo = function(b, s) return G.sets[b ~= 6 and s > 10 and s - 10 or s] or false end }
  ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { id = s, GetBagAndSlot = function() return b, s end } end }
end
