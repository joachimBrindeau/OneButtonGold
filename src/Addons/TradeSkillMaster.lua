-- Adapts TradeSkillMaster: how well goods sell in the region.
local _, ns = ...

function ns.HasTradeSkillMaster() return TSM_API ~= nil end
local function value(source, id) return TSM_API and TSM_API.GetCustomPriceValue(source, "i:" .. id) end

-- The part of what is listed that sells in the whole region, from 0 to 1. Nil without TradeSkillMaster or its app's data.
-- Its API gives whole numbers, so ask for thousandths. It gives none for zero: then the region has a price but no sales.
function ns.RegionSaleRate(id)
  local rate = value("DBRegionSaleRate * 1000", id) or value("DBRegionMarketAvg", id) and 0
  return rate and rate / 1000
end
-- How many sell a day in an Auction House of the region, on average. Its API gives none for zero, so ask only for goods with a rate.
function ns.RegionSoldPerDay(id) return (value("DBRegionSoldPerDay * 1000", id) or 0) / 1000 end
