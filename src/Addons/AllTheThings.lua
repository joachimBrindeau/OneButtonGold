-- Adapts the database of AllTheThings: which trainers teach a recipe, and the skill it takes. It does not know what they ask.
local _, ns = ...

function ns.HasAllTheThings() return ATTC ~= nil end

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

-- What it costs besides gold, as { key, qty } each: "c" and a currency, or "i" and an item. Nil for nothing.
local function costsOf(o)
  local out = {}
  for _, c in ipairs(type(o.cost) == "table" and o.cost or {}) do
    if c[1] == "c" or c[1] == "i" then out[#out + 1] = { key = c[1] .. c[2], qty = c[3] or 1 } end
  end
  return out[1] and out or nil
end

local sellers = {} -- by NPC ID: a list of only him. The same one each time, as ns.Vendors remembers places by list
-- Where a recipe comes from: { item, vendor, quest, drops, costs, standing, event } each. vendor: the seller, as ns.Vendors takes it. quest: its ID.
-- drops: keys as in ns.SourceOf. standing: { faction, value }. event: true while the event it needs is not running.
function ns.RecipeSources(recipe)
  local att, out = ATTC, {}
  local events, headers = att and att.Modules and att.Modules.Events, att and att.HeaderConstants or {}
  for _, r in ipairs(entries(recipe) or {}) do
    local way, from, up, sells = { item = r.itemID }, nil, r, false
    while up do
      if up ~= r and not from and (up.questID or up.npcID or up.objectID) then from = up end
      if up.headerID and up.headerID == headers.VENDORS then sells = true end
      if up.e and events and events.GetEventActive and not events.GetEventActive(up.e) then way.event = true end
      up = up.parent
    end
    if from and from.questID then way.quest = from.questID
    elseif from and from.npcID and sells then
      sellers[from.npcID] = sellers[from.npcID] or { from.npcID }
      way.vendor = sellers[from.npcID]
    else
      way.drops = {}
      if from then way.drops[1] = from.npcID and "c" .. from.npcID or "o" .. from.objectID end
      for _, npc in ipairs(r.crs or { r.cr }) do way.drops[#way.drops + 1] = "c" .. npc end
    end
    way.costs, way.standing = costsOf(r) or from and costsOf(from), r.minReputation or from and from.minReputation
    if way.quest or way.vendor or way.drops[1] then out[#out + 1] = way end
  end
  return out
end

-- { skill, level, who, lacks }: who is a list of NPC IDs, as ns.Vendors takes it. lacks: the spell of a specialization we must have
-- first. Nil when no trainer on our side is known to teach it.
function ns.TaughtBy(recipe)
  local att, closed = ATTC, nil
  for _, r in ipairs(entries(recipe) or {}) do
    local list, up = r.parent, 1
    while list and not list.symselector and up < HEADERS do list, up = list.parent, up + 1 end
    local key = list and list.symselector
    if key and r.learnedAt then
      local npcs = att.GetRawField("symselectorRef", key) or {}
      if not teachers[key] or #teachers[key] ~= #npcs then -- it fills its lists over many frames
        teachers[key] = {}
        for i, npc in ipairs(npcs) do teachers[key][i] = npc.npcID end
      end
      if #ns.Vendors(teachers[key]) > 0 then
        local taught = { skill = r.learnedAt, level = r.lvl, who = teachers[key] }
        if open(list) then return taught end
        taught.lacks = list.headerID
        closed = closed or taught
      end
    end
  end
  return closed
end
