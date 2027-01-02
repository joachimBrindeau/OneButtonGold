-- The recipes, ranks and bags to get: one list for the button and the window.
local _, ns = ...
local P, C, S = ns.Planner, ns.Core, ns.Sources
local R = {}
ns.Recipes = R

local WAIT = 1 -- several changes lead to one new route
local ASK = 10 -- the stops for which the route planner is asked: one answer can take 40 ms
local SHOWN = 3 -- the stops with a section of their own

local route, profession -- keep the old route until the new one is done
local pending, building, again, broken
local scoreJob, look, latest

-- Both rankings work over several frames and leave one timer for data that still loads.
local function run(job, input)
  local check = {}
  latest = check
  if look then look:Cancel() look = nil end
  local function stale() return latest ~= check or not job.current(input) end
  local function retry()
    if stale() then return end
    if job.wait and C.Planning() then look = C_Timer.NewTimer(ns.ANSWER, retry)
    else job.refresh() end
  end
  ns.Sliced(job.kind, function()
    local loading = job.build(input)
    if stale() then return end
    job.patience = loading and ns.NextLook(job.patience) or nil
    if loading then look = C_Timer.NewTimer(job.patience, retry) end
  end, function(ok)
    if job.done then job.done(ok) end
    ns.Refresh()
  end, job.wait and function() return stale() or C.Planning() end or nil)
end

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
    local stop = found.stops[i]
    local to = stop.place
    if stop.items[1].way.seconds then
      found.seconds = found.seconds + ns.Time.Way(from, to or false) - ns.Time.Rough(i == 1 and start or from, to)
      if i == 1 and to then
        -- The route pays for the first leg. The chain's own detour is not that leg: it ends at the Auction House.
        local name
        for _, item in ipairs(stop.items) do
          local chain = item.way.chain
          if chain and chain.stops then
            if not name then name = select(2, ns.Time.Detour(to)) end
            found.seconds = found.seconds - (chain.stops[name] or 0)
          end
        end
      end
    end
    from = to or false
  end
end

local function paymentChanged(found) return C.Moved(found.payments, ns.PaymentStock) end

