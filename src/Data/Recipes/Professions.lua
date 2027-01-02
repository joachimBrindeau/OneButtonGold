-- Identifies the character's crafting professions, and what it lacks for something that asks for skill, level or standing.
local _, ns = ...

-- Every profession of this character: { id, name, rank, cap, opens }. id: its skill line, the same at every rank.
-- opens: the spell of its crafting window, nil for one that only gathers.
local function professions()
  local out, slots = {}, { GetProfessions() }
  for i = 1, select("#", GetProfessions()) do -- an empty slot is nil
    if slots[i] then
      local name, _, rank, cap, spells, offset, id = GetProfessionInfo(slots[i])
      local p = { id = id, name = name, rank = rank, cap = cap }
      for n = offset + 1, offset + spells do
        local spell = C_SpellBook.GetSpellBookItemInfo(n, Enum.SpellBookSpellBank.Player)
        if not p.opens and spell and spell.spellID and C_TradeSkillUI.CanTradeSkillShowCraftingUI(spell.spellID) then p.opens = spell.name end
      end
      out[#out + 1] = p
    end
  end
  return out
end

-- The player's own open profession, by its own name also when the window has that of its spell.
function ns.Sources.OpenProfession()
  local T = C_TradeSkillUI
  if not T.IsTradeSkillReady() or T.IsTradeSkillLinked() or T.IsTradeSkillGuild() or T.IsNPCCrafting() then return end
  local info = T.GetBaseProfessionInfo()
  local name = info and info.professionName
  for _, p in ipairs(professions()) do if name and p.opens == name then return p.name end end
  return name
end

-- The spell that opens a profession, which can have another name: Mining opens with Smelting.
function ns.Sources.OpeningSpell(prof)
  for _, p in ipairs(professions()) do if p.name == prof and p.opens then return p.opens end end
  return prof
end

local names = {} -- by skill line: it never changes, and planning asks for each recipe item
-- The name of our profession with this skill line. Nil when we never had it.
function ns.Sources.ProfessionName(id)
  for _, p in ipairs(names[id] and {} or professions()) do names[p.id] = p.name end
  return names[id]
end

-- The rank of each profession, and the cap it can reach before a trainer raises it. Also by the name of the spell that opens it.
function ns.Sources.ProfessionRanks()
  local ranks, caps = {}, {}
  for _, p in ipairs(professions()) do
    for _, name in ipairs({ p.name, p.opens }) do ranks[name], caps[name] = p.rank, p.cap end
  end
  return ranks, caps
end

-- Choices saved as the spell of a profession, from before they were saved as its skill line.
-- At each login, not once as in Form.lua: the game can list no profession yet, and the choice would be lost.
ns.On("PLAYER_LOGIN", function()
  for _, field in ipairs({ "level", "collect" }) do
    local name = ns.char[field] and C_Spell.GetSpellName(ns.char[field])
    for _, p in ipairs(name and professions() or {}) do if p.name == name then ns.char[field] = p.id end end
  end
end)

-- For env.skill of the planner: the skill points one craft of a recipe should give, its profession, and how many it can still give:
-- up to the cap, or until it turns grey. One that needs more skill first gives none of the points before that.
-- prof, from, cap: as if this profession had that skill and cap. Optional
-- Only the profession the player chose to level counts, all of them without a choice or once it is unlearned.
function ns.Sources.Points(prof, from, cap)
  local ranks, caps = ns.Sources.ProfessionRanks()
  if prof then ranks[prof], caps[prof] = from, cap end
  local only
  for _, p in ipairs(professions()) do if p.id == ns.char.level then only = p end end
  for name in pairs(only and ranks or {}) do if name ~= only.name and name ~= only.opens then ranks[name] = nil end end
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
-- Its recipes changed: it counts as unread until it is open again.
function ns.Sources.ForgetRead(prof) ns.char.read[prof] = nil end
-- Professions whose skill or cap changed since they were open count as unread.
function ns.Sources.ForgetOldColors()
  for prof, at in pairs(ns.char.read) do if at ~= level(prof) then ns.Sources.ForgetRead(prof) end end
end

-- The crafting professions of this character. read: was open once, so its recipes are known.
function ns.Sources.Professions()
  local out, read = {}, ns.char.read
  for _, p in ipairs(professions()) do
    if p.opens then
      -- Its window may go by the name of its spell. Nothing works before all are read, so accept both.
      out[#out + 1] = { id = p.id, name = p.name, spell = p.opens, read = read[p.name] or read[p.opens] or false }
    end
  end
  return out
end

function ns.Sources.UnreadProfession()
  for _, p in ipairs(ns.Sources.Professions()) do if not p.read then return p.name end end
end

-- What must be met before something can be learned or used, and what we lack of it. The one place that compares skill, level,
-- specialization and standing with ours.

-- What is missing of a standing, { faction, value }. Nil when it is enough.
function ns.Sources.LacksStanding(standing)
  local key = ns.Planner.StandingKey(standing[1])
  if (ns.Sources.Have(key) or -math.huge) >= standing[2] then return end
  return ("%d standing with %s"):format(standing[2], ns.Sources.BalanceName(key))
end

-- The level we lack, nil when ours is enough.
function ns.Sources.LacksLevel(need) return UnitLevel("player") < (need or 0) and "Level " .. need or nil end

-- What we lack for source, { skill, level, lacks }: a list of texts, empty when nothing. lacks: the spell of a specialization
-- we do not have. The skill comes first, and out.skill is the same as a number, to sort by.
-- ranks: our professions, as ns.Sources.ProfessionRanks gives them.
function ns.Sources.Lacks(source, prof, ranks)
  local out, skill = {}, source.skill or 0
  if skill > (ranks[prof] or 0) then out.skill, out[1] = skill, ("%s %d"):format(prof, skill) end
  out[#out + 1] = ns.Sources.LacksLevel(source.level)
  if source.lacks then out[#out + 1] = C_Spell.GetSpellName(source.lacks) or "A specialization" end
  return out
end
