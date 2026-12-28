-- Finds recipes the character can learn: from items or trainers.
local _, ns = ...

-- The skill a recipe item asks for, as in "Requires Leatherworking (130)", and whether we have it. Nil when it is not our profession.
local function skillFor(item, ranks)
  local tip = C_TooltipInfo.GetItemByID(item)
  if not tip or not tip.lines or #tip.lines < 2 then ns.Sources.loading = true return end
  for _, line in ipairs(tip.lines) do
    for prof, rank in pairs(ranks) do
      local _, at = (line.leftText or ""):find(prof .. " (", 1, true)
      local need = at and tonumber(line.leftText:match("^%d+", at + 1))
      if need then return need, need <= rank end
    end
  end
end

-- What a recipe item costs and where: "bags" when we have it, "vendor" or "ah". Nil when this character cannot buy it.
local function lesson(item)
  if ns.Owned(item) > 0 then -- it costs what selling it would bring
    local sale = ns.Sources.Sellable(item) and ns.Sources.Price(item)
    return sale and ns.Planner.Net(sale.now) or 0, "bags"
  end
  if #ns.Vendors(item) > 0 and not ns.Sources.VendorBlocked(item) then
    -- Vendors ask four times what they pay, until we have seen the real price.
    local seen = ns.Sources.VendorPrice(item)
    local cost = seen or select(11, C_Item.GetItemInfo(item))
    if not cost then ns.Sources.RequestItem(item) return end
    if cost > 0 then return seen or cost * 4, "vendor", not seen end
  end
  local ah = ns.Sources.Price(item)
  return ah and ah.now, "ah"
end

-- First what we have the skill for, then what has a known price, then the cheapest.
local function before(a, b)
  if (a.skill or 0) ~= (b.skill or 0) then return (a.skill or 0) < (b.skill or 0) end
  if a.ask ~= b.ask then return b.ask end
  return a.cost < b.cost
end

-- Every way we know to learn a recipe, best first: { item, cost, from, about, skill, who, ask }. A new source only adds its own here.
-- about: the cost is an estimate. ask: it is not known, only the trainer tells. skill: what the profession must reach first,
-- nil when it already has. who: a trainer by name, or a list of NPC IDs. told: what a trainer said, false when he refused.
local function ways(id, r, ranks, told)
  local out = {}
  for _, item in ipairs(r.items or {}) do
    local cost, from, about = lesson(item)
    local skill, enough
    if cost then skill, enough = skillFor(item, ranks) end
    if skill then out[#out + 1] = { item = item, cost = cost, from = from, about = about, skill = not enough and skill or nil } end
  end
  local rank, t = ranks[r.prof], told
  if t == nil then t = ns.TaughtBy(id) end -- what he said himself counts more
  if t and rank and UnitLevel("player") >= (t.level or 0) then
    out[#out + 1] = { cost = t.cost or 0, ask = not t.cost or nil, from = "trainer", who = t.who, skill = t.skill > rank and t.skill or nil }
  end
  table.sort(out, before)
  return out
end

-- What trainers told us, by recipe. A name that two recipes share tells nothing.
local function told()
  local byName, out = {}, {}
  for id in pairs(ns.char.lessons) do
    local name = C_Spell.GetSpellName(id)
    if name and ns.char.taught[name] ~= nil then byName[name] = byName[name] == nil and id or false end
  end
  for name, id in pairs(byName) do if id then out[id] = ns.char.taught[name] end end
  return out
end

-- The spells of the ranks after the first, by the spell of the profession. Each raises the cap by as much.
local RANK = 75
local RANKS = {
  [2259] = { 3101, 3464, 11611 }, [2018] = { 3100, 3538, 9785 }, [7411] = { 7412, 7413, 13920 }, [4036] = { 4037, 4038, 12656 },
  [2108] = { 3104, 3811, 10662 }, [3908] = { 3909, 3910, 12180 }, [2550] = { 3102, 3413, 18260 }, [3273] = { 3274, 7924, 10846 },
}
-- How we call the rank after this cap: the game may give all ranks one name.
function ns.RankName(prof, cap) return ("%s up to %d"):format(prof, cap + RANK) end

-- The next rank of each profession that we can learn now, in the same form as a recipe. learn.cap: the one it raises.
-- learn.room: the skill points it makes possible, as far as a recipe gives any.
local function addRanks(out, ranks, caps)
  local grey = {}
  for _, list in ipairs({ ns.char.recipes, ns.char.lessons }) do
    for _, r in pairs(list) do grey[r.prof] = math.max(grey[r.prof] or 0, r.grey or 0) end
  end
  for first, spells in pairs(RANKS) do
    local prof = C_Spell.GetSpellName(first)
    local rank, cap = ranks[prof], caps[prof]
    local id = rank and spells[cap / RANK]
    local room = id and math.min(RANK, (grey[prof] or 0) - cap) or 0
    if room > 0 then
      local function add(way, t)
        if rank < t.skill or UnitLevel("player") < (t.level or 0) then return end
        way.recipe, way.prof, way.cap, way.room, way.name = id, prof, cap, room, ns.RankName(prof, cap)
        out[#out + 1] = { learn = way }
      end
      local t = ns.char.taught[ns.RankName(prof, cap)]
      if t == nil then t = ns.TaughtBy(id) end
      if t then add({ cost = t.cost or 0, ask = not t.cost or nil, from = "trainer", who = t.who }, t) end
      for item, book in pairs(ns.RankBooks(id)) do
        local cost, from, about = lesson(item)
        if cost then add({ item = item, cost = cost, from = from, about = about }, book) end
      end
    end
  end
end

-- True once a recipe is known, or the cap of a rank was raised.
function ns.Sources.Learned(l)
  if not l.cap then return ns.Sources.Knows(l.recipe) end
  local _, caps = ns.Sources.ProfessionRanks()
  return caps[l.prof] ~= l.cap
end

-- Recipes of our professions that this character does not know, as the game lists them. Like Opportunities(), each with learn:
-- one of ways(), with its recipe and prof. Another way to learn the same one follows only when it costs less.
function ns.Sources.Learnable()
  local out = {}
  if ns.FindRecipeItems(ns.char.lessons) then ns.Sources.loading = true return out end
  local ranks, caps = ns.Sources.ProfessionRanks()
  local trainers = told()
  addRanks(out, ranks, caps)
  for id, r in pairs(ns.char.lessons) do
    ns.Pause()
    if not ns.Sources.Knows(id) and ns.Sources.Price(r.output) and ns.Sources.Sellable(r.output) then
      local least = math.huge
      for _, way in ipairs(ways(id, r, ranks, trainers[id])) do
        if way.cost < least then
          least, way.recipe, way.prof = way.cost, id, r.prof
          out[#out + 1] = setmetatable({ learn = way }, { __index = r })
        end
      end
    end
  end
  return out
end
