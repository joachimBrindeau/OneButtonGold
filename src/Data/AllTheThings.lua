-- Adapts the database of AllTheThings: which trainers teach a recipe, and the skill it takes. It does not know what they ask.
local _, ns = ...

local HEADERS = 4 -- most headers between a recipe and the list that its trainers share, as in AllTheThings itself
local teachers = {} -- by list: the IDs of the trainers who share it

-- A list belongs to a rank of the profession, which is a recipe in it too, or to a specialization, which we must have.
local function open(list)
  local spell = list.type == "sr" and list.headerID -- "sr": the header is a spell with a rank
  if not spell or C_SpellBook.IsSpellKnown(spell) then return true end
  for _, r in ipairs(list.g or {}) do if r.recipeID == spell and r.rank then return true end end
end

-- The entries of a recipe or a rank. Nil without the database, or while it still loads.
local function entries(id)
  local att = ATTC
  if not (att and att.GetRawField and att.GetRawFieldContainer) then return end
  if not att.GetRawFieldContainer("recipeID") then ns.Sources.loading = true return end
  return att.GetRawField("recipeID", id) or {}
end

-- The items that teach a rank of a profession, as { [item] = { skill, level } }.
function ns.RankBooks(id)
  local out = {}
  for _, r in ipairs(entries(id) or {}) do
    if r.itemID and r.learnedAt then out[r.itemID] = { skill = r.learnedAt, level = r.lvl or 0 } end
  end
  return out
end

-- { skill, level, who }: who is a list of NPC IDs, as ns.Vendors takes it. Nil when no trainer on our side is known to teach it to us.
function ns.TaughtBy(recipe)
  local att = ATTC
  for _, r in ipairs(entries(recipe) or {}) do
    local list, up = r.parent, 1
    while list and not list.symselector and up < HEADERS do list, up = list.parent, up + 1 end
    local key = list and list.symselector
    if key and r.learnedAt and open(list) then
      local npcs = att.GetRawField("symselectorRef", key) or {}
      if not teachers[key] or #teachers[key] ~= #npcs then -- it fills its lists over many frames
        teachers[key] = {}
        for i, npc in ipairs(npcs) do teachers[key][i] = npc.npcID end
      end
      if #ns.Vendors(teachers[key]) > 0 then return { skill = r.learnedAt, level = r.lvl, who = teachers[key] } end
    end
  end
end
