-- Adapts the database of AllTheThings: which trainers teach a recipe, and the skill it takes. It does not know what they ask.
local _, ns = ...

-- Whether its database can be asked: not when it is missing, or has changed.
function ns.HasAllTheThings() return ATTC ~= nil and ATTC.GetRawField ~= nil and ATTC.GetRawFieldContainer ~= nil end

local HEADERS = 4 -- most headers between a recipe and the list that its trainers share, as in AllTheThings itself
local teachers = {} -- by list: the IDs of the trainers who share it

-- A list belongs to a rank of the profession, which is a recipe in it too, or to a specialization, which we must have.
local function open(list)
  local spell = list.type == "sr" and list.headerID -- "sr": the header is a spell with a rank
  if not spell or C_SpellBook.IsSpellKnown(spell) then return true end
  for _, r in ipairs(list.g or {}) do if r.recipeID == spell and r.rank then return true end end
end

local cached -- true once all its lists are filled, which takes many frames
if ATTC and ATTC.AddEventHandlerOnce then
  ATTC.AddEventHandlerOnce("OnDataCached", function()
    cached = true
    if ns.ATTExchangesCached then ns.ATTExchangesCached() end
  end)
end

function ns.ATTExchangesReady() return cached == true end

-- The database. Nil when it is missing or has changed, or while it still loads: then also true, and the caller should look again.
local function database()
  if not ns.HasAllTheThings() then return end
  local att = ATTC
  if att.AddEventHandlerOnce and not cached or not att.GetRawFieldContainer("recipeID") then
    ns.Sources.loading, ns.Sources.awaited = true, "AllTheThings"
    return nil, true
  end
  return att
end

-- The entries of a recipe or a rank. None without the database, or while it still loads.
local function entries(id)
  local att = id and database() -- a bag teaches no recipe
  return att and att.GetRawField("recipeID", id) or {}
end

local rankSpells -- by skill line and rank
-- The spell of a rank of a profession, by its skill line. 1: the first rank. Nil without the database, or while it still loads.
function ns.RankSpell(skillLine, rank)
  local att = database()
  if att and not rankSpells then
    rankSpells = {}
    for id, list in pairs(att.GetRawFieldContainer("recipeID")) do
      for _, r in ipairs(list) do
        if r.rank and r.requireSkill then
          GetOrCreateTableEntry(rankSpells, r.requireSkill)[r.rank] = id
        end
      end
    end
  end
  return att and rankSpells[skillLine] and rankSpells[skillLine][rank]
end

