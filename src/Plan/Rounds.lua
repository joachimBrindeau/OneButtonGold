-- Notes that the work of a plan has begun.
local _, ns = ...
local C = ns.Core

-- Something was bought or crafted for the plan.
function C.Began(plan)
  plan = plan or ns.char.plan
  if plan and plan.wage then plan.counted = true end
end
