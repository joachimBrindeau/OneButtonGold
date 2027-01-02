-- How much a plan may spend.
local _, ns = ...
local C = ns.Core

-- Gold in the purse, and room under the explicit ceiling, if set. The profile's share sizes a new plan only.
local function spendable()
  local limit = ns.char.limit
  return GetMoney(), limit and math.max(0, limit - ns.AtWork())
end
local MOST = 0.9 -- of a small purse, or for quests: the rest pays deposits
-- A part of the gold we carry, so profits are invested again. With a limit: what gold at work leaves of it.
function C.Budget()
  local money, room = spendable()
  local way = C.Profile()
  return room and math.min(room, money) or math.floor(math.max(money * way.gold, math.min(money * MOST, way.small)))
end
-- What a round of quests may spend on top of that: they pay when handed in, so they need not wait for buyers.
function C.RoundExtra()
  local money, room = spendable()
  return math.max(0, math.floor(math.min(money * MOST, room or math.huge)) - C.Budget())
end
local function short(money, room, id, qty, total)
  if total > money then return "gold" end
  return room and ns.PurchaseCost(id, qty, total) > room and "cap" or nil
end
-- What keeps us from buying these goods now: "gold" in the purse, "cap" for the room under the ceiling. Nil when nothing does.
function C.Short(id, qty, total)
  local money, room = spendable()
  return short(money, room, id, qty, total)
end
-- How many more of these goods we can buy at this price, up to most, and what stops the next one: see C.Short.
-- qty, total: what the same order already has, nil for nothing. Its goods are no dearer than these.
function C.Affordable(id, most, unit, qty, total)
  local money, room = spendable()
  qty, total = qty or 0, total or 0
  local function stops(n) return short(money, room, id, qty + n, total + n * unit) end
  local n = ns.Planner.Most(most, function(k) return not stops(k) end)
  return n, n < most and stops(n + 1) or nil
end
-- id: the goods there is no room for.
function C.CapStep(phase, id)
  local step = ns.Step(phase, "No room under your gold-at-work limit", nil, "Come back when goods have sold, or change the limit in the gear above", { goods = id })
  step.capped = true
  return step
end
-- The most gold at work, nil for no limit.
function C.SetLimit(copper) ns.char.limit = copper end
