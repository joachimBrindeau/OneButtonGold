-- The profile the player chose, and what changes with it.
local _, ns = ...
local C = ns.Core

function C.Profile()
  local all = ns.Planner.PROFILES
  for _, p in ipairs(all) do if p.key == ns.char.mode then return p end end
  return all[1]
end
-- Plans with it, unless there is work in progress: then the next plan has it. What a round usually earns was counted in
-- the old profile, so that starts again.
function C.SetProfile(key)
  if key == C.Profile().key then return end
  ns.char.mode, ns.char.rounds = key, nil
  ns.Lesson.Forget()
  if C.Profile().point > 0 then ns.char.read = {} end -- each profession is opened again, for the colors its recipes have now
  ns.char.reading = ns.Sources.UnreadProfession() ~= nil or nil
  C.Replan()
end
-- A profession was read. After the last one, the plan with the new profile follows.
function C.Read()
  if not ns.char.reading or ns.Sources.UnreadProfession() then return end
  ns.char.reading = nil
  C.Replan()
end

-- True when a profile that only wants skill has no use for the rest of a line: the plan can be older than the choice of that
-- profile, or than the recipe turning grey. A craft whose materials are paid goes on, and so does one with a part that gives skill.
function C.Useless(line)
  if C.Profile().plain > 0 or line.part or line.left <= 0 then return false end
  if line.kind == "vendor" then return true end
  local points = ns.Sources.Points()
  local function useful(l)
    for _, i in ipairs(l.inputs) do if ns.char.paid[i.id] and ns.Incoming(i.id) > 0 then return true end end
    local each, _, room = points(ns.char.recipes[l.recipe] or l)
    if each > 0 and room > 0 then return true end
    for _, i in ipairs(l.inputs) do
      for _, part in ipairs(ns.Lines()) do if part.part and part.output == i.id and useful(part) then return true end end
    end
    return false
  end
  return not useful(line)
end
