-- The way to learn each recipe, and the order to go in. Knows nothing of the game or of where a way comes from.
local _, ns = ...
local P = ns.Planner

function P.OnlyBalanceNeeds(way, skill)
  local needs = way.needs
  return not needs or #needs == (needs.standing and 1 or 0) + (skill and needs.skill and 1 or 0)
end

function P.BalanceWay(way)
  return way.costs or way.needs and way.needs.standing
end

-- Adds only what we still need to earn. A standing opens a way but is not spent. way.buy: the items it costs may be bought too.
function P.PriceWay(way, have, earn, name)
  if P.BalanceWay(way) and (way.cost == nil or way.ask) then return nil, "Unknown gold price" end
  local missing, targets, wants = {}, {}, { unpack(way.costs or {}) }
  local standing = way.needs and way.needs.standing
  if standing then wants[#wants + 1] = { key = P.StandingKey(standing[1]), qty = standing[2] } end
  for _, want in ipairs(wants) do
    local key, qty, held = want.key, want.qty, have(want.key)
    if qty == nil then return nil, "Unknown price for " .. (name and name(key) or key) end
    if held == nil then return nil, "Unknown balance for " .. (name and name(key) or key) end
    local t = { key = key, qty = math.max(0, qty - held), held = math.min(held, qty), buy = way.buy }
    targets[#targets + 1] = t
    if t.qty > 0 then missing[#missing + 1] = t end
  end
  if not missing[1] and not standing then return way end
  local priced = CopyTable(way, true)
  if standing then
    local needs = { skill = way.needs.skill }
    local at = needs.skill and 2 or 1
    for i, why in ipairs(way.needs) do if i ~= at then needs[#needs + 1] = why end end
    priced.needs = needs[1] and needs or nil
    if missing[1] then priced.standing = standing end
  end
  if not missing[1] then return priced end
  if not earn then return nil, true end
  P.SortBy(targets, "key")
  local chain, why = earn(targets, have)
  if not chain then return nil, why end
  priced.chain, priced.cost, priced.baseCost = chain, way.cost + chain.gold, way.cost
  priced.earns = missing
  priced.seconds = way.seconds and way.seconds + chain.seconds
  return priced
end

-- What is sure, a hunt with a known chance, and what nobody can estimate. The last comes last on the route.
local SURE, HUNT, GUESS = 1, 2, 3
local function groupOf(way) return not way.seconds and GUESS or way.chance and HUNT or SURE end

-- What a way takes, for P.Before. extra: the seconds to get there.
local function rank(way, extra, wage)
  local seconds = (way.seconds or 0) + extra
  return { way.seconds and 0 or 1, wage > 0 and seconds + way.cost / wage or way.cost, seconds }
end
-- Sorts a list by one field of its entries, and returns it.
function P.SortBy(list, field)
  table.sort(list, function(a, b) return a[field] < b[field] end)
  return list
end
-- Compares two lists: the first number that differs decides.
function P.Before(a, b)
  for i, n in ipairs(a) do if n ~= b[i] then return n < b[i] end end
  return false
end

-- Adds a recipe to the stop of its way. Recipes at one stop share the trip.
local function take(stops, choice)
  local way, group = choice.way, groupOf(choice.way)
  local key = group .. way.stop
  local stop = stops[key]
  if not stop then
    stop = { key = key, title = way.title, place = way.place, group = group, items = {} }
    stops[key], stops[#stops + 1] = stop, stop
  end
  table.insert(stop.items, choice)
end

-- The least time from the start or from a stop we go to anyway.
local function detour(stops, way, env)
  if stops[groupOf(way) .. way.stop] then return 0 end
  local least = env.far(env.start, way.place)
  for _, s in ipairs(stops) do least = math.min(least, env.far(s.place, way.place)) end
  return least
end

-- The best of the open ways, with the next best one (other) and how much more that takes (gap).
local function best(recipe, ways, stops, env)
  local choice, first, second = { recipe = recipe }, nil, nil
  for _, way in ipairs(ways) do
    local r = rank(way, detour(stops, way, env), env.wage)
    if not first or P.Before(r, first) then choice.way, choice.other, first, second = way, choice.way, r, first
    elseif not second or P.Before(r, second) then choice.other, second = way, r end
  end
  choice.gap = second and second[2] - first[2]
  return choice
end

-- Recipes with one open way fix their stop, then each other one takes what adds the least. closed: ways we lack the currency for.
local function choose(recipes, closed, priced, env)
  local stops, choices, several = {}, {}, {}
  local function add(recipe, ways)
    local choice = best(recipe, ways, stops, env)
    choices[#choices + 1] = choice
    take(stops, choice)
  end
  for _, recipe in ipairs(recipes) do
    env.pause()
    local open = {}
    for _, way in ipairs(recipe.ways) do
      local value = priced[way] or way
      if not way.farm and not value.needs and not closed[way] then open[#open + 1] = value end
    end
    if #open == 1 then add(recipe, open) elseif open[1] then several[#several + 1] = { recipe, open } end
  end
  for _, s in ipairs(several) do env.pause() add(s[1], s[2]) end
  return stops, choices
end

-- Held points go first to what brings the most for each point.
function P.BalancesLeft(have, used)
  return function(key)
    local n = have(key)
    if n ~= nil then return math.max(0, n - (used[key] or 0)) end
  end
end

function P.Claims(way, have)
  local claimed = {}
  if way.farm then return claimed end
  for key, qty in pairs(way.chain and way.chain.claimed or {}) do claimed[key] = qty end
  for _, cost in ipairs(way.costs or {}) do
    local key = cost.key
    local held = have(key)
    if held ~= nil and cost.qty ~= nil then claimed[key] = (claimed[key] or 0) + math.min(held, cost.qty) end
  end
  return claimed
end

function P.ShareBalances(choices, env, price)
  local paying, used = {}, {}
  for _, c in ipairs(choices) do
    local costs = c.way.costs
    if costs and (not c.benefit or c.benefit > 0) then
      local points = 0
      for _, cost in ipairs(costs) do points = points + (cost.qty or math.huge) end
      paying[#paying + 1] = { -(c.benefit or 1) / points, points, c.id or c.recipe.id, #paying + 1, choice = c }
    end
  end
  table.sort(paying, P.Before)
  for _, entry in ipairs(paying) do
    local c = entry.choice
    local have = P.BalancesLeft(env.payment and env.payment(c.way, c) or env.have, used)
    local value = price(c, have)
    if value then
      for key, qty in pairs(P.Claims(value, have)) do used[key] = (used[key] or 0) + qty end
    end
  end
  return used
end

local function routePrice(way, have, env)
  local value, why = P.PriceWay(way, have, env.earn, env.name)
  if value and env.budget and P.WayGold(value) > env.budget then return nil, "Needs more gold" end
  return value, why
end

local function share(choices, closed, priced, original, env)
  local changed = false
  P.ShareBalances(choices, env, function(c, have)
    local way = original[c.way] or c.way
    local value, why = routePrice(way, have, env)
    if value then
      if c.other and P.Before(rank(c.way, 0, env.wage), rank(value, 0, env.wage)) then
        priced[way], original[value], changed = value, way, true
      end
      c.way = value
    else
      closed[way], changed = why or true, true
    end
    return value
  end)
  return changed
end

-- Orders stops from a place: the nearest next, then two change places while that is shorter. finish: where the way ends.
local function order(stops, from, env)
  local out = {}
  while stops[1] do
    env.pause()
    local at, least = 1, math.huge
    for i, s in ipairs(stops) do
      local far = env.far(from, s.place)
      if far < least then at, least = i, far end
    end
    out[#out + 1] = table.remove(stops, at)
    from = out[#out].place
  end
  return out
end
local function shorten(list, start, env, finish)
  local function leg(i)
    local from = list[i - 1] and list[i - 1].place or start
    if list[i] then return env.far(from, list[i].place) end
    return finish and i == #list + 1 and env.far(from, finish) or 0
  end
  local function around(i, j) return leg(i) + leg(i + 1) + (j > i + 1 and leg(j) or 0) + leg(j + 1) end
  local changed = true
  while changed do
    changed = false
    for i = 1, #list do
      env.pause()
      for j = i + 1, #list do
        local was = around(i, j)
        list[i], list[j] = list[j], list[i]
        if around(i, j) < was - 1e-6 then changed = true else list[i], list[j] = list[j], list[i] end
      end
    end
  end
end

function P.Order(stops, from, env, finish)
  local out = order(stops, from, env)
  shorten(out, from, env, finish)
  return out
end

-- The round of jobs that earns the most a second, in order, then what it earns a second. Nil when none beats env.wage.
-- jobs: { id, place, gain, cost, seconds } each. env: as for P.Route, with finish, where the round ends.
-- Jobs near each other can pay for a trip that none pays alone, so a round grows from each job in turn.
function P.Round(jobs, env, budget)
  local chosen, wage = nil, env.wage
  local function grow(seed)
    local round, used, cost, gain, seconds = {}, {}, 0, 0, env.far(env.start, env.finish)
    local function add(job, at, more)
      table.insert(round, at, job)
      used[job], cost, gain, seconds = true, cost + job.cost, gain + job.gain, seconds + more
    end
    -- The least time a job adds, its own work too, and where in the round.
    local function least(job)
      local more, at = math.huge, nil
      for i = 1, #round + 1 do
        local from, to = round[i - 1] and round[i - 1].place or env.start, round[i] and round[i].place or env.finish
        local far = env.far(from, job.place) + env.far(job.place, to) - env.far(from, to)
        if far < more then more, at = far, i end
      end
      return more + job.seconds, at
    end
    if seed.cost > budget then return end
    local first = least(seed)
    add(seed, 1, first)
    while true do
      env.pause()
      local top, next, where, adds = 0, nil, nil, nil
      for _, job in ipairs(jobs) do
        if not used[job] and cost + job.cost <= budget then
          local more, at = least(job)
          local value = job.gain - wage * more
          if value > top then top, next, where, adds = value, job, at, more end
        end
      end
      if not next then return round, gain / math.max(1, seconds) end
      add(next, where, adds)
    end
  end
  local rises = true
  while rises do -- at what the best round so far earns, until no other earns more
    rises = false
    local rate, found = wage, nil
    for _, seed in ipairs(jobs) do
      local round, earns = grow(seed)
      if round and earns > rate + 1e-9 then rate, found, rises = earns, round, true end
    end
    if found then chosen, wage = found, rate end
  end
  return chosen, chosen and wage
end

-- The way that is nearest to open: the fewest needs, then the best.
local function locked(recipe, closed, env)
  local choice, least
  for _, way in ipairs(recipe.ways) do
    local r = rank(way, 0, env.wage)
    table.insert(r, 1, way.needs and #way.needs or 1)
    if not least or P.Before(r, least) then choice, least = { recipe = recipe, way = way, short = closed[way] }, r end
  end
  return choice
end

-- What is closest to open comes first: the fewest needs, then the least skill.
local function sooner(a, b)
  local x, y = a.way.needs or { true }, b.way.needs or { true } -- without needs, it lacks a currency
  if #x ~= #y then return #x < #y end
  if (x.skill or 0) ~= (y.skill or 0) then return (x.skill or 0) < (y.skill or 0) end
  return a.recipe.id < b.recipe.id
end

-- recipes: { id, ways } each, by ID. A way: { stop, title, place, cost, seconds, chance, costs, needs, ask }, all of it optional
-- but stop and cost. seconds: its work, nil when nobody knows. costs: { key, qty } each, what it takes besides gold. needs: why it is not open.
-- env: wage, the gold a second is worth, 0 when unknown. start, far(a, b): seconds between places. have(key). pause: called often.
-- Returns stops in order, { key, title, place, group, items }, with { recipe, way, other, gap } each. The rest is locked, or unknown
-- without any way. Then its seconds, gold and costs, and how many have no estimate (guesses) or no known price (asks).
function P.Route(recipes, env)
  local closed, priced, original = {}, {}, {}
  if env.have then
    for _, recipe in ipairs(recipes) do
      for _, way in ipairs(recipe.ways) do
        if not way.farm and P.OnlyBalanceNeeds(way) and P.BalanceWay(way) then
          local value, why = routePrice(way, env.payment and env.payment(way) or env.have, env)
          if value then priced[way], original[value] = value, way else closed[way] = why end
        end
      end
    end
  end
  local stops, choices = choose(recipes, closed, priced, env)
  while share(choices, closed, priced, original, env) do stops, choices = choose(recipes, closed, priced, env) end
  local out, open = { stops = {}, locked = {}, unknown = {}, seconds = 0, gold = 0, costs = {}, guesses = 0, asks = 0 }, {}
  local from, parts = env.start, { {}, {} } -- what has an estimate, then what has none
  for group = SURE, GUESS do -- listed in this order, so that of two equally near stops the sure one is next
    for _, s in ipairs(stops) do if s.group == group then table.insert(parts[group == GUESS and 2 or 1], s) end end
  end
  for i, part in ipairs(parts) do
    for _, s in ipairs(P.Order(part, from, env)) do
      if i == 1 then out.seconds = out.seconds + env.far(from, s.place) end
      from, out.stops[#out.stops + 1] = s.place, s
    end
  end
  for _, c in ipairs(choices) do
    open[c.recipe] = true
    out.seconds, out.gold = out.seconds + (c.way.seconds or 0), out.gold + c.way.cost
    for _, cost in ipairs(c.way.costs or {}) do
      local sum = out.costs[cost.key] or { key = cost.key, qty = 0 } -- in the list, and by its key
      if sum.qty == 0 then out.costs[cost.key], out.costs[#out.costs + 1] = sum, sum end
      sum.qty = sum.qty + cost.qty
    end
    if not c.way.seconds then out.guesses = out.guesses + 1 end
    if c.way.ask then out.asks = out.asks + 1 end
  end
  for _, r in ipairs(recipes) do
    if not r.ways[1] then table.insert(out.unknown, { recipe = r }) elseif not open[r] then table.insert(out.locked, locked(r, closed, env)) end
  end
  table.sort(out.locked, sooner)
  return out
end