local function buildRoute(p)
  local kept = {}
  local bags, payments = C.Cached(ns.PaymentStock)
  local list, loading = C.Loaded(function() return recipes(p, kept, bags) end)
  local start = ns.Here()
  local wage = 0 -- time costs nothing: the cheapest way, then the quickest
  local earn, incoming = ns.Exchanges.Quote(wage, ns.Incoming, C.Profile())
  if not ns.Exchanges.Ready() then earn = nil end
  local found = P.Route(list, { wage = wage, budget = C.Budget(), start = start, far = ns.Time.Rough, have = incoming, earn = earn,
    payment = function(way) return ns.PaymentView(way, incoming, nil, bags) end,
    name = S.BalanceName, pause = ns.Pause })
  refine(found, start)
  found.loading, found.payments = loading, payments
  local now = C.Collecting()
  if now and now.id == p.id then
    found.ways, found.byWay = {}, {}
    for _, stop in ipairs(found.stops) do
      for _, item in ipairs(stop.items) do
        found.ways[#found.ways + 1], found.byWay[item.way] = item.way, { stop = stop, item = item }
      end
    end
    route, profession = found, p
    if paymentChanged(found) then R.RouteChanged() end
  end
  return loading
end

local routeJob = { kind = "route", build = buildRoute,
  current = function(p) local now = C.Collecting() return now and now.id == p.id end,
  refresh = function() R.RouteChanged() end,
  done = function(ok)
    building, broken = nil, not ok
    if again then again = nil R.RouteChanged() end
  end,
}

-- The collector debounces route changes and finishes a build before starting another.
function R.RouteChanged()
  if pending or not C.Collecting() then return end
  pending = true
  C_Timer.After(route and WAIT or 0, function()
    pending = nil
    local p = C.Collecting()
    if not p then return end
    if building then again = true return end
    building, broken = true, nil
    run(routeJob, p)
  end)
end

-- The route for the chosen profession. Nil while the first one is made.
local function current()
  local p = C.Collecting()
  if route and p and profession.id == p.id then return route end
  if not (building or broken) then R.RouteChanged() end
end

-- The trip from the Auction House and back, unless the current earning chain goes there anyway.
function R.WithTravel(o, way)
  local stops = way.chain and way.chain.stops
  if not o.travel or stops and stops[o.travelStop] then return way end
  local priced = CopyTable(way, true)
  priced.seconds = (way.seconds or 0) + o.travel
  return priced
end

-- What is worth learning besides this plan. It may take longer to load, so it follows the plan. Also returns whether some still loads.
function R.Options(plan, load, earn, have, claims)
  local function payment(way) return ns.PaymentView(way, have, claims) end
  local kept = {}
  local lessons, loading = load(function()
    local function line(id) return ns.Line(id, nil, plan.lines) end
    local found, town, here = ns.Sources.Learnable(line, earn, payment, kept), ns.Nearest("Auctioneer") or false, ns.Here()
    for _, o in ipairs(found) do
      ns.Pause()
      local l = o.learn
      if l.place and l.from ~= "ah" and not ns.SamePlace(here, l.place) then
        o.travel = ns.Time.Return(town, l.place)
        local _, stop = ns.Time.Detour(l.place)
        o.travelStop = stop
      elseif l.from == "trainer" and not l.place then
        o.travel = ns.Time.Return(town, false) -- the least each way, even without a place
      end
    end
    return found
  end)
  for _, o in ipairs(lessons) do o.learn = R.WithTravel(o, o.learn) end
  return lessons, loading
end

-- A gold-only closure leaves other prices alone. Any other refresh needs a whole look.
function R.Refresh(closed)
  if C.Collects() then R.RouteChanged() return true end
  if not (scoreJob and scoreJob.current()) then return end
  local job = scoreJob
  local known = closed and not job.initial and job.scanned == ns.char.scanned and job.found
  if not known then job.found = nil end -- a whole look that is stopped leaves no reusable prices
  local initial = job.initial
  job.initial = nil
  run(job, { initial = initial, known = known })
  return true
end

-- allocated: the recipes when the plan already priced them, unfinished: whether some still loaded then.
function R.Score(plan, opps, terms, budget, load, allocated, unfinished)
  local job = { kind = "lessons", wait = true, initial = allocated, refresh = R.Refresh }
  job.current = function() return scoreJob == job and ns.char.plan == plan and not C.Collects() end
  job.build = function(input)
    local scanned = ns.char.scanned
    local lessons, loading = input.initial, input.initial and unfinished
    local own = setmetatable({}, { __index = terms }) -- what P.Learn adds to saved terms holds for this look only
    if input.known and job.scanned == scanned then
      loading = job.loading
      lessons = tFilter(input.known, function(o)
        if o.another and S.Closed(o.another) then o.another = nil end
        return not S.Closed(o.learn)
      end, true)
    elseif not lessons then
      local earn, have = ns.Exchanges.Quote(terms.wage, ns.Incoming, terms.profile)
      local claims = {}
      for _, l in ipairs(plan.lines or {}) do
        for key, qty in pairs(l.left > 0 and l.exchange and l.exchange.claimed or {}) do
          -- Incoming stock and bag payments already leave the items aside, see ns.KeptAside.
          if not P.ItemOf(key) then claims[key] = (claims[key] or 0) + qty end
        end
      end
      if terms.fits then terms.fits.plans = nil end -- what we paid or refused since can change them
      lessons, loading = R.Options(plan, load, earn, have, claims)
      lessons = C.ShareLessons(opps, lessons, own, budget, earn, have, claims)
    end
    local learn, needs = P.Learn(opps, lessons, own, budget)
    job.found, job.loading, job.scanned = lessons, loading, scanned
    ns.char.learn = learn
    for prof, loss in pairs(needs) do P.NoteLoss(plan, prof, loss) end
    loading = loading or not (ns.Exchanges.Ready() or ns.Exchanges.Missing())
    if not loading then ns.Deliveries.Adopted(learn) end -- else its lesson may only be loading
    return loading
  end
  scoreJob = job
  R.Refresh()
end

-- What the last plan found worth learning, skipped or not.
function R.Found() return ns.char.learn or {} end

-- We have its item: it only has to be used. Of several equal bags, the first ones listed are those we have.
function R.Owned(l)
  if not l.slots then return l.item and ns.AfterDeliveries(l.item, ns.Owned(l.item)) > 0 end
  local before = 0
  for _, other in ipairs(R.Found()) do
    if other == l then break end
    if other.slots and other.item == l.item and not ns.Sources.Learned(other) then before = before + 1 end
  end
  return ns.AfterDeliveries(l.item, ns.Unworn(l.item)) > before
end

local function list(found)
  if not C.Collects() then return R.Found() end
  found = found or current()
  return found and found.ways or {}
end

local function skipped(l) return C.Passed(ns.LessonKey(l)) end

-- What the player can learn. A skipped goal goes last, while another lesson is left out until the next plan.
function R.All(found)
  local out, last = {}, {}
  for i, l in ipairs(list(found)) do
    if S.Open(l) and not S.Closed(l) then
      local turn = skipped(l)
      if l.goal and turn then last[#last + 1] = { turn, i, way = l }
      -- With a skipped bag, the next ones like it are passed over too.
      elseif l.goal or not turn or (l.total or 0) < turn then out[#out + 1] = l end
    end
  end
  table.sort(last, P.Before)
  for _, x in ipairs(last) do out[#out + 1] = x.way end
  return out
end

local function category(l, owned)
  if l.farm and not owned then return "farm" end
  if l.skill then return "level" end
  return "learn"
end

-- What can be learned at our skill. A held item is used before another is sought, if it no longer lacks standing.
function R.Available()
  local have, out = {}, {}
  for _, l in ipairs(R.All()) do
    local owned = R.Owned(l)
    local standing = owned and l.recipe and ns.ItemAsks(l.recipe, l.item).standing
    if category(l, owned) == "learn" and not (standing and S.LacksStanding(standing)) then
      table.insert(owned and have or out, l)
    end
  end
  tAppendAll(have, out)
  return have
end

-- Takes the first one that fits off the list of the plan, and returns it.
function R.Take(fits)
  for i, l in ipairs(R.Found()) do if fits(l) then return table.remove(ns.char.learn, i) end end
end

-- Not for now: the next plan may find it again. why: when this way does not work, so that another is taken.
function R.Skip(learn, why)
  local closed = why and learn.stop
  if closed then ns.Sources.Close(learn, why) end
  if not why then
    local turn = learn.total or 0
    if learn.goal then
      for _, at in pairs(ns.char.passed or {}) do if type(at) == "number" then turn = math.max(turn, at) end end
      turn = turn + 1
    end
    C.Pass(ns.LessonKey(learn), turn)
  end
  if learn.goal then return R.RouteChanged() end
  if not why then return end
  -- With a bag go the next ones like it, as each counts on the one before.
  local function goes(l) return l == learn or learn.slots and l.item == learn.item and l.total > learn.total end
  while R.Take(goes) do end
  if closed then
    local job, goldOnly = scoreJob, not (P.BalanceWay(learn) or learn.chain)
    C_Timer.After(0, function() if scoreJob == job then R.Refresh(goldOnly) end end)
  end
end

-- The profile changed: what was worth learning for the old one may not be now. The next plan tells. Not what we already paid.
function R.Forget()
  ns.char.learn = tFilter(R.Found(), R.Owned, true)
end

-- True for the item of a recipe worth learning, skipped or not: neither a material nor left over.
function R.Teaches(id)
  for _, l in ipairs(list()) do if l.item == id and not ns.Sources.Learned(l) then return true end end
  return false
end

-- How often it drops, as far as anybody knows.
function R.Chance(way)
  if not way.chance then return "Drop chance unknown" end
  local text = ("%.3g%% chance"):format(way.chance * 100)
  if way.kills then return ("%s, about %d kills"):format(text, math.ceil(way.kills)) end
  return way.looted and ("%s, from only %d looted"):format(text, way.looted) or text
end

local TEXTS = { vendor = "Buy the recipe for %s from %s", trainer = "Learn %s from %s",
  ah = "Buy the recipe for %s at the %s", quest = "Get %s from the quest %s", drop = "Get %s from %s" }
local BAGS = { vendor = "Buy %s from %s", ah = "Buy %s at the %s" }
-- What to do for a way, in words. seller: who stands nearest, when the way itself names nobody.
function R.WayText(way, name, seller) return (way.slots and BAGS or TEXTS)[way.from]:format(name, seller or way.title) end
-- The step that leads to a way, the same for every source and profile. near, seller: where, and who stands there.
-- worth: why to go.
function R.Go(way, name, near, seller, worth)
  local about = way.from == "drop" and R.Chance(way)
    or S.PriceUnknown(way)
    or way.about and "Price from AllTheThings, not seen yet" or nil
  if worth then about = (about and about .. ". " or "") .. worth end
  if near and near.inside then about = (about and about .. ". " or "") .. "Inside " .. near.inside .. ": the arrow leads to its entrance" end
  if not near and way.from ~= "ah" then about = (about and about .. ". " or "") .. "Not on the map, maybe inside a dungeon" end
  return C.Go("learn", R.WayText(way, name, seller), near, about)
end

-- What the button says when nothing on the route can be done.
function R.Rest()
  if not C.Collecting() then return ns.Step("plan", "Learn a crafting profession first") end
  if not current() then
    if broken then return ns.Step("plan", "No route. Click to try again", R.RouteChanged, "Something went wrong while planning it") end
    return ns.Waiting("plan", "Planning your route", nil, nil, true)
  end
  if #route.locked + #route.stops == 0 then
    if route.loading then return ns.Waiting("plan", "Planning your route", nil, nil, true) end
    return ns.Step("plan", route.unknown[1] and "You know every recipe with a known source"
      or next(missing(profession)) and "You refused every recipe that is left" or "You know every recipe")
  end
  return ns.Step("plan", "Nothing to learn now", nil, "The list tells what each recipe needs. " .. ns.Planner.LabelWith("point") .. " raises your skill")
end

-- Known and all recipes of the profession, then the time and gold of the route, for the window. Nil in other profiles.
function R.Totals()
  local p = C.Collecting()
  if not p then return end
  local known = ns.char.known[p.name] or ns.char.known[p.spell] or 0
  return { name = p.name, known = known, all = known + CountTable(missing(p)), route = current() }
end

-- One row shape, with the extra details a route knows about its alternatives and requirements.
local function row(l, name, x, waits)
  return { id = l.item or not l.goal and l.output or nil, name = name, qty = 1, learn = l,
    other = x and x.other, gap = x and x.gap, short = x and x.short, waits = waits }
end

local function section(out, key, label, items, note)
  if items[1] then out[#out + 1] = { key = key, label = label, items = items, note = note, lead = key ~= "unknown" and "from" or nil } end
end

local function routeSections(out, found)
  local function routeRow(x, waits)
    local id = x.recipe.id
    return row(x.way or { recipe = id, stop = "", goal = true }, S.RecipeName(id), x, waits)
  end
  local stops, currentStop = {}, nil
  for _, l in ipairs(R.All(found)) do
    local entry = found.byWay[l]
    if currentStop ~= entry.stop then
      currentStop = entry.stop
      stops[#stops + 1] = { stop = currentStop, items = {} }
    end
    local items = stops[#stops].items
    items[#items + 1] = routeRow(entry.item)
  end
  local rest, from, seen = {}, nil, {}
  for i, group in ipairs(stops) do
    local stop = group.stop
    if i <= SHOWN then
      local key = "stop" .. stop.key
      if seen[stop] then key = key .. ":" .. group.items[1].learn.recipe end
      section(out, out[1] and key or "learn", stop.title, group.items, ns.Time.Away(stop.place, from))
      seen[stop] = true
      from = stop.place
    else tAppendAll(rest, group.items) end
  end
  section(out, "later", "Later stops", rest, ns.Many(#stops - SHOWN, "stop"))
  local locked, unknown = {}, {}
  for _, l in ipairs(found.ways) do
    local why = S.Closed(l)
    if why and S.Open(l) then
      local x = found.byWay[l].item
      local item = routeRow(x, true)
      item.short = why
      locked[#locked + 1] = item
    end
  end
  for _, x in ipairs(found.locked) do if S.Open(x.way) then locked[#locked + 1] = routeRow(x, true) end end
  for _, x in ipairs(found.unknown) do if S.Open({ recipe = x.recipe.id }) then unknown[#unknown + 1] = routeRow(x, true) end end
  section(out, "level", "Not yet", locked)
  section(out, "unknown", "No known source", unknown)
end

-- The next stops, what waits, or the lessons worth getting with the current plan.
function R.Phases(leveling)
  local out = {}
  if C.Collects() then
    local found = current()
    if found then routeSections(out, found) end
    return out
  end
  -- Recipes and bags worth getting that the player neither knows nor refused. Those to farm come last, as the button never leads there.
  -- later: those that only need more skill.
  local groups = { learn = {}, level = {}, farm = {} }
  for _, l in ipairs(R.All()) do
    local items = groups[category(l, l.farm and R.Owned(l))]
    -- A trainer's recipe has no item of its own, so it shows what it makes: the name must tell that it is the recipe.
    items[#items + 1] = row(l, l.name or not l.item
      and ("%s: %s"):format(C_Item.GetItemClassInfo(Enum.ItemClass.Recipe), S.RecipeName(l.recipe)) or nil)
  end
  tAppendAll(groups.learn, groups.farm)
  section(out, "learn", "Worth getting", groups.learn)
  -- Those who level or collect get there anyway.
  if not leveling then section(out, "level", "Worth more skill", groups.level) end
  return out
end

ns.On("PLAYER_LOGIN", function() ns.Exchanges.OnChange(R.RouteChanged) end)
ns.On("PLAYER_LEVEL_UP SKILL_LINES_CHANGED UPDATE_FACTION CURRENCY_DISPLAY_UPDATE QUEST_TURNED_IN", R.RouteChanged)
ns.On("BAG_UPDATE_DELAYED", function()
  local p = C.Collecting()
  if p and route and profession.id == p.id and paymentChanged(route) then R.RouteChanged() end
end)
