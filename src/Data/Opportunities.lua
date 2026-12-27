-- Lists the goods the character could sell.
local _, ns = ...

-- Tell planning to retry after requesting missing item data.
function ns.Sources.RequestItem(id)
  C_Item.RequestLoadItemDataByID(id)
  ns.Sources.loading = true
end

-- Bind on pickup goods cannot be sold.
function ns.Sources.Sellable(id)
  local bind = select(14, C_Item.GetItemInfo(id))
  if bind == nil then ns.Sources.RequestItem(id) return false end
  return bind ~= 1 and bind ~= 4
end

-- Everything we could make or resell, for Planner.Plan.
function ns.Sources.Opportunities()
  local opps = {}
  ns.Sources.loading = false
  for id, recipes in pairs(ns.Sources.Recipes()) do
    for _, r in ipairs(ns.Sources.Sellable(id) and recipes or {}) do opps[#opps + 1] = r end
  end
  for id, v in pairs(ns.db.vendor) do
    if not ns.Sources.VendorBlocked(id) and ns.Sources.Sellable(id) then
      opps[#opps + 1] = { key = "v" .. id, kind = "vendor", output = id, yield = 1, stock = v.stock, inputs = { { id, 1 } } }
    end
  end
  return opps
end
