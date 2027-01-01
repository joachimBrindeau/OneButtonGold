-- Supplies evidence about demand on the Auction House.
local _, ns = ...

local HALF_LIFE = 14 * ns.DAY -- old sales say less about today
-- What is left of something learned at this time.
function ns.Fade(at) return 0.5 ^ ((time() - at) / HALF_LIFE) end

-- What we sold, what expired, the average price before the cut and how many sales it comes from.
-- By name: the mail of a sale does not tell the item ID.
function ns.Sources.Sales(name)
  local s = ns.db.sales[ns.market][name]
  if not s then return 0, 0, nil, 0 end
  local fade = ns.Fade(s.at)
  return s.sold * fade, s.expired * fade, s.unit, s.priced * fade
end

function ns.Sources.AddSales(name, sold, expired, unit)
  local s, e, average, priced = ns.Sources.Sales(name)
  if unit then average, priced = ((average or 0) * priced + unit * sold) / (priced + sold), priced + sold end
  local old = ns.db.sales[ns.market][name]
  ns.db.sales[ns.market][name] = { sold = s + sold, expired = e + expired, unit = average, priced = priced, at = time(),
    since = old and old.since or time() }
end

-- How many of it we sold a day ourselves. Old sales fade, so the days they came from count for less in the same way.
local function ownPerDay(name)
  local s = ns.db.sales[ns.market][name]
  if not s then return 0 end
  local days = HALF_LIFE / ns.DAY / math.log(2) * (1 - ns.Fade(s.since))
  return s.sold * ns.Fade(s.at) / math.max(1, days)
end

-- What usually sells of goods with this many listings: the part of them, and how many a day. Goods with few listings sell badly.
-- Fitted to the middle sale rate and daily sales of 7,700 items in the region, from 1 listing to many thousands.
function ns.Sources.UsualSales(listed)
  listed = math.max(1, listed)
  local rate = math.min(1, 0.1 + 0.05 * math.log(listed))
  return rate, listed * rate / 3
end
local function usual(id)
  local now, listed = ns.Sources.History(id)
  if now then return ns.Sources.UsualSales(listed) end
end

-- The part of what is listed that sells: in the region, or what is usual for so many listings when that is unknown.
function ns.Sources.SaleRate(id) return ns.RegionSaleRate(id) or (usual(id)) end

-- How many sell a day: in an Auction House of the region, on average, or here by us alone when that is more.
-- What is usual for so many listings when the region is unknown. Nil without a price, as SaleRate.
function ns.Sources.SoldPerDay(id)
  local daily = ns.RegionSaleRate(id) and ns.RegionSoldPerDay(id) or select(2, usual(id))
  return daily and math.max(daily, ownPerDay(ns.Name(id)))
end
