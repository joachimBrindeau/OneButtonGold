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

-- Kept per character: each scans only what it can use.
function ns.Sources.ScanAge() return ns.char.scanned and time() - ns.char.scanned end
