-- Remembers what the trainers the player visits teach, and for how much. The game tells that only while their window is open.
local _, ns = ...
local T = {}
ns.Trainer = T

local function crafts() return C_Trainer.GetTrainerType() == Enum.TrainerType.Tradeskills end

-- Whether something other than skill or level stands between us and a service, such as a specialization.
local function barred(i, kind, skill, level)
  for n = 1, GetTrainerServiceNumAbilityReq(i) do
    local ability, met = GetTrainerServiceAbilityReq(i, n)
    if ability and not met then return true end
  end
  return kind == "unavailable" and skill == 0 and level <= UnitLevel("player") -- the game does not tell why
end

-- The row that raises the cap of a profession, and the name of that rank. Not one that starts a
-- profession, nor a later rank, which asks for more skill than we can have now.
local function rankRow()
  local i = GetTrainerServiceStepIndex()
  local prof, skill
  if i then prof, skill = GetTrainerServiceSkillReq(i) end
  local _, caps = ns.Sources.ProfessionRanks()
  if prof and caps[prof] and (skill or 0) < caps[prof] then return i, ns.RankName(prof, caps[prof]) end
end

-- By name, as a row does not tell which recipe it teaches. So a visit counts before the profession was ever opened too.
local function read()
  local n, listed, loaded = crafts() and GetNumTrainerServices() or 0, {}, true
  local step, rank = nil, nil
  if n > 0 then step, rank = rankRow() end
  for i = 1, n do
    local name, kind, _, level = GetTrainerServiceInfo(i)
    if name and i == step then name = rank end
    if not name then loaded = false else
      listed[name] = true
      local _, skill = GetTrainerServiceSkillReq(i)
      skill, level = skill or 0, level or 0
      ns.char.taught[name] = kind ~= "used" and not barred(i, kind, skill, level)
        and { cost = GetTrainerServiceCost(i), skill = skill, level = level, who = UnitName("npc") }
    end
  end
  -- We were led to him for a recipe he does not have: never again.
  for _, l in ipairs(n > 0 and loaded and ns.Worthwhile.All() or {}) do
    local name, near = l.name or C_Spell.GetSpellName(l.recipe), l.from == "trainer" and (l.place or ns.Nearest(l.who))
    if name and near and near.name == UnitName("npc") and not listed[name] then ns.char.taught[name] = false end
  end
  ns.Collector.Refresh()
  ns.Refresh()
end

-- The row that teaches a recipe or rank now, and its price. Nil when there is none.
function T.Offer(l)
  if l.cap then
    local i, name = rankRow()
    if name == l.name and select(2, GetTrainerServiceInfo(i)) == "available" then return i, (GetTrainerServiceCost(i)) end
    return
  end
  local recipe = l.recipe
  local wanted = C_Spell.GetSpellName(recipe)
  for i = 1, wanted and GetNumTrainerServices() or 0 do
    local name, kind = GetTrainerServiceInfo(i)
    if name == wanted and kind == "available" then return i, (GetTrainerServiceCost(i)) end
  end
end

local bought = {} -- what we asked for, by recipe: { cost, at }
function T.Waiting(recipe)
  local order = bought[recipe]
  return order and ns.Awaiting(order.at)
end
function T.Buy(l)
  if T.Waiting(l.recipe) then return end
  local i, cost = T.Offer(l)
  if not i then return end
  bought[l.recipe] = { cost = cost, at = time() }
  BuyTrainerService(i)
  C_Timer.After(ns.ANSWER, ns.Refresh)
end
-- What a recipe just learned cost here, negative as in the log. Nil when it was not from him.
function T.Paid(recipe)
  local order = bought[recipe]
  local waiting = T.Waiting(recipe)
  bought[recipe] = nil
  return waiting and -order.cost or nil
end

local reading
ns.On("TRAINER_SHOW TRAINER_UPDATE TRAINER_SERVICE_INFO_NAME_UPDATE", function()
  if not reading then reading = true C_Timer.After(0, function() reading = nil read() end) end -- names come one by one
end)
ns.On("TRAINER_SHOW", function()
  if not crafts() then return end
  for _, kind in ipairs({ "available", "unavailable" }) do SetTrainerServiceTypeFilter(kind, true) end -- the filter would hide them from us too
  ns.Opened("trainer", true)
end)
ns.On("TRAINER_CLOSED", function() ns.Closed("trainer") end)
