-- The profile the player chose, and what changes with it.
local _, ns = ...
local C = ns.Core

function C.Profile()
  local all = ns.Planner.PROFILES
  for _, p in ipairs(all) do if p.key == ns.char.mode then return p end end
  return all[1]
end
-- For the next plan. What a round usually earns was counted in the old profile, so that starts again.
function C.SetProfile(key)
  if key == C.Profile().key then return end
  ns.char.mode, ns.char.rounds = key, nil
  if C.Profile().point > 0 then ns.char.read = {} end -- each profession is opened again, for the colors its recipes have now
  ns.char.reading = ns.Sources.UnreadProfession() ~= nil or nil
end
-- A profession was read. After the last one, the plan the player asked for follows. With old prices, the next visit to the
-- Auction House makes it.
function C.Read()
  if not ns.char.reading or ns.Sources.UnreadProfession() then return end
  ns.char.reading = nil
  if not C.Outdated() then C.NewPlan() end
end
