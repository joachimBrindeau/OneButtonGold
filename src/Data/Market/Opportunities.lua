-- Lists the goods the character could sell.
local _, ns = ...
local P = ns.Planner

-- Tell planning to retry after requesting missing item data.
function ns.Sources.RequestItem(id)
  if ns.AskItem(id) then ns.Sources.loading = true end
end

-- Bind on pickup and quest goods cannot be sold. Nil while the item still loads.
function ns.Sources.Bound(id)
  local bind = select(14, C_Item.GetItemInfo(id))
  if bind ~= nil then return bind == Enum.ItemBind.OnAcquire or bind == Enum.ItemBind.Quest end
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
  if earn and X.Ready() then
    X.Each(function(r)
      ns.Pause()
      local id = r.by.item
      if not (r.by.vendor and not r.bound and not ns.db.never[ns.VendorKey(id)] and S.Price(id) and S.Sellable(id) and X.Open(r, true)) then return end
      local place = r.place and ns.Nearest(r.place)
      if not place then return end
      local gold, costs = S.SplitCosts(r.takes and r.takes[1]) -- PriceWay refuses an unknown amount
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
