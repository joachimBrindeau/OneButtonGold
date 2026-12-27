-- Supplies the prices a plan uses.
local _, ns = ...

-- live: what our checks found since a scan last read the item, { [id] = { price, supply } }, supply within our limit.
-- OLD: seconds after which scanned prices are too old to plan with. NEW: seconds in which a visit does not scan again.
ns.Sources = { live = {}, OLD = 86400, NEW = 900 }

function ns.Sources.Price(id)
  local now, listed, lows = ns.Sources.History(id)
  if not now then return end
  local live, low, median = ns.Sources.live[id] or {}, ns.Planner.History(lows)
  return { now = math.min(now, live.price or now), low = low, median = median, days = #lows, listed = listed, single = ns.db.single[id], supply = live.supply }
end

-- Why no vendor sells it to us: he refused, or had none left the last time we looked. Nil when one may.
-- The game tells only while his window is open.
function ns.Sources.VendorBlocked(id)
  local level = ns.char.refused[id]
  if level then return level > 0 and "Needs level " .. level or "Vendor refused" end
  return (ns.db.vendor[id] or {}).stock == 0 and "Sold out" or nil
end

function ns.Sources.VendorPrice(id)
  local seen = ns.db.vendor[id]
  if ns.Sources.VendorBlocked(id) then return end
  if seen then return seen.price, seen.stock end
  return ns.db.asks[id]
end

-- Kept per character: each scans only what it can use.
function ns.Sources.ScanAge() return ns.char.scanned and time() - ns.char.scanned end
