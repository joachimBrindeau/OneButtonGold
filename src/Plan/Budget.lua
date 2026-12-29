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
-- id: the goods there is no room for.
function C.CapStep(phase, id)
  local step = ns.Step(phase, "No room under your gold-at-work limit", nil, "Come back when goods have sold, or change the limit in the gear above", { goods = id })
  step.capped = true
  return step
end
-- The most gold at work, nil for no limit.
function C.SetLimit(copper) ns.char.limit = copper end
