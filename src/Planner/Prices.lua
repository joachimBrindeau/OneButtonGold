-- Prices used to judge sales.
local _, ns = ...
local P = {}
ns.Planner = P

local AH_CUT = 0.05 -- the game tells the cut only on the invoice of a sale, too late for a plan
P.SLIPPAGE = 1.10 -- what we may always pay for a material, relative to the planned price. A product must still profit then
P.MAX_SLIPPAGE = 2 -- and the most, when the products that need it earn enough
P.MIN_DAYS = 5 -- days of price history needed before we trust a product

P.PROVEN = 10 -- own sales with a known price needed before their price replaces the estimate, and what a region's sale rate weighs
P.PAST = 3 -- how many of our own goods the past counts for at most, against PROVEN for the size of the batch

-- Whether a scanned price is there now and has enough history to plan with.
function P.Trusted(sale) return sale and sale.now > 0 and sale.days >= P.MIN_DAYS end
-- What we get for a sale after the auction cut, and the lowest price that still pays what the goods cost.
function P.Net(price) return price * (1 - AH_CUT) end
-- The chain can spend more before its rewards come back than the whole way costs.
function P.WayGold(way)
  if way.farm or way.cost == nil then return math.huge end
  return math.max(0, way.cost, way.chain and way.chain.peak or 0)
end
-- What one must bring at least. loss: what the player accepts to lose on each for the skill it gave.
function P.Least(line) return line.unitCost - (line.loss or 0) end
-- The lowest price to post at. vendor: what a vendor pays for one, as he gets what would bring less. Optional
function P.Floor(line, vendor) return math.max(1, math.ceil(math.max(P.Least(line), vendor or 0) / (1 - AH_CUT))) end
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
-- share: of what is listed.
-- demand: the most that our own sales may raise it to, nil when unknown.
function P.Target(listed, sold, expired, share, demand)
  local target = math.max(1, math.floor(listed * share))
  if expired > sold then target = math.max(1, math.floor(target / 2)) end
  return math.max(target, math.floor(math.min(sold * 2 - expired, demand or math.huge)))
end

-- The price to plan a sale at, never above today's. unit: what our own sales brought, trusted once there are enough of them.
-- way: the profile, for what it makes for skill: its typical tells whether the usual price counts then, instead of the low end.
function P.Ask(sale, unit, priced, way)
  return math.min(sale.now, unit and priced >= P.PROVEN and unit or way and way.typical > 0 and sale.median or sale.low)
end

-- The part of our goods that should sell. It starts at the rate, and every sale or expiry of our own moves it.
-- rate: nil when unknown. Then all of them, until some expire.
-- qty, daily: how many we offer, and how many sell a day. Then the part falls with the size of the batch, and our own past counts for
-- little, or goods we sold before would look better than new ones whatever we offer. Fitted to 235 real batches: those of less than
-- a fifth of a day's sales sold for 91%, those of more than half a day for 42%, also of goods that had sold well before.
function P.Share(sold, expired, rate, qty, daily)
  local weight = rate and P.PROVEN or 1
  if daily then
    rate = daily / (daily + qty)
    local part = math.min(1, P.PAST / math.max(sold + expired, P.PAST))
    sold, expired = sold * part, expired * part
  end
  return (sold + (rate or 1) * weight) / (sold + expired + weight)
end
-- The part that should sell of qty more, when we already offer some: what they add to the sales.
function P.ShareOfMore(have, qty, share)
  if qty <= 0 then return 0 end
  local before = have > 0 and have * share(have) or 0
  return math.max(0, (have + qty) * share(have + qty) - before) / qty
end
-- The most, up to this many, for which fits(n) is true. When some do not fit, more never do, so it halves the range.
function P.Most(most, fits)
  if most <= 0 or fits(most) then return most end
  local n, beyond = 0, most
  while beyond - n > 1 do
    local middle = math.floor((n + beyond) / 2)
    if fits(middle) then n = middle else beyond = middle end
  end
  return n
end
-- The one rule for expected profit. Goods that do not sell keep their cost, but a loss counts in full.
-- income: after the cut, if all sell. lost: the deposits of those that do not.
function P.Profit(income, cost, share, lost)
  local gain = income - cost
  return (gain > 0 and gain * share or gain) - lost
end
-- What posting one should bring. What does not sell comes back, and a vendor still pays for it.
function P.Expected(price, share, deposit, vendor) return P.Net(price) * share + vendor * (1 - share) - P.LostDeposit(share, deposit) end
-- What one loses on deposits, as goods that expire cost theirs. An unknown deposit counts for nothing: only here.
function P.LostDeposit(share, deposit) return deposit and (1 - share) * deposit or 0 end
