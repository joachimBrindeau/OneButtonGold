-- Lists the goods the character could sell.
local _, ns = ...
local P = ns.Planner

local absent = {} -- items the game answered it does not have: other addons and old recipes still name them
ns.On("ITEM_DATA_LOAD_RESULT", function(id, ok) absent[id] = not ok or nil end)
-- True once the game said that it has no such item. Waiting for it would never end.
function ns.Sources.Absent(id) return absent[id] or false end

-- Tell planning to retry after requesting missing item data.
function ns.Sources.RequestItem(id)
  if absent[id] then return end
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

-- Everything we could make or resell, for Planner.Plan, then the ready recipes by output.
function ns.Sources.Opportunities(earn, have)
  local X, S = ns.Exchanges, ns.Sources
  S.CatchUp()
  local opps, ready = {}, ns.Sources.Recipes()
  for id, recipes in pairs(ready) do
    if ns.Sources.Sellable(id) then tAppendAll(opps, recipes) end
  end
  for id in pairs(ns.db.vendor) do
    if not ns.Sources.VendorBlocked(id) and ns.Sources.Sellable(id) then
      opps[#opps + 1] = { key = ns.VendorKey(id), takes = { P.Balances(id, 1) }, gives = P.Balances(id, 1), stock = S.StockLeft(id) }
    end
  end
  if earn and X.Ready() and not X.Missing() then
    X.Each(function(r)
      ns.Pause()
      local id = r.by.item
      if not (r.by.vendor and not r.bound and not ns.db.never[ns.VendorKey(id)] and S.Price(id) and S.Sellable(id) and X.Open(r, true)) then return end
      local place = r.place and ns.Nearest(r.place)
      if not place then return end
      local gold, costs = 0, {}
      for _, cost in ipairs(r.takes and r.takes[1] or {}) do
        if not cost.qty then return end
        if cost.key == "g" then gold = gold + cost.qty else costs[#costs + 1] = cost end
      end
      if not costs[1] then return end
      local standing = r.limits and r.limits.min
      local offer = { cost = gold, costs = costs, seconds = X.Seconds(r, place), exchange = r.id,
        needs = standing and { true, standing = standing }, place = place }
      local way = P.PriceWay(offer, have, earn)
      if way then
        opps[#opps + 1] = { key = r.id, takes = { {} }, gives = P.Balances(id, 1), stock = 1,
          exchange = way, offer = offer }
      end
    end)
  end
  return opps, ready
end
