-- Every way to get a recipe that this character does not know, in the form that ns.Planner.Route takes.
local _, ns = ...
local S = ns.Sources

-- What a special cost is: "c" and a currency, or "i" and an item. Returns the letter and the ID.
function S.CostOf(key) return key:sub(1, 1), tonumber(key:sub(2)) end
-- How many we can spend of it. Of an item, those in the bags.
function S.Have(key)
  local kind, id = S.CostOf(key)
  if kind == "i" then return ns.Bags(id) end
  local info = C_CurrencyInfo.GetCurrencyInfo(id)
  return info and info.quantity or 0
end
-- What a way costs, gold and all. have: also what we have of it.
function S.CostText(price, costs, have)
  local out = { (price > 0 or not costs) and ns.Money(price) or nil }
  for _, c in ipairs(costs or {}) do
    local kind, id = S.CostOf(c.key)
    local currency = kind == "c"
    local info = currency and C_CurrencyInfo.GetCurrencyInfo(id)
    local name = info and info.name or currency and "currency " .. id or ns.Name(id)
    out[#out + 1] = (have and ("%d of "):format(S.Have(c.key)) or "") .. c.qty .. " " .. name
  end
  return table.concat(out, ", ")
end

-- Who teaches a recipe or a rank. told: what a trainer said himself, which counts more, false when he refused.
function S.Teacher(id, told)
  if told == nil then return ns.TaughtBy(id) end
  return told
end
-- The way to learn from him. ask: the cost is not known, only he tells.
function S.TrainerWay(t) return { from = "trainer", who = t.who, cost = t.cost or 0, ask = not t.cost or nil } end

-- Something more that a way needs before it is open.
function S.AddNeed(way, need)
  way.needs = way.needs or {}
  table.insert(way.needs, need)
end

local closed = {} -- by recipe and stop: { why, scanned }, a way that did not work since that scan
-- This way did not work: it needs why, until the next scan.
function S.Close(way, why) closed[way.recipe .. way.stop] = { why = why, scanned = ns.char.scanned } end
function S.Closed(way)
  local c = closed[way.recipe .. way.stop]
  return c and c.scanned == ns.char.scanned and c.why or nil
end

-- What is missing of a standing, { faction, value }. Nil when it is enough.
local function lacking(standing)
  local data = C_Reputation.GetFactionDataByID(standing[1])
  if data and data.currentStanding >= standing[2] then return end
  return ("%d standing with %s"):format(standing[2], data and data.name or "faction " .. standing[1])
end

-- Adds a way, with what it still needs. from: "bags", "vendor", "trainer", "ah", "quest" or "drop". where: anything ns.Nearest takes.
local TITLES = { bags = "You have these", ah = "Auction House" }
local function add(out, way, where, needs)
  local near = where and ns.Nearest(where)
  way.place, way.title = near, way.title or TITLES[way.from] or near and near.name or type(where) == "string" and where or "Unknown place"
  way.stop = way.from .. way.title
  way.needs = needs[1] and { skill = needs.skill, unpack(needs) } or nil -- its own: more may be added to it
  out[#out + 1] = way
end

-- Adds the level, when ours is lower.
local function needLevel(needs, level)
  if UnitLevel("player") < (level or 0) then needs[#needs + 1] = "Level " .. level end
end

-- The need for more skill. skill: the same as a number, to sort by.
local function skillNeed(prof, skill) return { skill = skill, ("%s %d"):format(prof, skill) } end
-- What an item asks before it can be learned.
local function skillNeeds(item, prof, ranks)
  local need, enough = S.SkillFor(item, ranks)
  return need and not enough and skillNeed(prof, need) or {}
end
local function more(needs, source)
  local lacks = source.standing and lacking(source.standing)
  local out = { skill = needs.skill, unpack(needs) }
  if lacks then out[#out + 1] = lacks end
  if source.event then out[#out + 1] = "Its event is not running" end
  return out
end

-- source: what AllTheThings tells of this vendor. What we saw ourselves counts more.
-- ask: nobody knows the price. about: only AllTheThings does.
local function vendor(out, item, source, needs)
  if S.VendorBlocked(item) then return end
  local seen, special = S.VendorPrice(item), ns.db.special[item]
  if special and special.stock == 0 then return end
  local known = special and special.costs
  local costs = not seen and (known or source.costs) or nil
  add(out, { from = "vendor", item = item, cost = seen or special and special.price or 0, costs = costs,
    ask = not (seen or costs) or nil, about = costs and not known or nil,
    seconds = ns.Time.Pace("vendor") }, source.vendor or item, more(needs, source))
end

local function quest(out, item, id, source, needs)
  local q = ns.Quest(id)
  if not q or C_QuestLog.IsQuestFlaggedCompleted(id) and not q.again then return end
  needs = more(needs, { standing = q.standing or source.standing, event = source.event })
  needLevel(needs, q.level)
  local missing, done
  for _, before in ipairs(q.before) do
    if C_QuestLog.IsQuestFlaggedCompleted(before) then done = true else missing = missing or before end
  end
  if missing and not (q.any and done) then
    local first = ns.Quest(missing)
    needs[#needs + 1] = "The quest " .. (first and first.name or missing)
  end
  add(out, { from = "quest", item = item, title = q.name, cost = 0, costs = source.costs }, q.from[1], needs)
end

local function drop(out, item, key, known, needs)
  local d = known or {}
  local kills = ns.SourceOf(key) == "c" and d.sure and 1 / d.chance or nil
  add(out, { from = "drop", item = item, title = ns.SourceName(key), cost = 0, chance = d.chance, looted = d.looted,
    kills = kills, seconds = kills and kills * ns.Time.KILL }, key, needs)
end

local function ofItem(out, item, r, ranks, sources)
  local needs = skillNeeds(item, r.prof, ranks)
  if ns.Owned(item) > 0 then return add(out, { from = "bags", item = item, cost = 0, seconds = 0 }, nil, needs) end
  local first, chances, seen = #out, ns.Drops(item) or {}, {}
  local ah, known = S.Price(item), ns.ItemSources(item) or { drops = {}, quests = {} }
  if ah and ah.supply ~= 0 then add(out, { from = "ah", item = item, cost = ah.now, seconds = ns.Time.Pace("ah") }, "Auctioneer", needs) end
  local function once(key) local new = not seen[key] seen[key] = true return new end
  local sold
  for _, s in ipairs(sources) do
    if s.item == item then
      if s.vendor and #ns.Vendors(s.vendor) > 0 then sold = true vendor(out, item, s, needs)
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

-- The items that teach a recipe, from both databases, once each. Also returns the AllTheThings sources.
function S.RecipeItems(id, r)
  local sources, items = ns.RecipeSources(id), {}
  for _, item in ipairs(r.items or {}) do items[item] = true end
  for _, s in ipairs(sources) do if s.item then items[s.item] = true end end
  local list = {}
  for item in pairs(items) do list[#list + 1] = item end
  table.sort(list) -- the same facts give the same route
  return list, sources
end

-- r: the recipe as saved. ranks: our professions. told: what a trainer said himself, false when he refused.
function S.Ways(id, r, ranks, told)
  local list, sources = S.RecipeItems(id, r)
  local out = {}
  for _, s in ipairs(sources) do
    if not s.item and s.quest then quest(out, nil, s.quest, s, {}) end -- it teaches the recipe itself
  end
  for _, item in ipairs(list) do ofItem(out, item, r, ranks, sources) end
  local t = S.Teacher(id, told)
  if t then
    local needs = t.skill > (ranks[r.prof] or 0) and skillNeed(r.prof, t.skill) or {}
    needLevel(needs, t.level)
    if t.lacks then needs[#needs + 1] = C_Spell.GetSpellName(t.lacks) or "A specialization" end
    local way = S.TrainerWay(t)
    way.seconds = ns.Time.Pace("vendor")
    add(out, way, t.who, needs)
  end
  for _, way in ipairs(out) do
    way.recipe, way.prof = id, r.prof
    local why = S.Closed(way)
    if why then S.AddNeed(way, why) end
  end
  return out
end
