-- Every way to get a recipe that this character does not know, in the form that ns.Planner.Route takes.
local _, ns = ...
local S = ns.Sources

-- Why the price of a way is unknown, in words. Nil when it is known.
function S.PriceUnknown(way) return way.ask and (way.from == "trainer" and "Only the trainer tells his price" or "Unknown until you visit") or nil end

-- Something more that a way needs before it is open.
function S.AddNeed(way, need)
  way.needs = way.needs or {}
  table.insert(way.needs, need)
end

local closed = {} -- by recipe or bag, and stop: { why, scanned }, a way that did not work since that scan
local function keyOf(way) return (way.recipe or "b" .. way.item) .. way.stop end
-- This way did not work: it needs why, until the next scan.
function S.Close(way, why) closed[keyOf(way)] = { why = why, scanned = ns.char.scanned } end
function S.Closed(way)
  local c = way.stop and closed[keyOf(way)]
  return c and c.scanned == ns.char.scanned and c.why or nil
end

-- Adds a way, with what it still needs. from: "bags", "vendor", "trainer", "ah", "quest" or "drop". where: anything ns.Nearest takes.
local TITLES = { bags = "You have these", ah = "Auction House" }
local function add(out, way, where, needs, near)
  ns.Pause() -- a world drop has hundreds of places
  near = near or where and ns.Nearest(where, out.from)
  way.place, way.title = near, way.title or TITLES[way.from] or near and near.name or type(where) == "string" and where or "Unknown place"
  way.stop = way.from .. way.title
  way.needs = needs[1] and { skill = needs.skill, standing = needs.standing, unpack(needs) } or nil
  out[#out + 1] = way
end

local function more(needs, source)
  local lacks = source.standing and S.LacksStanding(source.standing)
  local out = { skill = needs.skill, standing = needs.standing, unpack(needs) }
  if lacks and lacks ~= out[#out] then -- the item may have told it already
    out[#out + 1], out.standing = lacks, out.standing or source.standing
  end
  if source.event then out[#out + 1] = ns.NO_EVENT end
  return out
end

-- What an item asks before it can be learned, however we get it.
local function itemNeeds(id, item, prof, ranks)
  local asks = ns.ItemAsks(id, item)
  local need, enough = S.SkillFor(item, ranks, asks.skill)
  if enough == nil then return { "Its skill is still loading" } end
  return more(S.Lacks({ skill = need, level = asks.level, lacks = asks.lacks }, prof, ranks), asks)
end

-- What AllTheThings says a source asks: its gold, nil when it does not tell how much, and the other costs, nil when there are none.
local function priceOf(source)
  local gold, costs = S.SplitCosts(source.costs)
  return gold, costs[1] and costs or nil
end

-- source: what AllTheThings tells of this vendor. What we saw ourselves counts more.
-- ask: nobody knows the price. about: only AllTheThings does.
local function vendor(out, item, source, needs)
  if ns.char.refused[item] then return end
  local where = source.vendor or item
  local away = ns.AllAway(where)
  local near = ns.Nearest(where, out.from, nil, nil, away)
  local gold = ns.db.vendor[item]
  local who = near and near.name or not source.vendor and gold and gold.who or nil
  if gold and gold.who ~= who then gold = nil end
  local special = S.SpecialOffer(item, who)
  if S.SoldOut(special or gold) then return end
  local price, costs, known = nil, nil, special and special.costs
  if known then price, costs = special.price, known
  elseif not special and not source.vendor and not source.costs and S.LessonPrice(item) then price = S.LessonPrice(item)
  elseif not special and gold then price = gold.price
  elseif source.costs then price, costs = priceOf(source) end
  needs = more(needs, source)
  if away and not source.event then needs[#needs + 1] = ns.NOT_THERE end
  add(out, { from = "vendor", item = item, title = who, cost = price or 0, costs = costs,
    ask = price == nil or nil, about = costs and not known or nil,
    seconds = ns.Time.Pace("vendor") }, where, needs, near)
end

-- The first quest still to do before another. q: with before and any, as in ns.Quest. Nil when nothing is missing.
function S.MissingQuest(q)
  local missing
  for _, before in ipairs(q.before or {}) do
    local done = C_QuestLog.IsQuestFlaggedCompleted(before)
    if done and q.any then return end
    if not done then missing = missing or before end
  end
  return missing
end

local function quest(out, item, id, source, needs, prof, ranks)
  local q = ns.Quest(id)
  if not q or C_QuestLog.IsQuestFlaggedCompleted(id) and not q.again then return end
  needs = more(needs, { standing = q.standing or source.standing, event = source.event })
  local lacks = S.Lacks(q, prof, ranks) -- the skill and level of the quest itself
  if (lacks.skill or 0) > (needs.skill or 0) then -- the skill comes first, once
    if needs.skill then table.remove(needs, 1) end
    table.insert(needs, 1, table.remove(lacks, 1))
    needs.skill = lacks.skill
  elseif lacks.skill then table.remove(lacks, 1) end
  tAppendAll(needs, lacks)
  local missing = S.MissingQuest(q)
  if missing then
    local first = ns.Quest(missing)
    needs[#needs + 1] = "The quest " .. (first and first.name or missing)
  end
  local gold, costs = priceOf(source)
  add(out, { from = "quest", item = item, title = q.name, cost = gold or 0, costs = costs, ask = gold == nil or nil }, q.from[1], needs)
end

-- The nearest place of what drops an item. Many recipes drop from the same creatures, so it stays until we have moved.
local places, stood = {}, nil
local function placeOf(key, from)
  if not ns.SamePlace(stood, from) then places, stood = {}, from end
  places[key] = places[key] or ns.Nearest(key, from) -- none yet: its database may still load
  return places[key]
end

local function drop(out, item, key, known, needs)
  local d = known or {}
  local kills = ns.SourceOf(key) == "c" and d.sure and 1 / d.chance or nil
  add(out, { from = "drop", item = item, title = ns.SourceName(key), cost = 0, chance = d.chance, looted = d.looted,
    kills = kills, seconds = kills and kills * ns.Time.KILL }, key, needs, placeOf(key, out.from))
end

local function ofItem(out, id, item, r, ranks, sources)
  if S.AlreadyKnown(item) then return end
  local needs = itemNeeds(id, item, r.prof, ranks)
  if (r.have or ns.Owned(item)) > 0 then return add(out, { from = "bags", item = item, cost = 0, seconds = 0 }, nil, needs) end
  local first, chances, seen = #out, ns.Drops(item) or {}, {}
  local ah, known = S.Price(item), ns.ItemSources(item) or { drops = {}, quests = {} }
  if ah and ah.supply ~= 0 then add(out, { from = "ah", item = item, cost = ah.now, seconds = ns.Time.Pace("ah") }, "Auctioneer", needs) end
  local function once(key) local new = not seen[key] seen[key] = true return new end
  local sold
  for _, s in ipairs(sources) do
    if s.item == item then
      if s.vendor and #ns.Vendors(s.vendor) > 0 then sold = true vendor(out, item, s, needs)
      elseif s.quest and once("q" .. s.quest) then quest(out, item, s.quest, s, needs, r.prof, ranks) end
      for _, key in ipairs(s.drops or {}) do if once(key) then drop(out, item, key, chances[key], more(needs, s)) end end
    end
  end
  if not sold and (#ns.Vendors(item) > 0 or S.VendorPrice(item) or ns.db.special[item]) then vendor(out, item, {}, needs) end
  for _, q in ipairs(known.quests) do if once("q" .. q) then quest(out, item, q, {}, needs, r.prof, ranks) end end
  for _, key in ipairs(known.drops) do if once(key) then drop(out, item, key, chances[key], needs) end end
  for key, d in pairs(chances) do if once(key) then drop(out, item, key, d, needs) end end
  if #out == first and S.Sellable(item) then
    needs[#needs + 1] = "Not on sale now"
    add(out, { from = "ah", item = item, cost = 0 }, "Auctioneer", needs)
  end
end

local teaching -- the recipe items of Blizzard's data, by the spell they teach and by the item they make
-- The items that teach a recipe, by Blizzard's data: by its ID, or else by what it makes, unless the item names another recipe.
local function taughtBy(id, r)
  if not teaching then
    teaching = { {}, {} }
    for item, t in pairs(ns.Published.recipes or {}) do
      local by, key = teaching[t[2] > 0 and 1 or 2], t[2] > 0 and t[2] or t[1]
      by[key] = by[key] or {}
      table.insert(by[key], item)
    end
  end
  return teaching[1][id] or teaching[2][ns.Planner.Product(r)] or {}
end

-- The items that teach a recipe, from both databases, once each. Also returns the AllTheThings sources.
local function recipeItems(id, r)
  local sources, items = ns.RecipeSources(id), {}
  for _, item in ipairs(r.items or taughtBy(id, r)) do items[item] = true end
  for _, s in ipairs(sources) do if s.item then items[s.item] = true end end
  local list = {}
  for item in pairs(items) do if not ns.Absent(item) then list[#list + 1] = item end end
  table.sort(list) -- the same facts give the same route
  return list, sources
end

-- r: the recipe as saved, or the profession and books (items) of a rank. A bag has no id, only itself (items) and how many we have to wear.
-- ranks: our professions. told: what a trainer said himself, false when he refused.
function S.Ways(id, r, ranks, told)
  local list, sources = recipeItems(id, r)
  local out = { from = ns.Here() } -- once: a world drop has hundreds of places
  for _, s in ipairs(sources) do
    if not s.item and s.quest then quest(out, nil, s.quest, s, {}, r.prof, ranks) end -- it teaches the recipe itself
  end
  for _, item in ipairs(list) do ofItem(out, id, item, r, ranks, sources) end
  local t = told
  if t == nil then t = ns.TaughtBy(id) end -- what he said himself counts more
  if t then -- ask: the cost is not known, only he tells
    add(out, { from = "trainer", who = t.who, cost = t.cost or 0, ask = not t.cost or nil, seconds = ns.Time.Pace("vendor") },
      t.who, S.Lacks(t, r.prof, ranks))
  end
  for _, way in ipairs(out) do
    way.recipe, way.prof = id, r.prof
    local why = S.Closed(way)
    if why then S.AddNeed(way, why) end
  end
  return out
end
