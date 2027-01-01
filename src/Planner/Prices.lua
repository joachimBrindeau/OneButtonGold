-- Prices used to judge sales.
local _, ns = ...
local P = {}
ns.Planner = P

local AH_CUT = 0.05
P.SLIPPAGE = 1.10 -- what we may always pay for a material, relative to the planned price. A product must still profit then
P.MAX_SLIPPAGE = 2 -- and the most, when the products that need it earn enough
P.MIN_DAYS = 5 -- days of price history needed before we trust a product

P.PROVEN = 10 -- own sales with a known price needed before their price replaces the estimate, and what a region's sale rate weighs

-- What we get for a sale after the auction cut, and the lowest price that still pays what the goods cost.
function P.Net(price) return price * (1 - AH_CUT) end
-- The chain can spend more before its rewards come back than the whole way costs.
function P.WayGold(way)
  if way.farm or way.cost == nil then return math.huge end
  return math.max(0, way.cost, way.chain and way.chain.peak or 0)
end
-- What one must bring at least. loss: what the player accepts to lose on each for the skill it gave.
function P.Least(line) return math.max(line.unitCost - (line.loss or 0), line.least or 0) end
function P.Floor(line) return math.max(1, math.ceil(P.Least(line) / (1 - AH_CUT))) end
-- Whether a sale covers what the goods cost. toBuy: the part of that cost still to pay, which may get dearer.
function P.Covers(income, cost, toBuy) return income >= cost + toBuy * (P.SLIPPAGE - 1) end
-- What one of a material counts for in a craft: old and new ones look the same in the bags, so the highest price paid.
function P.MaterialCost(unit, paid) return math.max(unit, paid or 0) end

-- lows: the lowest price of each scanned day. Returns the low-end (25th percentile) and the median.
-- Replaying real scans, planning on the low end lost money far less often than on today's price.
function P.History(lows)
  table.sort(lows)
  return lows[math.floor(0.25 * (#lows - 1)) + 1], lows[math.floor(0.5 * (#lows - 1)) + 1]
end

-- How many of a product to have on sale: small until our own sales prove demand.
-- share: of what is listed, when not the least.
-- demand: the most that our own sales may raise it to, nil when unknown.
function P.Target(listed, sold, expired, share, demand)
  local target = math.max(1, math.floor(listed * (share or P.BASE.listed)))
  if expired > sold then target = math.max(1, math.floor(target / 2)) end
  return math.max(target, math.floor(math.min(sold * 2 - expired, demand or math.huge)))
end

-- The price to plan a sale at. unit: what our own sales brought, trusted once there are enough of them.
function P.Ask(sale, unit, priced) return math.min(sale.now, unit and priced >= P.PROVEN and unit or sale.low) end

-- The part of our goods that should sell. It starts at the region's sale rate, and every sale or expiry of our own moves it.
-- rate: nil when unknown. Then all of them, until some expire.
function P.Share(sold, expired, rate)
  local weight = rate and P.PROVEN or 1
  return (sold + (rate or 1) * weight) / (sold + expired + weight)
end
-- The one rule for expected profit. Goods that do not sell keep their cost, but a loss counts in full.
-- income: after the cut, if all sell. lost: the deposits of those that do not.
function P.Profit(income, cost, share, lost)
  local gain = income - cost
  return (gain > 0 and gain * share or gain) - lost
end
-- What posting one that cost nothing should bring.
function P.Expected(price, share, deposit) return P.Profit(P.Net(price), 0, share, (1 - share) * deposit) end
