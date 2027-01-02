-- Lists the goods the character could sell.
local _, ns = ...
local P = ns.Planner

-- Tell planning to retry after requesting missing item data.
function ns.Sources.RequestItem(id)
  if ns.AskItem(id) then ns.Sources.loading, ns.Sources.awaited = true, "item " .. id end
end

local binds = {} -- by item. It never changes, and the game drops items it has loaded when a scan brings many others
-- Bind on pickup and quest goods cannot be sold. Nil while the item still loads.
function ns.Sources.Bound(id)
  local bind = binds[id] or select(14, C_Item.GetItemInfo(id))
  binds[id] = bind
  if bind ~= nil then return bind == Enum.ItemBind.OnAcquire or bind == Enum.ItemBind.Quest end
end
ns.On("ITEM_DATA_LOAD_RESULT", function(id, ok) if ok then ns.Sources.Bound(id) end end) -- while it is there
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
    ns.Log("skipped", { name = ns.Many(without, "enchant"), why = ns.Sources.NO_TARGET })
  end
  return out
end

-- Everything we could make or resell, for Planner.Plan, then the ready recipes by output.
-- skill: true where skill points count, so that enchants do too.
function ns.Sources.Opportunities(earn, have, skill)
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
  for id in pairs(ns.db.vendor) do if not S.VendorBlocked(id) and S.Sellable(id) then resell(id, S.StockLeft(id)) end end
  for _, id in ipairs(S.Unvisited()) do resell(id, select(2, S.UnseenPrice(id))) end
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
