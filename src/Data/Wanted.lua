-- Lists the items whose price a plan can need.
local _, ns = ...

local function isGear(id)
  local class = select(6, C_Item.GetItemInfoInstant(id))
  return class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor
end

-- Only these are scanned, which is why a scan is short. Gear comes last, as its item level may still have to load.
-- The second result lists those that cannot be sold.
function ns.Sources.Wanted()
  local found, out, gear, bound = {}, {}, {}, {}
  local function want(id)
    if not id or found[id] then return end
    found[id] = true
    if ns.Sources.Bound(id) then bound[#bound + 1] = id return end
    if isGear(id) then
      if not C_Item.GetDetailedItemLevelInfo(id) then C_Item.RequestLoadItemDataByID(id) end
      gear[#gear + 1] = id
    else out[#out + 1] = id end
  end
  for _, recipes in ipairs({ ns.char.recipes, ns.char.lessons }) do
    for _, r in pairs(recipes) do
      want(r.output)
      for _, input in ipairs(r.inputs or {}) do want(input[1]) end
      for _, item in ipairs(r.items or {}) do want(item) end
    end
  end
  for id in pairs(ns.db.vendor) do want(id) end
  for id in pairs(ns.Sources.BagItems()) do want(id) end
  for _, p in pairs(ns.char.posted) do want(p.id) end
  for _, l in ipairs(ns.Lines()) do want(l.output) end
  for _, id in ipairs(gear) do out[#out + 1] = id end
  return out, bound
end

-- The Auction House lists gear by item level. The second result is true while that still loads.
function ns.Sources.ItemKey(id)
  local gear = isGear(id)
  local level = gear and C_Item.GetDetailedItemLevelInfo(id)
  return C_AuctionHouse.MakeItemKey(id, level or 0), gear and not level
end
