-- Finds recipes the character can learn: from items or trainers.
local _, ns = ...

local bags = {} -- by item, whether it is a bag for all goods: it never changes, and a scan finds thousands of items
local function isBag(id)
  if bags[id] == nil then
    local _, _, _, _, _, class, kind = C_Item.GetItemInfoInstant(id)
    bags[id] = class == Enum.ItemClass.Container and kind == Enum.ItemContainerSubclass.Bag
  end
  return bags[id]
end

-- True for an item that can be a lesson: what teaches a recipe, or a bag for all goods.
function ns.Sources.MayTeach(item) return isBag(item) or select(6, C_Item.GetItemInfoInstant(item)) == Enum.ItemClass.Recipe end

-- What the tooltip of an item says. Nil while it still loads.
local tipLines = ns.Fact(function(item)
  local tip = C_TooltipInfo.GetItemByID(item)
  return tip and tip.lines and #tip.lines >= 2 and tip.lines or nil
end, ns.Sources.MayTeach) -- a scan brings thousands of others, and the game builds a tooltip at each look

-- The skill a recipe item asks for, as in "Requires Leatherworking (130)", and whether we have it. Nil and false when it is
-- not our profession, nil alone while its tooltip still loads.
-- The tooltip also shows what the recipe makes, which can ask for another skill to use. asked: the skill to learn it, as
-- ns.ItemAsks knows it. Without it the highest counts, so that we never come too early.
function ns.Sources.SkillFor(item, ranks, asked)
  local told = (ns.Published.recipes or {})[item] -- Blizzard's data needs no tooltip, which can take seconds to load
  local ours = told and told[4] > 0 and ranks[ns.Sources.ProfessionName(told[3])]
  if ours then return told[4], told[4] <= ours end
  local lines = tipLines(item)
  if not lines then
    ns.Sources.RequestItem(item)
    if ns.Absent(item) then return nil, false end
    return
  end
  local most, enough = nil, false
  for _, line in ipairs(lines) do
    for prof, rank in pairs(ranks) do
      local _, at = (line.leftText or ""):find(prof .. " (", 1, true)
      local need = at and tonumber(line.leftText:match("^%d+", at + 1))
      if need then need = asked or need end
      if need and need > (most or -1) then most, enough = need, need <= rank end
    end
  end
  return most, enough
end

-- What look() finds for a recipe, kept in kept unless some of it still loads: then only that recipe is looked at again.
function ns.Sources.Keep(kept, id, look)
  if kept[id] then return kept[id] end
  ns.Sources.loading = ns.Sources.loading and "before" -- still true for others, but not for this recipe
  local found = look()
  if ns.Sources.loading ~= true then kept[id] = found end
  ns.Sources.loading = ns.Sources.loading and true
  return found
end

-- True when the game says on a recipe item that we know what it teaches.
function ns.Sources.AlreadyKnown(item)
  for _, line in ipairs(tipLines(item) or {}) do if line.leftText == ITEM_SPELL_KNOWN then return true end end
  return false
end

-- What a vendor asks for the item of a lesson: the one in front of us, else one we saw before, and then where he is.
local function vendorCost(item)
  local here = ns.Sources.LessonPrice(item)
  if here then return here end
  local near, cost = ns.Sources.LessonVendor(item)
  return cost, near
end

-- What selling one we have would bring.
local function saleOf(item)
  local sale = ns.Sources.Sellable(item) and ns.Sources.Price(item)
  return sale and ns.Planner.Net(sale.now) or 0
end

