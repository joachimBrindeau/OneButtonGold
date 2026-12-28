-- The profile the player chose, and what changes with it.
local _, ns = ...
local C = ns.Core

function C.Profile()
  local all = ns.Planner.PROFILES
  for _, p in ipairs(all) do if p.key == ns.char.mode then return p end end
  return all[1]
end
-- True for a profile that collects recipes instead of making gold.
function C.Collects() return C.Profile().collect > 0 end
-- The profession whose recipes the player collects: { id, name }, nil in other profiles. The first one until the player chose.
function C.Collecting()
  if not C.Collects() then return end
  local all = ns.Sources.Professions()
  for _, p in ipairs(all) do if p.id == ns.char.collect then return p end end
  return all[1]
end
function C.SetCollecting(id)
  ns.char.collect = id
  ns.Collector.Refresh()
end
-- Plans with it, unless there is work in progress: then the next plan has it. What a round usually earns was counted in
-- the old profile, so that starts again.
function C.SetProfile(key)
  if key == C.Profile().key then return end
  ns.char.mode = key
  if not C.Collects() then ns.char.rounds = nil end -- a route still counts with what the player usually earns
  if C.Profile().point > 0 then ns.char.read = {} end -- each profession is opened again, for the colors its recipes have now
  ns.char.reading = ns.Sources.UnreadProfession() ~= nil or nil
  if C.Planning() then C.MakePlan() else C.Replan() end
  ns.Refresh()
end
-- A profession was read. After the last one, the plan with the new profile follows.
function C.Read()
  if not ns.char.reading or ns.Sources.UnreadProfession() then return end
  ns.char.reading = nil
  C.Replan()
end
