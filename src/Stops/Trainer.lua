-- Remembers what the trainers the player visits teach, and for how much. The game tells that only while their window is open.
local _, ns = ...

local function crafts() return C_Trainer.GetTrainerType() == Enum.TrainerType.Tradeskills end

-- Whether something other than skill or level stands between us and a service, such as a specialization.
local function barred(i, kind, skill, level)
  for n = 1, GetTrainerServiceNumAbilityReq(i) do
    local ability, met = GetTrainerServiceAbilityReq(i, n)
    if ability and not met then return true end
  end
  return kind == "unavailable" and skill == 0 and level <= UnitLevel("player") -- the game does not tell why
end

-- By name, as a row does not tell which recipe it teaches. So a visit counts before the profession was ever opened too.
local function read()
  for i = 1, crafts() and GetNumTrainerServices() or 0 do
    local name, kind, _, level = GetTrainerServiceInfo(i)
    if name then
      local _, skill = GetTrainerServiceSkillReq(i)
      skill, level = skill or 0, level or 0
      ns.char.taught[name] = kind ~= "used" and not barred(i, kind, skill, level)
        and { cost = GetTrainerServiceCost(i), skill = skill, level = level, who = UnitName("npc") }
    end
  end
end

local reading
ns.On("TRAINER_SHOW TRAINER_UPDATE TRAINER_SERVICE_INFO_NAME_UPDATE", function()
  if not reading then reading = true C_Timer.After(0, function() reading = nil read() end) end -- names come one by one
end)
ns.On("TRAINER_SHOW", function()
  if not crafts() then return end
  for _, kind in ipairs({ "available", "unavailable" }) do SetTrainerServiceTypeFilter(kind, true) end -- the filter would hide them from us too
  ns.Learn(UnitName("npc"))
end)
