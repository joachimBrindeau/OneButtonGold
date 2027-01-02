-- Lists the goods the character could sell.
local _, ns = ...
local P = ns.Planner

-- Tell planning to retry after requesting missing item data.
function ns.Sources.RequestItem(id)
  if ns.AskItem(id) then ns.Sources.loading, ns.Sources.awaited = true, "item " .. id end
end

local bindOf = ns.Fact(function(id) return (select(14, C_Item.GetItemInfo(id))) end)
-- Bind on pickup and quest goods cannot be sold. The second result: whether they are quest goods. Nil while the item still loads.
function ns.Sources.Bound(id)
  local bind = bindOf(id)
  if bind ~= nil then return bind == Enum.ItemBind.OnAcquire or bind == Enum.ItemBind.Quest, bind == Enum.ItemBind.Quest end
end
function ns.Sources.Sellable(id)
  local bound = ns.Sources.Bound(id)
  if bound == nil then ns.Sources.RequestItem(id) end
  return bound == false
end

local told -- once is enough
-- Enchants that have an item to go on, or their materials would be bought for nothing.
local function targeted(enchants)
  local out, without, waits = {}, 0, false
  for _, r in ipairs(enchants) do
    ns.Pause()
    if ns.Sources.Target(r) then out[#out + 1] = r
    else
      local none = ns.Sources.Targetless(r) -- asked of each, so that all have the same time to be told of
      waits = waits or not none
      if r.points then without = without + 1 end
    end
  end
  if waits and not out[1] then ns.Sources.loading, ns.Sources.awaited = true, "an item to enchant" -- one item found shows that the game has told
  elseif without > 0 and not told then
    told = true
    ns.Log("targetless", { name = ns.Many(without, "enchant"), why = ns.Sources.NO_TARGET })
  end
  return out
end

-- Everything we could make or resell, for Planner.Plan, then the ready recipes by output.
-- skill: true where skill points count, so that enchants do too. kept: as in ns.Sources.Unvisited.
function ns.Sources.Opportunities(earn, have, skill, kept)
  local X, S = ns.Exchanges, ns.Sources
  S.CatchUp()
  local ready, enchants = ns.Sources.Recipes()
  local opps = skill and targeted(enchants) or {}
  for id, recipes in pairs(ready) do
    if ns.Sources.Sellable(id) then tAppendAll(opps, recipes) end
  end
  local function resell(id, stock)
    opps[#opps + 1] = { key = ns.VendorKey(id), takes = { P.Balances(id, 1) }, gives = P.Balances(id, 1), stock = stock }
  end
  for id in pairs(ns.db.vendor) do
    local price, stock = S.Supply(id)
    if price and S.Sellable(id) then resell(id, stock) end
  end
  for _, id in ipairs(S.Unvisited(kept)) do resell(id, select(2, S.Supply(id))) end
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
      local offer = { cost = gold, costs = costs, seconds = ns.Time.Pace("vendor"), where = r.place, exchange = r.id,
        needs = standing and { true, standing = standing }, place = place }
      local way = X.Resale(offer, have, earn)
      if way then
        opps[#opps + 1] = { key = r.id, takes = { {} }, gives = P.Balances(id, 1), stock = 1,
          exchange = way, offer = offer }
      end
    end)
  end
  return opps, ready
end
