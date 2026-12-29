-- What a round usually earns for its time, and which rounds are not worth it.
local _, ns = ...
local C = ns.Core

local FIRST = 5 -- rounds before there is a bar
local MEMORY = 10 -- rounds the average looks back

-- char.rounds: { n = rounds counted, wage = gold a second they were expected to earn, at }. Fades, so better days are forgotten.
local function usual()
  local r = ns.char.rounds
  return r and r.wage * ns.Fade(r.at) or 0, r and r.n or 0
end

-- The gold a second of the player usually earns, 0 when unknown.
function C.Wage() return (usual()) end

-- Something was bought or crafted for the plan: its round counts, once.
function C.Began(plan)
  plan = plan or ns.char.plan
  if not plan or plan.counted or not plan.wage then return end
  local wage, n = usual()
  plan.counted, n = true, n + 1
  ns.char.rounds = { n = n, wage = wage + (plan.wage - wage) / math.min(n, MEMORY), at = time() }
end

-- A plan that gives skill points is what a leveler asked for, whatever it earns.
function C.Poor(plan)
  local wage, n = usual()
  if n < FIRST or #plan.lines == 0 or plan.points or ns.Deliveries.Active() then return false end
  for _, line in ipairs(plan.lines) do if line.exchange and line.left > 0 then return false end end
  return plan.wage < wage * C.Profile().worth
end
