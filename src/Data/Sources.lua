-- Supplies the prices a plan uses.
local _, ns = ...

-- live: what our checks found since the last scan, { [id] = { price, supply } }, supply within our limit.
-- OLD: seconds after which scanned prices are too old to plan with. NEW: seconds in which a visit does not scan again.
ns.Sources = { live = {}, OLD = 86400, NEW = 900 }

function ns.Sources.Price(id)
  local now, listed, lows = ns.Sources.History(id)
  if not now then return end
  local live, low, median = ns.Sources.live[id] or {}, ns.Planner.History(lows)
  return { now = math.min(now, live.price or now), low = low, median = median, days = #lows, listed = listed, single = ns.db.single[id], supply = live.supply }
end

-- True when the vendor had none left the last time we looked, or refused to sell. The game tells only while his window is open.
function ns.Sources.VendorBlocked(id) return (ns.db.vendor[id] or {}).stock == 0 or ns.char.refused[id] end

function ns.Sources.VendorPrice(id)
  local seen = ns.db.vendor[id]
  if ns.Sources.VendorBlocked(id) then return end
  if seen then return seen.price, seen.stock end
  return ns.db.asks[id]
end

-- Kept per character: each scans only what it can use.
-- items: how many it asked for. With more to ask, such as those of a new profession, it is time for another.
function ns.Sources.Scanned(items) ns.char.scanned, ns.char.scannedItems, ns.Sources.live = time(), items, {} end
function ns.Sources.ScanAge() return ns.char.scanned and time() - ns.char.scanned end
