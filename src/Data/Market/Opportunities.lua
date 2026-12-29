-- Lists the goods the character could sell.
local _, ns = ...
local P = ns.Planner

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

-- Everything we could make or resell, for Planner.Plan, then recipes by output and closed exchange offers.
function ns.Sources.Opportunities(earn, have)
  local X, S = ns.Exchanges, ns.Sources
  local opps, ready, closed = {}, ns.Sources.Recipes(), {}
  for id, recipes in pairs(ready) do
    for _, r in ipairs(ns.Sources.Sellable(id) and recipes or {}) do opps[#opps + 1] = r end
  end
  for id, v in pairs(ns.db.vendor) do
    if not ns.Sources.VendorBlocked(id) and ns.Sources.Sellable(id) then
      opps[#opps + 1] = { key = ns.VendorKey(id), kind = "vendor", output = id, yield = 1, stock = v.stock, inputs = { { id, 1 } } }
    end
  end
  if earn and X.Ready() and not X.Missing() then
    X.Each(function(r)
      ns.Pause()
      local id = r.by.item
      if not (r.by.vendor and not r.bound and not ns.db.never[ns.VendorKey(id)] and S.Price(id) and S.Sellable(id)) then return end
      local function reject(why) closed[#closed + 1] = { id = id, exchange = r.id, short = why } end
      local open, why = X.Open(r, true)
      if not open then return reject(why) end
      local place = r.place and ns.Nearest(r.place)
      if not place then return reject("Seller's place is unknown") end
      if not (r.takes and r.takes[1]) then return reject("Unknown price") end
      local gold, costs = 0, {}
      for _, cost in ipairs(r.takes[1]) do
        if not cost.qty then return reject("Unknown price for " .. S.BalanceName(cost.key)) end
        if cost.key == "g" then gold = gold + cost.qty else costs[#costs + 1] = cost end
      end
      if not costs[1] then return end
      local standing = r.limits and r.limits.min
      local offer = { cost = gold, costs = costs, seconds = X.Seconds(r, place), exchange = r.id,
        needs = standing and { true, standing = standing }, place = place }
      local way, reason = P.PriceWay(offer, have, earn, S.BalanceName)
      if way then
        opps[#opps + 1] = { key = r.id, kind = "exchange", output = id, yield = 1, stock = 1,
          inputs = {}, exchange = way, offer = offer }
      elseif reason then reject(reason) end
    end)
  end
  return opps, ready, closed
end
