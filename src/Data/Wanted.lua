-- Lists the items whose price a plan can need.
local _, ns = ...

local function isGear(id)
  local class = select(6, C_Item.GetItemInfoInstant(id))
  return class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor
end

-- Ready items with our own listings come first. Other gear comes last so its item levels have time to load.
-- The second result lists those that cannot be sold.
function ns.Sources.Wanted()
  local found, first, out, gear, bound = {}, {}, {}, {}, {}
  local function want(id)
    if not id or found[id] then return end
    found[id] = true
    if ns.Sources.Bound(id) then bound[#bound + 1] = id return end
    local equipment = isGear(id)
    local loading = equipment and not C_Item.GetDetailedItemLevelInfo(id)
    if loading then C_Item.RequestLoadItemDataByID(id) end
    local list = not loading and (ns.char.listed[id] or 0) > 0 and first or equipment and gear or out
    list[#list + 1] = id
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
  for _, id in ipairs(out) do first[#first + 1] = id end
  for _, id in ipairs(gear) do first[#first + 1] = id end
  return first, bound
end

-- The Auction House lists gear by item level. The second result is true while that still loads.
function ns.Sources.ItemKey(id)
  local gear = isGear(id)
  local level = gear and C_Item.GetDetailedItemLevelInfo(id)
  return C_AuctionHouse.MakeItemKey(id, level or 0), gear and not level
end
