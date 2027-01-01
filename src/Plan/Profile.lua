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
-- The loss for a point to accept before the plan can raise a profession, the smallest first: { prof, loss } each. Empty when nothing is stuck.
function C.LossNeeded()
  local out = {}
  for prof, loss in pairs(C.PaysForSkill() and ns.char.plan and ns.char.plan.needs or {}) do
    if loss > (ns.char.loss or 0) then out[#out + 1] = { prof = prof, loss = loss } end
  end
  table.sort(out, function(a, b) if a.loss ~= b.loss then return a.loss < b.loss end return a.prof < b.prof end)
  return out
end
-- id: nil for all of them. Returns true if the current plan should be refreshed.
function C.SetLeveling(id)
  if id == ns.char.level then return end
  ns.char.level = id
  if not C.PaysForSkill() then return end
  ns.Worthwhile.Forget()
  return true
end
-- True for a profile that collects recipes instead of making gold.
function C.Collects() return C.Profile().collect > 0 end
-- False when its plans need no prices of the Auction House: a route does not.
function C.UsesPrices() return not C.Collects() end
-- True for a profile that sells what the character holds.
function C.Cleans() return C.Profile().clean > 0 end
-- Where a profile that cleans leaves everything alone. Returns true if the current plan should be refreshed.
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
-- Clears the plan of the old profile and plans with the new one at once.
function C.SetProfile(key)
  if key == C.Profile().key then return end
  local cleaned = C.Cleans()
  ns.char.mode = key
  if cleaned then ns.StopCleaning() elseif C.Cleans() then ns.StartCleaning() end
  ns.Worthwhile.Forget()
  if C.PaysForSkill() then ns.Sources.ForgetOldColors() end -- opened again only when its recipes can have other colors now
  ns.char.reading = ns.Sources.UnreadProfession() ~= nil or nil
  C.ClearPlan()
  C.RefreshPlan()
  return true
end
-- The recipes of this profession changed: it must be opened again, and the plan follows that.
function C.ReadAgain(prof)
  ns.Sources.ForgetRead(prof)
  ns.char.reading = true
end
local open -- the profession whose opening was followed already: the game sends its list again while it is open
ns.On("TRADE_SKILL_CLOSE", function() open = nil end)
-- A profession was read. After the last one, the plan with the new profile follows. Else each opening brings the plan up to date.
local function read(prof, learned, recolored)
  local opened = open ~= prof
  open = prof
  if ns.Sources.UnreadProfession() then return end
  if not ns.char.reading then
    local counts = recolored and C.PaysForSkill() and ns.Sources.Points()({ prof = prof, points = 1 }) > 0
    return C.RecipesRead(opened, learned and "You learned a recipe" or counts and "Your recipes give other skill now" or nil)
  end
  ns.char.reading = nil
  if ns.char.plan and ns.char.plan.cleared then return C.RefreshPlan() end -- for the new profile
  C.Replan("You learned a new rank")
end
ns.Sources.WhenRead(read)

-- The skill points that count for the current plan, by recipe.
function C.Points()
  return ns.Planner.CountedPoints(ns.Sources.Points(), C.Profile(), (ns.char.plan.lessonTerms or {}).harder)
end
-- The lines that make the parts of a line.
local function partsOf(line)
  local out = {}
  for _, i in ipairs(line.inputs) do
    for _, part in ipairs(ns.Lines()) do if part.part and part.output == i.id then out[#out + 1] = part end end
  end
  return out
end
local function usesHeld(line)
  for _, i in ipairs(line.inputs) do if ns.Incoming(i.id) > 0 then return true end end
end
-- Why the profile has no use for the rest of a line, false when it has: the plan can be older than the choice of that
-- profile, or than the recipe turning grey. A craft whose materials are paid goes on, and so does one with a part that gives skill.
function C.Useless(line)
  if line.part or line.left <= 0 then return false end
  if C.Cleans() then return not (line.recipe and ns.Planner.InChain(line, usesHeld, partsOf)) and "Uses nothing you have" end
  if C.Profile().plain > 0 then return false end
  if ns.Planner.FromVendor(line) then return "Gives no skill" end
  if not next((ns.Sources.ProfessionRanks())) then return false end -- as during a logout: the game tells of no profession
  if not line.output and ns.Sources.Targetless(ns.char.recipes[line.recipe] or line) then return ns.Sources.NO_TARGET end
  local points = C.Points()
  local function useful(l)
    for _, i in ipairs(l.inputs) do if ns.PaidFor(i.id) then return true end end
    return ns.Planner.GivesSkill(ns.char.recipes[l.recipe] or l, points)
  end
  return not ns.Planner.InChain(line, useful, partsOf) and "Gives no skill"
end