-- The items that teach a rank of a profession. ns.ItemAsks tells what each asks.
function ns.RankBooks(id)
  local out = {}
  for _, r in ipairs(entries(id)) do out[#out + 1] = r.itemID end
  return out
end

-- What an item asks before it teaches a recipe or a rank, however we get it: { skill, level, lacks, standing }, each nil when unknown or not asked.
-- lacks: the spell of a specialization we do not have. standing: { faction, value }.
-- AllTheThings tells it, but the standing comes from Blizzard's data when that has it.
local STANDING = { [4] = 3000, [5] = 9000, [6] = 21000, [7] = 42000 } -- where friendly, honored, revered and exalted begin
function ns.ItemAsks(recipe, item)
  local out, special = {}, ATTC and ATTC.SkillDB and ATTC.SkillDB.SpecializationSpells or {}
  for _, r in ipairs(entries(recipe) or {}) do
    if r.itemID == item then
      local spell = r.requireSkill -- the spell of a specialization, or else the ID of the profession
      if spell and special[spell] and not C_SpellBook.IsSpellKnown(spell) then out.lacks = spell end
      out.skill, out.level, out.standing = out.skill or r.learnedAt, out.level or r.lvl, out.standing or r.minReputation
    end
  end
  local told = (ns.Published.recipes or {})[item]
  if told and STANDING[told[6]] then out.standing = { told[5], STANDING[told[6]] } end
  return out
end

-- Item, currency and copper costs as { key, qty }, or nil if none. qty is nil when it does not tell.
local function costsOf(o, out)
  out = out or {}
  for _, c in ipairs(type(o.cost) == "table" and o.cost or {}) do
    if c[1] == "c" or c[1] == "i" then out[#out + 1] = { key = c[1] .. c[2], qty = c[3] }
    elseif c[1] == "g" then out[#out + 1] = { key = "g", qty = c[2] } end
  end
  return out[1] and out or nil
end

-- Adds up what is asked twice. starter: the item that begins a quest, which it takes too.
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
    local key = ns.Planner.ItemKey(starter)
    local total = byKey[key]
    if not total then out[#out + 1] = { key = key, qty = 1 }
    elseif total.qty then total.qty = math.max(total.qty, 1) end
  end
  return ns.Planner.SortBy(out, "key")
end

-- All that a quest takes: its own cost, which can be a plain number of copper, what its objectives ask, and the item that starts it.
-- Then that item, nil when there is none or more than one. Nil when nothing is known.
local function questCosts(q)
  local starters = rawget(q, "qss")
  local starter = rawget(q, "qs") or starters and #starters == 1 and starters[1] or nil
  local costs = type(q.cost) == "number" and { { key = "g", qty = q.cost } } or costsOf(q) or {}
  for _, child in ipairs(q.g or {}) do
    if child.objectiveID then costsOf(child, costs) end
  end
  if costs[1] or starter then return mergedCosts(costs, starter), starter end
end

ns.NO_EVENT = "Its event is not running"
-- Whether an event runs now, by its schedule: GetEventActive begins a week early, and keeps its answer after the end until a reload.
function ns.EventRuns(event)
  local events = ATTC.Modules and ATTC.Modules.Events
  if not (events and events.GetEventNextSchedule) then return true end
  local when, now = events.GetEventNextSchedule(event), C_DateAndTime.GetCurrentCalendarTime()
  local at = time({ year = now.year, month = now.month, day = now.monthDay, hour = now.hour, min = now.minute })
  return when and when.start <= at and at < when["end"] or false
end
-- What an entry, or else the nearest above it, tells in this field.
local function told(entry, field)
  while entry and not entry[field] do entry = entry.parent end
  return entry and entry[field]
end
-- True for an entry that needs an event which is not running.
local function outOfEvent(entry)
  local event = told(entry, "e")
  return event ~= nil and not ns.EventRuns(event)
end
local function allOver(list)
  for _, entry in ipairs(list) do if not outOfEvent(entry) then return false end end
  return list[1] ~= nil
end
-- True when all that is known of an item needs such an event: its sellers are not there.
function ns.EventOver(item)
  local att = database()
  return allOver(att and att.GetRawField("itemID", item) or {})
end
local visitors = {} -- by unit: his own entries when all of them need an event, else false
-- The same for a unit as in ns.Vendors. While the lists still load he counts as there: whoever plans waits for them by ns.EventOver.
function ns.VisitorAway(unit)
  if visitors[unit] == nil then
    if not ns.HasAllTheThings() or ATTC.AddEventHandlerOnce and not cached then return false end
    local npc, own = tonumber(unit:match("^Creature(%d+)$")), {}
    for _, entry in ipairs(npc and ATTC.GetRawField("npcID", npc) or {}) do
      if entry.npcID == npc then own[#own + 1] = entry end -- not a quest he gives
    end
    for _, entry in ipairs(own) do if not told(entry, "e") then own = {} break end end
    visitors[unit] = own[1] and own or false
  end
  return visitors[unit] and allOver(visitors[unit]) or false
end

local recipeSellers = {} -- by NPC ID, as ns.Vendors remembers places by list
-- Where a recipe comes from: { item, vendor, quest, drops, costs, standing, event } each. vendor: the seller, as ns.Vendors takes it. quest: its ID.
-- drops: keys as in ns.SourceOf. standing: { faction, value }. event: true while the event it needs is not running.
function ns.RecipeSources(recipe)
  local att, out = ATTC, {}
  local headers = att and att.HeaderConstants or {}
  for _, r in ipairs(entries(recipe)) do
    local way, from, up, sells = { item = r.itemID, event = outOfEvent(r) or nil }, nil, r, false
    while up do
      if up ~= r and not from and (up.questID or up.npcID or up.objectID) then from = up end
      if up.headerID and up.headerID == headers.VENDORS then sells = true end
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
    local costs = costsOf(r) or from and not from.questID and costsOf(from)
    way.costs = costs and mergedCosts(costs) or way.quest and questCosts(from) or nil
    way.standing = r.minReputation or from and from.minReputation
    if way.quest or way.vendor or way.drops[1] then out[#out + 1] = way end
  end
  return out
end

-- { skill, level, who, lacks }: who is a list of NPC IDs, as ns.Vendors takes it. lacks: the spell of a specialization we must have
-- first. Nil when no trainer on our side is known to teach it.
function ns.TaughtBy(recipe)
  local closed
  for _, r in ipairs(entries(recipe)) do
    local list, up = r.parent, 1
    while list and not list.symselector and up < HEADERS do list, up = list.parent, up + 1 end
    local key = list and list.symselector
    if key and r.learnedAt then
      local npcs = ATTC.GetRawField("symselectorRef", key) or {}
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

-- A vendor entry without a faction restriction serves both sides. Other NPC references do not count. Nil while it still loads.
function ns.ATTSellerFriendly(id)
  local att, loading = database()
  if loading then return nil end
  local vendors = att and att.HeaderConstants and att.HeaderConstants.VENDORS
  if not (vendors and att.GetRelativeField) then return false end
  for _, npc in ipairs(att.GetRawField("npcID", id) or {}) do
    if npc.npcID == id and att.GetRelativeField(npc, "headerID", vendors) and not att.GetRelativeField(npc, "nmr", true) then
      return true
    end
  end
  return false
end

-- What an exchange asks, see Store.lua: the standing and the event.
local function limitsOf(group)
  return { min = told(group, "minReputation"), max = told(group, "maxReputation"), event = told(group, "e") }
end

local function questExchange(q, id)
  local starters = rawget(q, "qss")
  if starters and #starters > 1 then return end -- an exchange can name only one starter
  local costs, starter = questCosts(q)
  return costs and { id = "q" .. id, by = { quest = id, starter = starter }, takes = { costs }, limits = limitsOf(q) }
end

local function offerOf(item)
  local id = item.itemID
  if not id then return end
  local costs = costsOf(item)
  local currency
  for _, c in ipairs(costs or {}) do if ns.Sources.CostOf(c.key) == "c" then currency = true end end
  if not currency then return end
  local vendor = item.parent
  while vendor and not vendor.npcID do
    if vendor.questID or vendor.itemID then return end
    vendor = vendor.parent
  end
  if not vendor then return end
  local limits = limitsOf(item)
  local bound = rawget(item, "b") == 1 or nil
  costs = mergedCosts(costs)
  local terms = {}
  for i, c in ipairs(costs) do terms[i] = c.key .. "=" .. tostring(c.qty) end
  table.sort(terms) -- Keep the same IDs for prices that already had one cost per key.
  local key = id .. ":" .. table.concat(terms, ",") .. ":" .. table.concat(limits.min or {}, ",") .. ":" .. table.concat(limits.max or {}, ",")
    .. (limits.event and ":e" .. limits.event or "") -- sellers of an event are no sellers after it
  return key, vendor.npcID, { by = { vendor = {}, item = id }, takes = { costs }, gives = ns.Planner.Balances(id, 1), limits = limits, bound = bound }
end

local function purchases(visit)
  local offers = {}
  for _, groups in pairs(ATTC.GetRawFieldContainer("currencyIDAsCost") or {}) do
    for _, item in ipairs(groups) do
      local key, npc, offer = offerOf(item)
      if key then
        local r = offers[key] or offer
        offers[key], r.bound = r, r.bound or offer.bound
        local sellers = r.by.vendor
        if not tContains(sellers, npc) then sellers[#sellers + 1] = npc end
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
        visit({ id = "u" .. id, by = { use = id }, gives = ns.Planner.Balances(result.itemID, 1) })
      end
    end
    ns.Pause()
  end
  purchases(visit)
end
