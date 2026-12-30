-- Identifies the character's crafting professions.
local _, ns = ...

function ns.Sources.OpenProfession()
  local T = C_TradeSkillUI
  if not T.IsTradeSkillReady() or T.IsTradeSkillLinked() or T.IsTradeSkillGuild() or T.IsNPCCrafting() then return end
  local info = T.GetBaseProfessionInfo()
  return info and info.professionName
end

-- The spells of all crafting professions. Gathering ones are left out: they make nothing to sell.
local MINING, SMELTING = 2575, 2656
local CRAFTS = { 2259, 2018, 7411, 4036, 2108, 3908, 2550, 3273, MINING }

-- The spell that opens a profession has its name, except that Mining opens with Smelting.
function ns.Sources.OpeningSpell(prof)
  return prof == C_Spell.GetSpellName(MINING) and C_Spell.GetSpellName(SMELTING) or prof
end

-- The rank of each profession, and the cap it can reach before a trainer raises it. Mining also by the name of its spell.
function ns.Sources.ProfessionRanks()
  local ranks, caps = {}, {}
  for _, index in pairs({ GetProfessions() }) do -- not ipairs: an empty slot is nil
    local prof, _, rank, cap = GetProfessionInfo(index)
    for _, name in ipairs({ prof, ns.Sources.OpeningSpell(prof) }) do ranks[name], caps[name] = rank, cap end
  end
  return ranks, caps
end

-- For env.skill of the planner: the skill points one craft of a recipe should give, its profession, and how many it can still give:
-- up to the cap, or until it turns grey. One that needs more skill first gives none of the points before that.
-- prof, from, cap: as if this profession had that skill and cap. Optional
-- Only the profession the player chose to level counts, all of them without a choice or once it is unlearned.
function ns.Sources.Points(prof, from, cap)
  local ranks, caps = ns.Sources.ProfessionRanks()
  if prof then ranks[prof], caps[prof] = from, cap end
  local only = ns.char.level and C_Spell.GetSpellName(ns.char.level)
  if only and ranks[only] then
    for name in pairs(ranks) do if ns.Sources.OpeningSpell(name) ~= ns.Sources.OpeningSpell(only) then ranks[name] = nil end end
  end
  return function(r)
    local rank = ranks[r.prof]
    -- A profession read at its cap has no points saved: what turns grey above it gives some again.
    local points = r.points or prof and r.prof == prof and (r.grey or 0) > from and 1
    if not (rank and points) then return 0, r.prof, 0 end
    return points, r.prof, math.min(caps[r.prof], r.grey or math.huge) - math.max(rank, r.learn and r.learn.skill or 0)
  end
end

-- The skill and cap of a profession. The colors of its recipes stay right until one of them changes.
local function level(prof)
  local ranks, caps = ns.Sources.ProfessionRanks()
  return ranks[prof] and ranks[prof] .. "/" .. caps[prof] or true
end
function ns.Sources.MarkRead(prof) ns.char.read[prof] = level(prof) end
-- Professions whose skill or cap changed since they were open count as unread.
function ns.Sources.ForgetOldColors()
  for prof, at in pairs(ns.char.read) do if at ~= level(prof) then ns.char.read[prof] = nil end end
end

-- The crafting professions of this character. read: was open once, so its recipes are known.
function ns.Sources.Professions()
  local ranks, out, read = ns.Sources.ProfessionRanks(), {}, ns.char.read
  for _, spell in ipairs(CRAFTS) do
    local prof = C_Spell.GetSpellName(spell)
    if prof and ranks[prof] then
      local opens = ns.Sources.OpeningSpell(prof)
      -- Its window may go by the name of its spell. Nothing works before all are read, so accept both.
      out[#out + 1] = { id = spell, name = prof, spell = opens, read = read[prof] or read[opens] or false }
    end
  end
  return out
end

function ns.Sources.UnreadProfession()
  for _, p in ipairs(ns.Sources.Professions()) do if not p.read then return p.name end end
end
