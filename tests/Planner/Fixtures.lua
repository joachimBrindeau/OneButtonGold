-- Builds recipe chains for planner scenarios.
local G, P = ...
local eq = G.eq

-- Items: 3, 4, 5 are goods; 1, 6, 7, 8 are materials.
local function sale(now, listed, median) return { now = now, low = math.min(now, median or now), median = median or now, days = 9, listed = listed or 10000 } end
-- recipe(output, { item, count, ... }, yield, casts allowed)
local function recipe(output, inputs, yield, stock)
  local r = { key = "r" .. output, takes = { {} }, gives = P.Balances(output, yield or 1), stock = stock, recipe = output, prof = "X" }
  for i = 1, #inputs, 2 do table.insert(r.takes[1], { key = "i" .. inputs[i], qty = inputs[i + 1] }) end
  return r
end
-- Goods that a vendor sells, to sell as they are. stock: how many he has.
local function resale(id, stock) return { key = "v" .. id, takes = { P.Balances(id, 1) }, gives = P.Balances(id, 1), stock = stock } end
-- A profile that sets this, and nothing else.
local function profile(own) return setmetatable(own, { __index = P.BASE }) end
-- What is worth learning besides the plan of this world.
local function learn(opps, lessons, env, budget)
  budget = budget or 1000000
  return P.Learn(opps, lessons, select(2, P.Plan(opps, env, budget)), budget)
end
-- points: as for env.skill, a point worth this many seconds (worth). profile: what it sets.
-- w: recipes, prices, vendor, stock (of the vendor), free, have, budget, and what else the planner may be told
local function plan(w)
  local free = w.free or {}
  local opps, recipes = {}, {}
  for i, r in ipairs(w.recipes) do local id = P.Product(r) opps[i] = r if id then recipes[id] = recipes[id] or {} table.insert(recipes[id], r) end end
  local env = G.env({ recipes = recipes, errand = w.errand, seconds = w.seconds, skip = w.skip, sales = w.sales, prices = w.prices,
    vendor = function(id) return w.vendor and w.vendor[id], w.stock and w.stock[id] end,
    have = function(id) return (w.have or free)[id] or 0 end, free = function(id) return free[id] or 0 end })
  env.profile = profile(w.profile or { point = w.points and (w.worth or 60) })
  env.rate, env.daily, env.fills, env.slots = w.rate, w.daily, w.fills, w.slots
  env.paid, env.pays, env.pause, env.tell = w.paid, w.pays, w.pause, w.tell
  env.spots, env.saved, env.trips = w.spots, w.saved, w.trips
  env.skill = w.points and { points = w.points, loss = w.loss or 0 }
  return P.Plan(opps, env, w.budget or 1000000)
end
local function find(p, output, part) for _, l in ipairs(p.lines) do if l.output == output and (l.part or false) == (part or false) then return l end end end

-- Follows a plan as a player would: buys what is short, then crafts the first line it has the materials for, like Craft/Craft.lua. Every limit must hold for the whole of it.
local function follow(w, p, what)
  local free = w.free or {}
  local function have(id) return free[id] or 0 end
  local bags, spent, casts, atLimit, income, limit = {}, 0, {}, 0, 0, {}
  for id, n in pairs(free) do bags[id] = n end
  P.Parts(p.lines, have)
  for _, s in ipairs(P.Shortages(p.lines, have)) do
    local price, vendor = w.prices[s.id], w.vendor and w.vendor[s.id]
    if s.source == "ah" then
      assert(price, what .. ": buys what nobody sells") eq(s.unit, price.now, what .. ": today's price")
      assert(s.qty <= math.floor(price.listed * P.SUPPLY_SHARE), what .. ": buys too much of the market")
    else
      eq(s.unit, vendor, what .. ": the vendor's price")
      assert(s.qty <= (w.stock and w.stock[s.id] or math.huge), what .. ": more than the vendor has")
    end
    bags[s.id] = (bags[s.id] or 0) + s.qty
    spent = spent + s.qty * s.unit atLimit = atLimit + s.qty * s.limit limit[s.id] = s.limit / s.unit
  end
  eq(math.floor(p.spend + 0.5), math.floor(spent + 0.5), what .. ": spend is what must be bought")
  assert(spent <= (w.budget or 1000000) + 0.01, what .. ": over budget")
  for _, l in ipairs(p.lines) do
    eq(l.toPost, 0, what .. ": nothing to post yet") if l.part then eq(l.price, nil, what .. ": a part has no price") end
    if not l.part then income = income + (P.Net(l.price) + (l.loss or 0)) * l.yield * l.left end
  end
  -- Each product alone must profit too, with every material at its limit. A part costs what its own materials do.
  local function worst(l)
    local cost = 0
    for _, i in ipairs(l.inputs) do
      local part
      if i.made then for _, q in ipairs(p.lines) do if q.part and q.output == i.id then part = q end end end
      cost = cost + i.qty * (part and worst(part) or i.unit * (limit[i.id] or 1))
    end
    return cost / l.yield
  end
  for _, l in ipairs(p.lines) do
    if not l.part and not next(free) then assert(P.Net(l.price) + (l.loss or 0) > worst(l) - 0.001, what .. ": a product that loses money at the limits") end
  end
  local todo, crafted, last = {}, true, {}
  for i, l in ipairs(p.lines) do
    todo[i] = l.left
    for _, m in ipairs(l.inputs) do last[m.id] = true end
    assert(not (l.part and last[l.output]), what .. ": a part comes before all that needs it")
  end
  while crafted do
    crafted = false
    for i, l in ipairs(p.lines) do
      local n = todo[i]
      for _, m in ipairs(l.inputs) do n = math.min(n, math.floor((bags[m.id] or 0) / m.qty)) end
      if n > 0 then
        crafted, todo[i], casts[l.recipe] = true, todo[i] - n, (casts[l.recipe] or 0) + n
        for _, m in ipairs(l.inputs) do bags[m.id] = bags[m.id] - m.qty * n end
        if l.part then bags[l.output] = (bags[l.output] or 0) + n * l.yield end -- goods to post are no materials
        break
      end
    end
  end
  for i, l in ipairs(p.lines) do assert(todo[i] == 0, ("%s: material missing for %d Item%d"):format(what, todo[i], l.output)) end
  for _, r in ipairs(w.recipes) do assert(not r.stock or (casts[r.recipe] or 0) <= r.stock, what .. ": more casts than the cooldown allows") end
  if #p.lines > 0 and not next(free) then assert(income > atLimit, what .. ": a loss when bought at the limit") end
  return p
end

-- the cheapest source
local function chain(ore, w)
  w = w or {}
  w.recipes = w.recipes or { recipe(3, { 1, 2 }), recipe(1, { 6, 1 }) }
  w.prices = w.prices or { [1] = sale(100), [3] = sale(1000), [6] = ore and sale(ore) }
  return follow(w, plan(w), "ore at " .. tostring(ore)), w
end

return { sale = sale, recipe = recipe, resale = resale, profile = profile, learn = learn, plan = plan, find = find, follow = follow, chain = chain }
