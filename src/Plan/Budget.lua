-- How much a plan may spend.
local _, ns = ...
local C = ns.Core

-- A part of the gold we carry, so profits are invested again. With a limit: what gold at work leaves of it.
function C.Budget()
  local money, room = C.Spendable()
  return room and math.min(room, money) or math.floor(money * C.Profile().gold)
end
-- Gold in the purse, and room under the explicit ceiling, if set. The profile's share sizes a new plan only.
function C.Spendable()
  local limit = ns.char.limit
  return GetMoney(), limit and math.max(0, limit - ns.AtWork())
end
local function short(money, room, id, qty, total)
  if total > money then return "gold" end
  return room and ns.PurchaseCost(id, qty, total) > room and "cap" or nil
end
-- What keeps us from buying these goods now: "gold" in the purse, "cap" for the room under the ceiling. Nil when nothing does.
function C.Short(id, qty, total)
  local money, room = C.Spendable()
  return short(money, room, id, qty, total)
end
-- How many more of these goods we can buy at this price, up to most, and what stops the next one: see C.Short.
-- qty, total: what the same order already has, nil for nothing. Its goods are no dearer than these.
function C.Affordable(id, most, unit, qty, total)
  local money, room = C.Spendable()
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
