-- What a round usually earns for its time, and which rounds are not worth it.
local _, ns = ...
local C = ns.Core

local FIRST = 5 -- rounds before there is a bar
local WORTH = 0.5 -- the part of the usual gold per hour that a round must earn
local MEMORY = 10 -- rounds the average looks back

-- char.rounds: { n = rounds counted, wage = gold a second they were expected to earn, at }. Fades, so better days are forgotten.
local function usual()
  local r = ns.char.rounds
  return r and r.wage * ns.Fade(r.at) or 0, r and r.n or 0
end

-- Something was bought or crafted for the plan: its round counts, once.
function C.Began(plan)
  plan = plan or ns.char.plan
  if not plan or plan.counted or not plan.wage then return end
  local wage, n = usual()
  plan.counted, n = true, n + 1
  ns.char.rounds = { n = n, wage = wage + (plan.wage - wage) / math.min(n, MEMORY), at = time() }
end

function C.Poor(plan)
  local wage, n = usual()
  return n >= FIRST and #plan.lines > 0 and plan.wage < wage * WORTH
end

-- How the player likes to spend time. craft, trip: what a second of crafting, or of anything else, counts for. The first is the default.
-- A mode only changes which products are chosen: price limits stay the same.
C.MODES = {
  { key = "balanced", label = "Balanced: the most gold per hour", craft = 1, trip = 1 },
  { key = "crafter", label = "Crafter: crafting time does not count", craft = 0, trip = 1 },
  { key = "runner", label = "Runner: trips do not count", craft = 1, trip = 0 },
  { key = "patient", label = "Patient: no time counts, only profit", craft = 0, trip = 0 },
}
function C.Mode()
  for _, m in ipairs(C.MODES) do if m.key == ns.char.mode then return m end end
  return C.MODES[1]
end
-- For the next plan. What a round usually earns was counted in the old mode, so that starts again.
function C.SetMode(key)
  if key ~= C.Mode().key then ns.char.mode, ns.char.rounds = key, nil end
end
