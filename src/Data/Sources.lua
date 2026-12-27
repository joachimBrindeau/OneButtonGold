-- Supplies the prices a plan uses.
local _, ns = ...

local CALLER = "OneButtonGold"
-- live: what our checks found since the last scan, { [id] = { price, supply } }, supply within our limit.
-- OLD: seconds after which scanned prices are too old to plan with.
ns.Sources = { live = {}, OLD = 86400 }

function ns.Sources.Price(id)
  local api = Auctionator.API.v1
  local now, age = api.GetAuctionPriceByItemID(CALLER, id), api.GetAuctionAgeByItemID(CALLER, id)
  if not now or not age or age > 1 then return end -- not seen lately: that price means nothing
  local lows = {}
  -- Internal to Auctionator, not its public API, so it can change. An item with an age always has a history.
  local read, listed = pcall(function()
    local history = Auctionator.Database:GetPriceHistory(tostring(id))
    for i, day in ipairs(history) do lows[i] = day.minSeen + 0 end
    return history[1].available or 0
  end)
  if not read then ns.Sources.changed = true return end
  local live, low, median = ns.Sources.live[id] or {}, ns.Planner.History(lows)
  return { now = math.min(now, live.price or now), low = low, median = median, days = #lows, listed = listed, single = ns.db.single[id], supply = live.supply }
end

-- True when the vendor had none left the last time we looked. The game tells only while his window is open.
function ns.Sources.SoldOut(id) return (ns.db.vendor[id] or {}).stock == 0 end

function ns.Sources.VendorBlocked(id) return ns.Sources.SoldOut(id) or ns.char.refused[id] end

function ns.Sources.VendorPrice(id)
  local seen = ns.db.vendor[id]
  if ns.Sources.VendorBlocked(id) then return end
  if seen then return seen.price, seen.stock end
  return Auctionator.API.v1.GetVendorPriceByItemID(CALLER, id)
end

-- Auctionator keeps one time for all markets, so ns.db.scans has the time of each.
local function lastScan() return math.max(AUCTIONATOR_SAVEDVARS.TimeOfLastBrowseScan or 0, AUCTIONATOR_SAVEDVARS.TimeOfLastReplicateScan or 0) end
function ns.Sources.Scanned() ns.db.scans[ns.market], ns.Sources.live = lastScan(), {} end
-- True when the last scan was of another market, or was not finished.
function ns.Sources.ScannedElsewhere() return ns.db.scans[ns.market] ~= lastScan() end
function ns.Sources.ScanAge()
  local t = ns.db.scans[ns.market]
  return t and time() - t
end
