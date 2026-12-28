-- Every way to get a recipe that this character does not know, in the form that ns.Planner.Route takes.
local _, ns = ...
local S = ns.Sources

local VENDOR = 4 -- vendors ask four times what they pay, until we have seen the real price

local function standing(faction, value)
  local data = C_Reputation.GetFactionDataByID(faction)
  if data and data.currentStanding >= value then return end
  return ("%d standing with %s"):format(value, data and data.name or "faction " .. faction)
end

-- Adds a way, with what it still needs. from: "bags", "vendor", "trainer", "ah", "quest" or "drop". where: anything ns.Nearest takes.
local function add(out, way, where, needs)
  local near = where and ns.Nearest(where)
  way.place, way.name = near, way.name or near and near.name
  way.stop = way.from .. (way.name or way.item or way.recipe)
  way.needs = needs[1] and needs or nil
  out[#out + 1] = way
end

-- What an item asks before it can be learned.
local function skillNeeds(item, prof, ranks)
  local need, enough = S.SkillFor(item, ranks)
  return need and not enough and { ("%s %d"):format(prof, need) } or {}
end
local function more(needs, source)
  local lacks = source.standing and standing(source.standing[1], source.standing[2])
  local out = { unpack(needs) }
  if lacks then out[#out + 1] = lacks end
  if source.event then out[#out + 1] = "Its event is not running" end
  return out
end

-- source: what AllTheThings tells of this vendor. What we saw ourselves counts more.
local function vendor(out, item, source, needs)
  if S.VendorBlocked(item) then return end
  local seen, special = S.VendorPrice(item), ns.db.special[item]
  if special and special.stock == 0 then return end
  local costs = not seen and (special and special.costs or source.costs) or nil
  local estimate = not seen and not costs and select(11, C_Item.GetItemInfo(item))
  if not (seen or costs or estimate) then S.RequestItem(item) end
  add(out, { from = "vendor", item = item, cost = seen or special and special.price or estimate and estimate * VENDOR or 0, costs = costs,
    about = not (seen or special) or nil, seconds = ns.Time.Pace("vendor") }, source.vendor and { source.vendor } or item, more(needs, source))
end

local function quest(out, item, id, source, needs)
  local q = ns.Quest(id)
  if not q or C_QuestLog.IsQuestFlaggedCompleted(id) and not q.again then return end
  needs = more(needs, { standing = q.standing or source.standing, event = source.event })
  if UnitLevel("player") < q.level then needs[#needs + 1] = "Level " .. q.level end
  local missing, done
  for _, before in ipairs(q.before) do
    if C_QuestLog.IsQuestFlaggedCompleted(before) then done = true else missing = missing or before end
  end
  if missing and not (q.any and done) then
    local first = ns.Quest(missing)
    needs[#needs + 1] = "The quest " .. (first and first.name or missing)
  end
  add(out, { from = "quest", item = item, quest = id, name = q.name, cost = 0, costs = source.costs }, q.from[1], needs)
end

local function drop(out, item, key, known, needs)
  local d = known or {}
  local kills = ns.SourceOf(key) == "c" and d.sure and 1 / d.chance or nil
  add(out, { from = "drop", item = item, source = key, name = ns.SourceName(key), cost = 0, chance = d.chance, looted = d.looted,
    kills = kills, seconds = kills and kills * ns.Time.KILL }, key, needs)
end

local function ofItem(out, item, r, ranks, sources)
  local needs = skillNeeds(item, r.prof, ranks)
  if ns.Owned(item) > 0 then return add(out, { from = "bags", item = item, cost = 0, seconds = 0 }, nil, needs) end
  local first, chances, seen = #out, ns.Drops(item) or {}, {}
  local ah, known = S.Price(item), ns.ItemSources(item) or { drops = {}, quests = {} }
  if ah then add(out, { from = "ah", item = item, cost = ah.now, seconds = ns.Time.Pace("ah") }, "Auctioneer", needs) end
  local function once(key) local new = not seen[key] seen[key] = true return new end
  local sold
  for _, s in ipairs(sources) do
    if s.item == item then
      if s.vendor and #ns.Vendors({ s.vendor }) > 0 then sold = true vendor(out, item, s, needs)
      elseif s.quest and once("q" .. s.quest) then quest(out, item, s.quest, s, needs) end
      for _, key in ipairs(s.drops or {}) do if once(key) then drop(out, item, key, chances[key], more(needs, s)) end end
    end
  end
  if not sold and (#ns.Vendors(item) > 0 or S.VendorPrice(item) or ns.db.special[item]) then vendor(out, item, {}, needs) end
  for _, id in ipairs(known.quests) do if once("q" .. id) then quest(out, item, id, {}, needs) end end
  for _, key in ipairs(known.drops) do if once(key) then drop(out, item, key, chances[key], needs) end end
  for key, d in pairs(chances) do if once(key) then drop(out, item, key, d, needs) end end
  if #out == first and not S.Bound(item) then
    needs[#needs + 1] = "Not on sale now"
    add(out, { from = "ah", item = item, cost = 0 }, "Auctioneer", needs)
  end
end

-- r: the recipe as saved. ranks: our professions. told: what a trainer said himself, false when he refused.
function S.Ways(id, r, ranks, told)
  local out, sources, items = {}, ns.RecipeSources(id), {}
  for _, item in ipairs(r.items or {}) do items[item] = true end
  for _, s in ipairs(sources) do
    if s.item then items[s.item] = true
    elseif s.quest then quest(out, nil, s.quest, s, {}) end -- it teaches the recipe itself
  end
  local list = {}
  for item in pairs(items) do list[#list + 1] = item end
  table.sort(list) -- the same facts give the same route
  for _, item in ipairs(list) do ofItem(out, item, r, ranks, sources) end
  local t = told
  if t == nil then t = ns.TaughtBy(id) end
  if t then
    local needs = {}
    if t.skill > (ranks[r.prof] or 0) then needs[1] = ("%s %d"):format(r.prof, t.skill) end
    if (t.level or 0) > UnitLevel("player") then needs[#needs + 1] = "Level " .. t.level end
    if t.lacks then needs[#needs + 1] = C_Spell.GetSpellName(t.lacks) or "A specialization" end
    add(out, { from = "trainer", recipe = id, who = t.who, cost = t.cost or 0, ask = not t.cost or nil, seconds = ns.Time.Pace("vendor") }, t.who, needs)
  end
  return out
end
