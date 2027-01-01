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
-- id: nil for all of them. Returns true if the current plan should be refreshed.
function C.SetLeveling(id)
  if id == ns.char.level then return end
  ns.char.level = id
  if not C.PaysForSkill() then return end
  ns.Worthwhile.Forget()
  return true
end
-- True while one craft of a recipe still gives skill. points: from Sources.Points.
function C.GivesSkill(recipe, points)
  local each, _, room = points(recipe)
  return each > 0 and room > 0
end
-- True for a profile that collects recipes instead of making gold.
function C.Collects() return C.Profile().collect > 0 end
-- True for a profile that sells what the character holds.
function C.Cleans() return C.Profile().clean > 0 end
-- Where Cleaner leaves everything alone. Returns true if the current plan should be refreshed.
function C.SetCleaning(keepBags, keepBank)
  local char = ns.char
  if (char.keepBags or false) == keepBags and (char.keepBank or false) == keepBank then return end
  char.keepBags, char.keepBank = keepBags or nil, keepBank or nil
  return C.Cleans()
end
-- The profession whose recipes the player collects: { id, name }, nil in other profiles. The first one until the player chose.
function C.Collecting()
  if not C.Collects() then return end
  local all = ns.Sources.Professions()
  for _, p in ipairs(all) do if p.id == ns.char.collect then return p end end
  return all[1]
end
function C.SetCollecting(id)
  if id == ns.char.collect then return end
  ns.char.collect = id
  ns.Collector.Refresh()
end
-- Clears the plan of the old profile and plans with the new one at once. What a round usually earns was counted in the old profile, so that starts again.
function C.SetProfile(key)
  if key == C.Profile().key then return end
  local cleaned = C.Cleans()
  ns.char.mode = key
  if cleaned then ns.StopCleaning() elseif C.Cleans() then ns.StartCleaning() end
  if not C.Collects() then ns.char.rounds = nil end -- a route still counts with what the player usually earns
  ns.Worthwhile.Forget()
  if C.PaysForSkill() then ns.Sources.ForgetOldColors() end -- opened again only when its recipes can have other colors now
  ns.char.reading = ns.Sources.UnreadProfession() ~= nil or nil
  C.ClearPlan()
  C.RefreshPlan()
  return true
end
-- A profession was read. After the last one, the plan with the new profile follows.
local function read()
  if not ns.char.reading or ns.Sources.UnreadProfession() then return end
  ns.char.reading = nil
  C.RefreshPlan()
end
ns.Sources.WhenRead(read)

-- True when nothing we hold goes into the rest of a line, itself or through a part.
local function usesNothing(line)
  for _, i in ipairs(line.recipe and line.inputs or {}) do
    if ns.Incoming(i.id) > 0 then return false end
    for _, part in ipairs(ns.Lines()) do if part.part and part.output == i.id and not usesNothing(part) then return false end end
  end
  return true
end
-- Why the profile has no use for the rest of a line, false when it has: the plan can be older than the choice of that
-- profile, or than the recipe turning grey. A craft whose materials are paid goes on, and so does one with a part that gives skill.
function C.Useless(line)
  if line.part or line.left <= 0 then return false end
  if C.Cleans() then return usesNothing(line) and "Uses nothing you have" end
  if C.Profile().plain > 0 then return false end
  if ns.Planner.FromVendor(line) then return "Gives no skill" end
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
  return not useful(line) and "Gives no skill"
end
