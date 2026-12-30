-- The profile the player chose, and what changes with it.
local _, ns = ...
local C = ns.Core

function C.Profile()
  local all = ns.Planner.PROFILES
  for _, p in ipairs(all) do if p.key == ns.char.mode then return p end end
  return all[1]
end
-- True when skill points count towards the value of a plan.
function C.PaysForSkill() return C.Profile().point > 0 end
-- The one profession the player levels: { id, name }, nil for all of them.
function C.Leveling()
  for _, p in ipairs(C.PaysForSkill() and ns.Sources.Professions() or {}) do if p.id == ns.char.level then return p end end
end
-- id: nil for all of them. Plans with it at once.
function C.SetLeveling(id)
  if id == ns.char.level then return end
  ns.char.level = id
  ns.Worthwhile.Forget()
  C.RefreshPlan()
end
-- True while one craft of a recipe still gives skill. points: from Sources.Points.
function C.GivesSkill(recipe, points)
  local each, _, room = points(recipe)
  return each > 0 and room > 0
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
-- Plans with it at once. What a round usually earns was counted in the old profile, so that starts again.
function C.SetProfile(key)
  if key == C.Profile().key then return end
  ns.char.mode = key
  if not C.Collects() then ns.char.rounds = nil end -- a route still counts with what the player usually earns
  ns.Worthwhile.Forget()
  if C.PaysForSkill() then ns.Sources.ForgetOldColors() end -- opened again only when its recipes can have other colors now
  ns.char.reading = ns.Sources.UnreadProfession() ~= nil or nil
  C.RefreshPlan()
end
-- A profession was read. After the last one, the plan with the new profile follows.
local function read()
  if not ns.char.reading or ns.Sources.UnreadProfession() then return end
  ns.char.reading = nil
  C.RefreshPlan()
end
ns.Sources.WhenRead(read)

-- True when a profile that only wants skill has no use for the rest of a line: the plan can be older than the choice of that
-- profile, or than the recipe turning grey. A craft whose materials are paid goes on, and so does one with a part that gives skill.
function C.Useless(line)
  if C.Profile().plain > 0 or line.part or line.left <= 0 then return false end
  if ns.Planner.FromVendor(line) then return true end
  if not next((ns.Sources.ProfessionRanks())) then return false end -- as during a logout: the game tells of no profession
  local points = ns.Sources.Points()
  local function useful(l)
    for _, i in ipairs(l.inputs) do if ns.PaidFor(i.id) then return true end end
    if C.GivesSkill(ns.char.recipes[l.recipe] or l, points) then return true end
    for _, i in ipairs(l.inputs) do
      for _, part in ipairs(ns.Lines()) do if part.part and part.output == i.id and useful(part) then return true end end
    end
    return false
  end
  return not useful(line)
end
