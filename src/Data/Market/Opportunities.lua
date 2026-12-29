-- Lists the goods the character could sell.
local _, ns = ...

-- Tell planning to retry after requesting missing item data.
function ns.Sources.RequestItem(id)
  C_Item.RequestLoadItemDataByID(id)
  ns.Sources.loading = true
end

-- Bind on pickup and quest goods cannot be sold. Nil while the item still loads.
function ns.Sources.Bound(id)
  local bind = select(14, C_Item.GetItemInfo(id))
  if bind ~= nil then return bind == 1 or bind == 4 end
end
function ns.Sources.Sellable(id)
  local bound = ns.Sources.Bound(id)
  if bound == nil then ns.Sources.RequestItem(id) end
  return bound == false
end

-- Everything we could make or resell, for Planner.Plan.
function ns.Sources.Opportunities()
  local opps, ready = {}, ns.Sources.Recipes()
  for id, recipes in pairs(ready) do
    for _, r in ipairs(ns.Sources.Sellable(id) and recipes or {}) do opps[#opps + 1] = r end
  end
  for id, v in pairs(ns.db.vendor) do
    if not ns.Sources.VendorBlocked(id) and ns.Sources.Sellable(id) then
      opps[#opps + 1] = { key = ns.VendorKey(id), kind = "vendor", output = id, yield = 1, stock = v.stock, inputs = { { id, 1 } } }
    end
  end
  return opps, ready
end