-- Ways with a known cost and time, now or once the profession has the skill. Gold-only vendors must have been seen.
-- An item must name our profession, and ask for no specialization we lack. One we have costs what selling it would bring.
-- One way we cannot price or time may be shown for the player to farm, never as a trip of the button.
local FARMED = { vendor = true, quest = true, drop = true }
local function ways(id, r, ranks, told, earn, payment)
  local out, farm, ours = {}, nil, {}
  local function fits(item) -- a bag asks for no profession. Once for each item: a world drop has hundreds of ways, and the game builds a tooltip each time
    if not id then return true end
    if ours[item] == nil then ours[item] = not ns.ItemAsks(id, item).lacks and ns.Sources.SkillFor(item, ranks) or false end
    return ours[item]
  end
  for _, way in ipairs(ns.Sources.Ways(id, r, ranks, told)) do
    local needs = way.needs
    local farmed = FARMED[way.from] and (way.place or way.from == "drop")
    local sure = way.seconds and way.from ~= "quest" and (way.place or way.from ~= "drop") and ns.Planner.OnlyBalanceNeeds(way, true)
    if sure and ns.Planner.BalanceWay(way) then
      sure = way.from ~= "vendor" or way.place
    elseif sure and way.from == "vendor" then
      local cost, near = vendorCost(way.item)
      sure = not way.ask and cost
      if cost then way.place, farmed = near, farmed and needs end
      if near then
        way.title, way.stop = near.name, "vendor" .. near.name
        sure = sure and not ns.Sources.Closed(way) -- Ways() asked about the stop it had before
      end
    end
    if (sure or farmed) and (not way.item or fits(way.item)) then
      way.skill = needs and needs.skill
      if way.from == "bags" then way.cost = saleOf(way.item) end
      local priced = sure and ns.Planner.PriceWay(way, payment and payment(way) or ns.Sources.Have, earn)
      if priced then out[#out + 1] = { priced, way } end
      if not priced and farmed and (not farm or way.seconds and not farm.seconds) and not ns.Sources.Closed(way) then
        farm = way
      end
    end
  end
  if farm then
    farm.farm, farm.seconds = true, farm.seconds or 0
    out[#out + 1] = { farm, farm }
  end
  return out
end

-- What trainers told us, by recipe. A name that two recipes share tells nothing.
function ns.Sources.Told()
  local byName, out = {}, {}
  ns.Sources.EachLesson(function(id)
    local name = C_Spell.GetSpellName(id)
    if name and ns.char.taught[name] ~= nil then byName[name] = byName[name] == nil and id or false end
  end)
  for name, id in pairs(byName) do if id then out[id] = ns.char.taught[name] end end
  return out
end

local RANK = 75 -- what each rank adds to the cap
-- How we call the rank after this cap: the game may give all ranks one name.
function ns.RankName(prof, cap) return ("%s up to %d"):format(prof, cap + RANK) end

-- The next rank of each profession that makes more skill points possible.
local function eachRank(caps, visit)
  local grey = {}
  ns.Sources.EachRecipe(function(r) grey[r.prof] = math.max(grey[r.prof] or 0, r.grey or 0) end)
  for _, p in ipairs(ns.Sources.Professions()) do
    local prof = p.name
    local cap = caps[prof]
    local id = ns.RankSpell(p.id, cap / RANK + 1)
    local room = id and math.min(RANK, (grey[prof] or 0) - cap) or 0
    if room > 0 then visit(id, prof, cap, room) end
  end
end

-- The next rank of each profession, in the same form as a recipe and by the same ways: a trainer, a book or a quest.
-- learn.cap: the one it raises. learn.room: the skill points it makes possible, as far as a recipe gives any.
-- Those we can learn now, and those the player has to get himself, with what they still need.
local function addRanks(out, ranks, caps, earn, payment)
  eachRank(caps, function(id, prof, cap, room)
    local name = ns.RankName(prof, cap)
    for _, way in ipairs(ways(id, { prof = prof, items = ns.RankBooks(id) }, ranks, ns.char.taught[name], earn, payment)) do
      local l = way[1]
      if l.farm or not l.skill then
        l.cap, l.room, l.name = cap, room, name
        out[#out + 1] = { learn = l, offer = way[2], after = ns.Sources.Points(prof, cap, cap + RANK) }
      end
    end
  end)
end

local MOST_SLOTS = 40 -- more than any bag has
-- Every bag for all goods that we have, can make, learn to make, or saw at a vendor or in a scan: { [item] = true }.
function ns.Sources.BagItems()
  local out = {}
  local function add(id) if id and isBag(id) then out[id] = true end end
  ns.Sources.EachRecipe(function(r) add(ns.Planner.Product(r)) end)
  for id in pairs(ns.db.vendor) do add(id) end
  for id in pairs(ns.db.prices[ns.market]) do add(id) end
  for id in pairs(ns.char.mail) do add(id) end
  ns.EachStack(function(info) add(info.itemID) end)
  return out
end

local sizes = {} -- by item, false when its tooltip tells none
-- How many slots a bag has. Only its tooltip tells, so look for the line the game would write for each size.
local function bagSize(id)
  if sizes[id] == nil then
    local _, _, name = C_Item.GetItemInfoInstant(id)
    local lines = tipLines(id)
    if not lines then ns.Sources.RequestItem(id) return false end
    local size = false
    for n = 1, MOST_SLOTS do
      local text = CONTAINER_SLOTS:format(n, name)
      for _, line in ipairs(lines) do if line.leftText == text then size = n end end
    end
    sizes[id] = size
  end
  return sizes[id]
end

-- True for an item that could teach this character something: a recipe of our professions that we do not know, or a bag larger
-- than the smallest we wear. Also while the game still loads what tells.
function ns.Sources.MayTeachUs(item)
  if not ns.Sources.MayTeach(item) then return false end
  if not tipLines(item) then return true end
  if isBag(item) then return (bagSize(item) or 0) > select(2, ns.SmallestBag()) end
  local need, enough = ns.Sources.SkillFor(item, (ns.Sources.ProfessionRanks()))
  return (need ~= nil or enough == nil) and not ns.Sources.AlreadyKnown(item)
end

-- Bags larger than the smallest we wear, in the same form as a recipe and by the same ways, but only for gold.
-- learn.slots: how many more slots it gives. learn.total: the slots of all bags before it.
-- One we have, or that the plan makes, costs what selling it would bring.
-- worn: the slots of each bag we wear, smallest first. copies: how many of this one we have or make, nil when all are bought.
-- another: the way to buy more of them at the Auction House, which needs no trip of its own.
-- lineOf(id): the line of the plan that sells an item.
local function addBags(out, lineOf, ranks)
  local smallest, size, total, worn = ns.SmallestBag()
  for id in pairs(smallest and ns.Sources.BagItems() or {}) do
    local slots = not ns.db.never[ns.LessonKey({ item = id, slots = 0 })] and (bagSize(id) or 0) - size or 0
    local function found(have)
      local list = {}
      for _, way in ipairs(slots > 0 and ways(nil, { items = { id }, have = have }, ranks) or {}) do
        local l = way[1]
        if not (l.farm or ns.Planner.BalanceWay(l)) then
          l.slots, l.total, l.name = slots, total, ns.Name(id)
          list[#list + 1] = l
        end
      end
      table.sort(list, function(a, b) return a.cost < b.cost end)
      return list
    end
    local list, line = found(ns.Unworn(id)), lineOf(id)
    local made = not (list[1] and list[1].from == "bags") and line and line.recipe and line.left > 0 and slots > 0
    if made then list = { { item = id, slots = slots, total = total, name = ns.Name(id), from = "craft", cost = ns.Planner.Net(line.price) } } end
    local copies = made and line.left * line.yield or list[1] and list[1].from == "bags" and ns.Unworn(id) or nil
    local another = copies and found(0)[1]
    for _, l in ipairs(list) do
      out[#out + 1] = { learn = l, worn = worn, copies = copies, another = (another or l).from == "ah" and (another or l) or nil }
    end
  end
end

-- True once a recipe is known, the cap of a rank was raised, or a larger bag is worn.
function ns.Sources.Learned(l)
  if l.slots then return select(3, ns.SmallestBag()) > l.total end
  if not l.cap then return ns.Sources.Knows(l.recipe) end
  local _, caps = ns.Sources.ProfessionRanks()
  return caps[l.prof] ~= l.cap
end

-- Still worth showing: not learned, and not refused by the player.
function ns.Sources.Open(l) return not ns.Sources.Learned(l) and not ns.db.never[ns.LessonKey(l)] end

-- Recipes of our professions that this character does not know, as the game lists them. Like Opportunities(), each with learn:
-- one of ways(), the same that lead a collector. Planner.Learn takes the least costly of them.
-- lineOf: as in addBags. kept: for ns.Sources.Keep, the same table for each look while the game still loads. Nil for a single look.
function ns.Sources.Learnable(lineOf, earn, payment, kept)
  local out = {}
  kept = kept or {}
  local ranks, caps = ns.Sources.ProfessionRanks()
  local trainers = ns.Sources.Told()
  addRanks(out, ranks, caps, earn, payment)
  addBags(out, lineOf, ranks)
  ns.Sources.EachLesson(function(id, r)
    ns.Pause()
    local made = ns.Planner.Product(r)
    local useful
    if made then useful = ns.Sources.Price(made) and ns.Sources.Sellable(made)
    else useful = r.takes and r.points and ns.Sources.Target(r) end -- an enchant, for its skill
    if useful and ns.Sources.CastTime(id) then
      for _, way in ipairs(ns.Sources.Keep(kept, id, function() return ways(id, r, ranks, trainers[id], earn, payment) end)) do
        out[#out + 1] = setmetatable({ learn = way[1], offer = way[2] }, { __index = r })
      end
    end
  end)
  return out
end
