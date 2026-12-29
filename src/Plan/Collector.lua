-- The route to every recipe of one profession, for a profile that collects them.
local _, ns = ...
local P, C, S = ns.Planner, ns.Core, ns.Sources
local K = {}
ns.Collector = K

local WAIT = 1 -- seconds in which several changes lead to one new route
local ASK = 10 -- the stops for which the route planner is asked: one answer can take 40 ms
local TRIES = 20 -- looks at what the game still loads
local SHOWN = 3 -- the stops with a section of their own

local route, prof -- the last route, and the profession it is for. The old one stays until the new one is done
local pending, building, again
local broken -- the last try failed: the next one waits for a click or a change, not for the next frame
local later, failed = {}, {} -- by recipe: skipped by the player. By way: { why, scanned }, why it did not work since that scan

local function keyOf(way) return way.recipe .. way.stop end

-- The recipes of a profession that we do not know, by ID.
local function missing(p)
  local out = {}
  for id, r in pairs(ns.char.lessons) do if (r.prof == p.name or r.prof == p.spell) and not S.Knows(id) then out[id] = r end end
  return out
end

-- The recipes still to learn, by ID, each with its ways. A way that is too dear or did not work is not open.
local function recipes(p)
  local out, budget = {}, C.Budget()
  if ns.FindRecipeItems(ns.char.lessons) then S.loading = true return out end
  local ranks, told = S.ProfessionRanks(), S.Told()
  for id, r in pairs(missing(p)) do
    if not ns.db.never[ns.RecipeKey(id)] then
      ns.Pause()
      local ways = S.Ways(id, r, ranks, told[id])
      for _, way in ipairs(ways) do
        local f = failed[keyOf(way)]
        local why = f and f.scanned == ns.char.scanned and f.why or way.cost > budget and "More gold: " .. ns.Rounded(way.cost)
        if why then way.needs = way.needs or {} table.insert(way.needs, why) end
        way.worth = (way.ask or way.about) and budget or way.cost * (P.SLIPPAGE - 1) -- the most to pay above its cost
      end
      out[#out + 1] = { id = id, ways = ways }
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

-- Straight lines are good enough to choose by. The time we tell uses the route planner for the first stops.
local function refine(found, start)
  local from = nil -- where we stand
  for i = 1, math.min(ASK, #found.stops) do
    local to = found.stops[i].place
    if found.stops[i].items[1].way.seconds then
      found.seconds = found.seconds + ns.Time.Way(from, to or false) - ns.Time.Rough(i == 1 and start or from, to)
    end
    from = to or false
  end
end

local function build(p)
  local list = C.Loaded({ tries = TRIES }, function() return recipes(p) end)
  local start = ns.Here()
  local found = P.Route(list, { wage = C.Wage(), start = start, far = ns.Time.Rough, have = S.Have, pause = ns.Pause })
  refine(found, start)
  local now = C.Collecting()
  if now and now.id == p.id then route, prof = found, p end
end

local function run()
  pending = nil
  local p = C.Collecting()
  if not p then return end
  if building then again = true return end
  building, broken = true, nil
  ns.Sliced(function() build(p) end, function(ok, why)
    building, broken = nil, not ok
    if again then again = nil K.Refresh() end
    ns.Refresh()
    if not ok then error(why) end
  end)
end

-- Something changed that the route depends on.
function K.Refresh()
  if pending or not C.Collecting() then return end
  pending = true
  C_Timer.After(route and WAIT or 0, run)
end

-- The route for the chosen profession. Nil while the first one is made.
local function current()
  local p = C.Collecting()
  if route and p and prof.id == p.id then return route end
  if not (building or broken) then K.Refresh() end
end

-- The same list, with those the player skipped last.
local function skippedLast(list, skipped)
  local out, last = {}, {}
  for _, x in ipairs(list) do table.insert(skipped(x) and last or out, x) end
  for _, x in ipairs(last) do out[#out + 1] = x end
  return out
end

-- The ways of the route in order, those the player skipped last. Nil in other profiles.
function K.List()
  if not C.Collects() then return end
  local out, found = {}, current()
  for _, stop in ipairs(found and found.stops or {}) do
    for _, item in ipairs(stop.items) do out[#out + 1] = item.way end
  end
  return skippedLast(out, function(way) return later[way.recipe] end)
end

-- why: this way does not work until the next scan. Without it, the player wants to do it later.
function K.Skip(way, why)
  if why then failed[keyOf(way)] = { why = why, scanned = ns.char.scanned } else later[way.recipe] = true end
  K.Refresh()
end

-- How often it drops, as far as anybody knows.
function K.Chance(way)
  if not way.chance then return "Drop chance unknown" end
  local text = ("%.3g%% chance"):format(way.chance * 100)
  if way.kills then return ("%s, about %d kills"):format(text, math.ceil(way.kills)) end
  return way.looted and ("%s, from only %d looted"):format(text, way.looted) or text
end

local TEXTS = { vendor = "Buy the recipe for %s from %s", trainer = "Learn %s from %s", ah = "Buy the recipe for %s at the %s",
  quest = "Get %s from the quest %s", drop = "Get %s from %s" }
-- The step that leads to a way.
function K.Go(way, name)
  local about = way.from == "drop" and K.Chance(way)
    or way.ask and (way.from == "trainer" and "Only the trainer tells his price" or "The price is unknown until you visit")
    or way.about and "Price from AllTheThings, not seen yet" or nil
  if not way.place then about = (about and about .. ". " or "") .. "Not on the map, maybe inside a dungeon" end
  return C.Go("learn", TEXTS[way.from]:format(name, way.title), way.place, about)
end

-- What the button says when nothing on the route can be done.
function K.Rest()
  if not C.Collecting() then return ns.Step("plan", "Learn a crafting profession first") end
  if not current() then
    if broken then return ns.Step("plan", "No route. Click to try again", K.Refresh, "Something went wrong while planning it") end
    return ns.Step("plan", "Planning your route...")
  end
  if #route.locked + #route.stops == 0 then
    return ns.Step("plan", route.unknown[1] and "You know every recipe with a known source" or "You know every recipe")
  end
  return ns.Step("plan", "Nothing to learn now", nil, "The list tells what each recipe needs. Leveler raises your skill")
end

-- Known and all recipes of the profession, then the time and gold of the route, for the window. Nil in other profiles.
function K.Totals()
  local p = C.Collecting()
  if not p then return end
  local known = ns.char.known[p.name] or ns.char.known[p.spell] or 0
  local all = known
  for _ in pairs(missing(p)) do all = all + 1 end
  return { name = p.name, known = known, all = all, route = current() }
end

-- Whether the player skipped all of a stop.
local function passed(stop)
  for _, i in ipairs(stop.items) do if not later[i.recipe.id] then return false end end
  return true
end

-- The sections of the window: the next stops, the later ones in one, then what has to wait and why.
function K.Phases()
  local out, found = {}, current() or {}
  local function section(key, label, list, note)
    local items = {}
    for _, x in ipairs(list or {}) do
      local id, way = x.recipe.id, x.way
      if not S.Knows(id) and not ns.db.never[ns.RecipeKey(id)] then
        items[#items + 1] = { id = way and way.item, name = S.RecipeName(id), qty = 1,
          learn = way or { recipe = id, stop = "" }, other = x.other, gap = x.gap, short = x.short }
      end
    end
    if items[1] then out[#out + 1] = { key = key, label = label, items = items, note = note } end
  end
  local rest, stops, from = {}, skippedLast(found.stops or {}, passed), nil
  for i, stop in ipairs(stops) do
    if i <= SHOWN then
      section(out[1] and "stop" .. stop.key or "learn", stop.title, stop.items, ns.Time.Away(stop.place, from))
      from = stop.place
    else for _, item in ipairs(stop.items) do rest[#rest + 1] = item end end
  end
  section("later", "Later stops", rest, #stops == SHOWN + 1 and "1 stop" or #stops - SHOWN .. " stops")
  section("level", "Not yet", found.locked)
  section("unknown", "No known source", found.unknown)
  return out
end

ns.On("PLAYER_LEVEL_UP SKILL_LINES_CHANGED UPDATE_FACTION CURRENCY_DISPLAY_UPDATE QUEST_TURNED_IN", function() K.Refresh() end)
