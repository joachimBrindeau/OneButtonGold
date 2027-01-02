-- The route to every recipe of one profession, for a profile that collects them.
local _, ns = ...
local P, C, S = ns.Planner, ns.Core, ns.Sources
local K = {}
ns.Collector = K

local WAIT = 1 -- seconds in which several changes lead to one new route
local ASK = 10 -- the stops for which the route planner is asked: one answer can take 40 ms
local SHOWN = 3 -- the stops with a section of their own

local route, prof -- the last route, and the profession it is for. The old one stays until the new one is done
local pending, building, again
local broken -- the last try failed: the next one waits for a click or a change, not for the next frame
local patience -- seconds until we look again at what still loads, nil when nothing does
local look -- the timer of that look: each new route replaces it
-- When the player skipped a recipe, counted: that puts it last. Nil for not.
local function later(recipe) return C.Passed(ns.RecipeKey(recipe)) end

-- The recipes of a profession that we do not know, by ID.
local function missing(p)
  local out = {}
  S.EachLesson(function(id, r) if r.prof == p.name or r.prof == p.spell then out[id] = r end end)
  return out
end

-- The recipes still to learn, by ID, each with its ways. A way that is too dear or did not work is not open.
-- kept: for S.Keep. bags: counts an item that we have, when its way is found.
local function recipes(p, kept, bags)
  local out, budget = {}, C.Budget()
  local ranks, told = S.ProfessionRanks(), S.Told()
  for id, r in pairs(missing(p)) do
    if not ns.db.never[ns.RecipeKey(id)] then
      ns.Pause()
      local ways = S.Keep(kept, id, function()
        local found = S.Ways(id, r, ranks, told[id])
        for _, way in ipairs(found) do
          if way.from == "bags" then bags(way.item) end -- a new route when it leaves them
          way.goal = true -- wanted for itself, whatever it earns
          if way.cost > budget then S.AddNeed(way, "More gold: " .. ns.Rounded(way.cost)) end
          way.worth = (way.ask or way.about) and budget or way.cost * (P.SLIPPAGE - 1) -- the most to pay above its cost
        end
        return found
      end)
      out[#out + 1] = { id = id, ways = ways }
    end
  end
  return P.SortBy(out, "id")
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

local function paymentChanged(found) return C.Moved(found.payments, ns.PaymentStock) end

local function build(p)
  local kept = {}
  local bags, payments = C.Cached(ns.PaymentStock)
  local list, loading = C.Loaded(function() return recipes(p, kept, bags) end)
  local start = ns.Here()
  local wage = 0 -- time costs nothing: the cheapest way, then the quickest
  local earn, incoming = ns.Exchanges.Quote(wage, ns.Incoming, C.Profile())
  if not ns.Exchanges.Ready() then earn = nil end
  local function paymentView(way) return ns.PaymentView(way, incoming, nil, bags) end
  local found = P.Route(list, { wage = wage, budget = C.Budget(), start = start, far = ns.Time.Rough, have = incoming, earn = earn,
    payment = paymentView,
    name = S.BalanceName, pause = ns.Pause })
  refine(found, start)
  found.loading, found.payments = loading, payments
  if look then look:Cancel() end
  patience = loading and ns.NextLook(patience) or nil
  look = loading and C_Timer.NewTimer(patience, K.Refresh) or nil
  local now = C.Collecting()
  if now and now.id == p.id then
    route, prof = found, p
    if paymentChanged(found) then K.Refresh() end
  end
end

local function run()
  pending = nil
  local p = C.Collecting()
  if not p then return end
  if building then again = true return end
  building, broken = true, nil
  ns.Sliced("route", function() build(p) end, function(ok)
    building, broken = nil, not ok
    if again then again = nil K.Refresh() end
    ns.Refresh()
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

-- The same list, with those the player skipped at the end, the newest last. skipped: tells when, nil for not.
local function skippedLast(list, skipped)
  local out, last = {}, {}
  for i, x in ipairs(list) do
    local at = skipped(x)
    if at then last[#last + 1] = { x, at, i } else out[#out + 1] = x end
  end
  table.sort(last, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[3] < b[3] end)
  for _, x in ipairs(last) do out[#out + 1] = x[1] end
  return out
end

-- The ways of the route in order, those the player skipped last. Nil in other profiles.
function K.List()
  if not C.Collects() then return end
  local out, found = {}, current()
  for _, stop in ipairs(found and found.stops or {}) do
    for _, item in ipairs(stop.items) do out[#out + 1] = item.way end
  end
  return skippedLast(out, function(way) return later(way.recipe) end)
end

-- why: this way does not work, which Sources.Close keeps. Without it, the player wants to do it later.
function K.Skip(way, why)
  if not why then
    local turn = 0
    for _, at in pairs(ns.char.passed or {}) do if type(at) == "number" then turn = math.max(turn, at) end end
    C.Pass(ns.RecipeKey(way.recipe), turn + 1)
  end
  K.Refresh()
end

-- How often it drops, as far as anybody knows.
function K.Chance(way)
  if not way.chance then return "Drop chance unknown" end
  local text = ("%.3g%% chance"):format(way.chance * 100)
  if way.kills then return ("%s, about %d kills"):format(text, math.ceil(way.kills)) end
  return way.looted and ("%s, from only %d looted"):format(text, way.looted) or text
end

local TEXTS = { vendor = "Buy the recipe for %s from %s", trainer = "Learn %s from %s",
  ah = "Buy the recipe for %s at the %s", quest = "Get %s from the quest %s", drop = "Get %s from %s" }
local BAGS = { vendor = "Buy %s from %s", ah = "Buy %s at the %s" }
-- What to do for a way, in words. seller: who stands nearest, when the way itself names nobody.
function K.WayText(way, name, seller) return (way.slots and BAGS or TEXTS)[way.from]:format(name, seller or way.title) end
-- The step that leads to a way, the same for every source and profile. near, seller: where, and who stands there.
-- worth: why to go. go: who makes the step, when a stop has its own.
function K.Go(way, name, near, seller, worth, go)
  local about = way.from == "drop" and K.Chance(way)
    or S.PriceUnknown(way)
    or way.about and "Price from AllTheThings, not seen yet" or nil
  if worth then about = (about and about .. ". " or "") .. worth end
  if near and near.inside then about = (about and about .. ". " or "") .. "Inside " .. near.inside .. ": the arrow leads to its entrance" end
  if not near and way.from ~= "ah" then about = (about and about .. ". " or "") .. "Not on the map, maybe inside a dungeon" end
  return (go or C.Go)("learn", K.WayText(way, name, seller), near, about)
end

-- What the button says when nothing on the route can be done.
function K.Rest()
  if not C.Collecting() then return ns.Step("plan", "Learn a crafting profession first") end
  if not current() then
    if broken then return ns.Step("plan", "No route. Click to try again", K.Refresh, "Something went wrong while planning it") end
    return ns.Waiting("plan", "Planning your route", nil, nil, true)
  end
  if #route.locked + #route.stops == 0 then
    if route.loading then return ns.Waiting("plan", "Planning your route", nil, nil, true) end
    return ns.Step("plan", route.unknown[1] and "You know every recipe with a known source"
      or next(missing(prof)) and "You refused every recipe that is left" or "You know every recipe")
  end
  return ns.Step("plan", "Nothing to learn now", nil, "The list tells what each recipe needs. " .. ns.Planner.LabelWith("point") .. " raises your skill")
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

-- When the player had skipped all of a stop, nil before that.
local function passed(stop)
  local at = 0
  for _, i in ipairs(stop.items) do
    local skipped = later(i.recipe.id)
    if not skipped then return end
    at = math.max(at, skipped)
  end
  return at
end

-- The sections of the window: the next stops, the later ones in one, then what has to wait and why.
function K.Phases()
  local out, found = {}, current() or {}
  local function section(key, label, list, note, waits) -- waits: nothing to skip, as it cannot be done now
    local items = {}
    for _, x in ipairs(list or {}) do
      local id, way = x.recipe.id, x.way
      if S.Open({ recipe = id }) then
        items[#items + 1] = { id = way and way.item, name = S.RecipeName(id), qty = 1,
          learn = way or { recipe = id, stop = "", goal = true }, other = x.other, gap = x.gap, short = x.short, waits = waits }
      end
    end
    -- Where each recipe comes from has a column, as among those worth getting. Not where no source is known.
    if items[1] then out[#out + 1] = { key = key, label = label, items = items, note = note, lead = list ~= found.unknown and "from" or nil } end
  end
  local rest, stops, from = {}, skippedLast(found.stops or {}, passed), nil
  for i, stop in ipairs(stops) do
    if i <= SHOWN then
      section(out[1] and "stop" .. stop.key or "learn", stop.title, stop.items, ns.Time.Away(stop.place, from))
      from = stop.place
    else tAppendAll(rest, stop.items) end
  end
  section("later", "Later stops", rest, ns.Many(#stops - SHOWN, "stop"))
  section("level", "Not yet", found.locked, nil, true)
  section("unknown", "No known source", found.unknown, nil, true)
  return out
end

ns.On("PLAYER_LOGIN", function() ns.Exchanges.OnChange(K.Refresh) end)
ns.On("PLAYER_LEVEL_UP SKILL_LINES_CHANGED UPDATE_FACTION CURRENCY_DISPLAY_UPDATE QUEST_TURNED_IN", K.Refresh)
ns.On("BAG_UPDATE_DELAYED", function()
  local p = C.Collecting()
  if p and route and prof.id == p.id and paymentChanged(route) then K.Refresh() end
end)
