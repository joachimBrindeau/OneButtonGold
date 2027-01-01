-- Supplies the prices a plan uses.
local _, ns = ...

-- live: what our checks found since a scan last read the item, { [id] = { price, supply } }, supply within our limit.
-- OLD: seconds after which scanned prices are too old to plan with. NEW: seconds in which a visit does not scan again.
ns.Sources = { live = {}, OLD = ns.DAY, NEW = 900 }

function ns.Sources.Price(id)
  local now, listed, lows = ns.Sources.History(id)
  if not now then return end
  local live, low, median = ns.Sources.live[id] or {}, ns.Planner.History(lows)
  return { now = math.min(now, live.price or now), low = low, median = median, days = #lows, listed = listed, single = ns.db.single[id],
    supply = live.supply or ns.Sources.IsGone(id) and 0 or nil }
end

-- What posting one will cost, for as long as we post: the game's answer, which only bulk goods have, else the last one paid. Nil when unknown.
-- Asked for many, as the game rounds the deposit of a batch to whole copper, and never below one: arrows cost far less each.
-- db.deposit itself is what was paid: the player may have posted for another time.
local MANY = 1000
function ns.Sources.Deposit(id)
  local all = C_AuctionHouse.CalculateCommodityDeposit(id, ns.POST_FOR, MANY)
  return all and all / MANY or ns.db.deposit[id]
end
