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

-- What an item asks before it teaches a recipe, however we get it: { skill, lacks, standing }, each nil when unknown or not asked.
-- lacks: the spell of a specialization we do not have. standing: { faction, value }.
function ns.ItemAsks(recipe, item)
  local out, special = {}, ATTC and ATTC.SkillDB and ATTC.SkillDB.SpecializationSpells or {}
  for _, r in ipairs(entries(recipe) or {}) do
    if r.itemID == item then
      local spell = r.requireSkill -- the spell of a specialization, or else the ID of the profession
      if spell and special[spell] and not C_SpellBook.IsSpellKnown(spell) then out.lacks = spell end
      out.skill, out.standing = out.skill or r.learnedAt, out.standing or r.minReputation
    end
  end
  return out
end

-- Item, currency and copper costs as { key, qty }, or nil if none.
local function costsOf(o, out, default)
  out = out or {}
  for _, c in ipairs(type(o.cost) == "table" and o.cost or {}) do
    if c[1] == "c" or c[1] == "i" then out[#out + 1] = { key = c[1] .. c[2], qty = c[3] or default }
    elseif c[1] == "g" then out[#out + 1] = { key = "g", qty = c[2] } end
  end
  return out[1] and out or nil
end

local recipeSellers = {} -- by NPC ID, as ns.Vendors remembers places by list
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
      recipeSellers[from.npcID] = recipeSellers[from.npcID] or { from.npcID }
      way.vendor = recipeSellers[from.npcID]
    else
      way.drops = {}
      if from then way.drops[1] = from.npcID and "c" .. from.npcID or "o" .. from.objectID end
      for _, npc in ipairs(r.crs or { r.cr }) do way.drops[#way.drops + 1] = "c" .. npc end
    end
    way.costs, way.standing = costsOf(r, nil, 1) or from and costsOf(from, nil, 1), r.minReputation or from and from.minReputation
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

local cached
if ATTC and ATTC.AddEventHandlerOnce then
  ATTC.AddEventHandlerOnce("OnDataCached", function()
    cached = true
    if ns.ATTExchangesCached then ns.ATTExchangesCached() end
  end)
end

function ns.ATTExchangesReady() return cached == true end

-- A vendor entry without a faction restriction serves both sides. Other NPC references do not count.
function ns.ATTSellerFriendly(id)
  local att = ATTC
  local vendors = att and att.HeaderConstants and att.HeaderConstants.VENDORS
  if not (vendors and att.GetRawField and att.GetRelativeField and att.AddEventHandlerOnce) then return false end
  if not cached then ns.Sources.loading = true return nil end
  for _, npc in ipairs(att.GetRawField("npcID", id) or {}) do
    if npc.npcID == id and att.GetRelativeField(npc, "headerID", vendors) and not att.GetRelativeField(npc, "nmr", true) then
      return true
    end
  end
  return false
end

local function standingOf(group)
  local min, max
  while group and not (min and max) do
    min, max = min or group.minReputation, max or group.maxReputation
    group = group.parent
  end
  return { min = min, max = max }
end

local function mergedCosts(costs, starter)
  local byKey, out = {}, {}
  for _, cost in ipairs(costs) do
    local total = byKey[cost.key]
    if total then
      total.qty = total.qty and cost.qty and total.qty + cost.qty
    else
      byKey[cost.key], out[#out + 1] = cost, cost
    end
  end
  if starter then
    local key = "i" .. starter
    local total = byKey[key]
    if not total then out[#out + 1] = { key = key, qty = 1 }
    elseif total.qty then total.qty = math.max(total.qty, 1) end
  end
  table.sort(out, function(a, b) return a.key < b.key end)
  return out
end

local function questExchange(q, id)
  local starters = rawget(q, "qss")
  if starters and #starters > 1 then return end -- an exchange can name only one starter
  local starter = rawget(q, "qs") or starters and starters[1]
  local costs = {}
  for _, child in ipairs(q.g or {}) do
    if child.objectiveID then costsOf(child, costs) end
  end
  if costs[1] or starter then
    return { id = "q" .. id, by = { quest = id, starter = starter }, takes = { mergedCosts(costs, starter) }, limits = standingOf(q) }
  end
end

local function offerOf(item)
  local id = item.itemID
  if not id then return end
  local costs = costsOf(item)
  local currency
  for _, c in ipairs(costs or {}) do if c.key:sub(1, 1) == "c" then currency = true end end
  if not currency then return end
  local vendor = item.parent
  while vendor and not vendor.npcID do
    if vendor.questID or vendor.itemID then return end
    vendor = vendor.parent
  end
  if not vendor then return end
  local limits = standingOf(item)
  local bound = rawget(item, "b") == 1 or nil
  costs = mergedCosts(costs)
  local terms = {}
  for i, c in ipairs(costs) do terms[i] = c.key .. "=" .. tostring(c.qty) end
  table.sort(terms) -- Keep the same IDs for prices that already had one cost per key.
  local key = id .. ":" .. table.concat(terms, ",") .. ":" .. table.concat(limits.min or {}, ",") .. ":" .. table.concat(limits.max or {}, ",")
  return key, vendor.npcID, { by = { vendor = {}, item = id }, takes = { costs }, gives = { { key = "i" .. id, qty = 1 } }, limits = limits, bound = bound }
end

local function purchases(visit)
  local offers = {}
  for _, groups in pairs(ATTC.GetRawFieldContainer("currencyIDAsCost") or {}) do
    for _, item in ipairs(groups) do
      local key, npc, offer = offerOf(item)
      if key then
        local r = offers[key] or offer
        offers[key], r.bound = r, r.bound or offer.bound
        local sellers, known = r.by.vendor, false
        for _, seller in ipairs(sellers) do if seller == npc then known = true break end end
        if not known then sellers[#sellers + 1] = npc end
      end
      ns.Pause()
    end
  end
  for key, r in pairs(offers) do
    local sellers = r.by.vendor
    table.sort(sellers)
    r.id, r.place = "v" .. key, sellers
    visit(r)
  end
end

function ns.EachATTExchange(visit)
  if not cached then return end
  for id, groups in pairs(ATTC.GetRawFieldContainer("questID") or {}) do
    for _, q in ipairs(groups) do
      if q.key == "questID" and not q.objectiveID and not q.nmr and not q.nmc then
        local r = questExchange(q, id)
        if r then visit(r) end
      end
    end
    ns.Pause()
  end
  for id, groups in pairs(ATTC.GetRawFieldContainer("itemID") or {}) do
    for _, item in ipairs(groups) do
      local children = item.key == "itemID" and item.itemID == id and rawget(item, "spellID") and item.g
      local result = children and #children == 1 and children[1]
      if result and result.key == "itemID" and result.itemID ~= id then
        visit({ id = "u" .. id, by = { use = id }, gives = { { key = "i" .. result.itemID, qty = 1 } } })
      end
    end
    ns.Pause()
  end
  purchases(visit)
end
