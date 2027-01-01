-- Every way to get a recipe that this character does not know, in the form that ns.Planner.Route takes.
local _, ns = ...
local S = ns.Sources

-- The kind and ID of a balance key.
function S.CostOf(key) return key:sub(1, 1), tonumber(key:sub(2)) end
-- What we hold: "c" and a currency, "i" and an item in the bags, "f" and a faction, or "g" for copper.
function S.Have(key)
  local kind, id = S.CostOf(key)
  if key == "g" then return GetMoney() end
  if kind == "i" then return ns.Bags(id) end
  if kind == "f" then
    local data = C_Reputation.GetFactionDataByID(id)
    return data and data.currentStanding
  end
  local info = C_CurrencyInfo.GetCurrencyInfo(id)
  if info then return info.quantity end
end

function S.BalanceName(key)
  if key == "g" then return "gold" end
  local kind, id = S.CostOf(key)
  if kind == "i" then return ns.Name(id) end
  local info = kind == "c" and C_CurrencyInfo.GetCurrencyInfo(id) or kind == "f" and C_Reputation.GetFactionDataByID(id)
  return info and info.name or (kind == "c" and "currency " or "faction ") .. id
end

-- What a way costs, gold and all. have: also what we have of it.
function S.CostText(price, costs, have)
  local out = { (price > 0 or not costs) and ns.Money(price) or nil }
  for _, c in ipairs(costs or {}) do
    local name = S.BalanceName(c.key)
    local held = have and S.Have(c.key)
    out[#out + 1] = (held and ("%d of "):format(held) or "") .. (c.qty or "Unknown") .. " " .. name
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
  if data and data.currentStanding and data.currentStanding >= standing[2] then return end
  return ("%d standing with %s"):format(standing[2], data and data.name or "faction " .. standing[1])
end

-- Adds a way, with what it still needs. from: "bags", "vendor", "trainer", "ah", "quest" or "drop". where: anything ns.Nearest takes.
local TITLES = { bags = "You have these", ah = "Auction House" }
local function add(out, way, where, needs, near)
  ns.Pause() -- a world drop has hundreds of places
  near = near or where and ns.Nearest(where)
  way.place, way.title = near, way.title or TITLES[way.from] or near and near.name or type(where) == "string" and where or "Unknown place"
  way.stop = way.from .. way.title
  way.needs = needs[1] and { skill = needs.skill, standing = needs.standing, unpack(needs) } or nil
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
  if enough == nil then return { "Its skill is still loading" } end
  return need and not enough and skillNeed(prof, need) or {}
end
local function more(needs, source)
  local lacks = source.standing and lacking(source.standing)
  local out = { skill = needs.skill, unpack(needs) }
  if lacks then out[#out + 1], out.standing = lacks, source.standing end
  if source.event then out[#out + 1] = "Its event is not running" end
  return out
end

-- source: what AllTheThings tells of this vendor. What we saw ourselves counts more.
-- ask: nobody knows the price. about: only AllTheThings does.
local function vendor(out, item, source, needs)
  if ns.char.refused[item] then return end
  local where = source.vendor or item
  local near = ns.Nearest(where)
  local gold = ns.db.vendor[item]
  local who = near and near.name
  if not who and gold and gold.who then
    for _, spot in ipairs(ns.char.spots[gold.who] or {}) do
      if spot == near then who = gold.who break end
    end
    if not who and not source.vendor then who = gold.who end
  end
  if gold and gold.who ~= who then gold = nil end
  local special = S.SpecialOffer(item, who)
  if special and special.stock == 0 then return end
  if not special and gold and gold.stock == 0 then return end
  local price, costs, known = nil, nil, special and special.costs
  if known then price, costs = special.price, known
  elseif not special and not source.vendor and not source.costs and S.LessonPrice(item) then price = S.LessonPrice(item)
  elseif not special and gold then price = gold.price
  else
    if source.costs then price = 0 end
    for _, c in ipairs(source.costs or {}) do
      if c.key == "g" then price = c.qty else costs = costs or {} costs[#costs + 1] = c end
    end
  end
  add(out, { from = "vendor", item = item, title = who, cost = price or 0, costs = costs,
    ask = price == nil or nil, about = costs and not known or nil,
    seconds = ns.Time.Pace("vendor") }, where, more(needs, source), near)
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
  if S.AlreadyKnown(item) then return end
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
