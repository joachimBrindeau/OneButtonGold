-- Supplies evidence about demand on the Auction House.
local _, ns = ...

local HALF_LIFE = 14 * 24 * 3600 -- old sales say less about today
-- What is left of something learned at this time.
function ns.Fade(at) return 0.5 ^ ((time() - at) / HALF_LIFE) end

-- What we sold, what expired, the average price before the cut and how many sales it comes from.
-- By name: the mail of a sale does not tell the item ID.
function ns.Sources.Sales(name)
  local s = ns.db.sales[ns.market][name]
  if not s then return 0, 0, nil, 0 end
  local fade = ns.Fade(s.at)
  return s.sold * fade, s.expired * fade, s.unit, (s.priced or 0) * fade
end

function ns.Sources.AddSales(name, sold, expired, unit)
  local s, e, average, priced = ns.Sources.Sales(name)
  if unit then average, priced = ((average or 0) * priced + unit * sold) / (priced + sold), priced + sold end
  local old = ns.db.sales[ns.market][name]
  ns.db.sales[ns.market][name] = { sold = s + sold, expired = e + expired, unit = average, priced = priced, at = time(),
    since = old and (old.since or old.at) or time() }
end

-- How many of it we sold a day ourselves. Old sales fade, so the days they came from count for less in the same way.
local function ownPerDay(name)
  local s = ns.db.sales[ns.market][name]
  if not s then return 0 end
  local days = HALF_LIFE / 86400 / math.log(2) * (1 - ns.Fade(s.since or s.at))
  return s.sold * ns.Fade(s.at) / math.max(1, days)
end

local function tsm(source, id) return TSM_API and TSM_API.GetCustomPriceValue(source, "i:" .. id) end

-- The part of what is listed that sells in the whole region, from 0 to 1. Nil without TradeSkillMaster or its app's data.
-- Its API gives whole numbers, so ask for thousandths. It gives none for zero: then the region has a price but no sales.
function ns.Sources.SaleRate(id)
  local rate = tsm("DBRegionSaleRate * 1000", id) or tsm("DBRegionMarketAvg", id) and 0
  return rate and rate / 1000
end

-- How many sell a day: in an Auction House of the region, on average, or here by us alone when that is more.
function ns.Sources.SoldPerDay(id)
  return math.max((tsm("DBRegionSoldPerDay * 1000", id) or 0) / 1000, ownPerDay(ns.Name(id)))
end
