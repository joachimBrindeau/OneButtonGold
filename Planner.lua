-- Pure planning logic: no WoW API here, so it can be tested outside the game.
local _, ns = ...
local P = {}
ns.Planner = P

P.AH_CUT = 0.05
P.SLIPPAGE = 1.10 -- most we pay for a material, relative to the planned price
P.MIN_RETURN = 0.20 -- must stay above SLIPPAGE - 1, so a plan bought at the limit still profits
P.MAX_SHARE = 0.34 -- most of the budget one product may use
P.MAX_LINES = 12
P.MIN_DAYS = 5 -- days of price history needed before we trust a product
P.SUPPLY_SHARE = 0.25 -- most of a material's listings we plan to buy

local floor, max, min = math.floor, math.max, math.min

-- lows: the lowest price of each scanned day. Returns the low-end (25th percentile) and the median.
-- Replaying real scans, planning on the low end lost money far less often than on today's price.
function P.History(lows)
  local s = {}
  for i, v in ipairs(lows) do s[i] = v end
  table.sort(s)
  return s[floor(0.25 * (#s - 1)) + 1], s[floor(0.5 * (#s - 1)) + 1]
end

-- How many of a product to have on sale: small until our own sales prove demand.
function P.Target(listed, sold, expired)
  local target = max(1, min(200, floor((listed or 0) * 0.02)))
  if (expired or 0) > (sold or 0) then target = max(1, floor(target / 2)) end
  return max(target, (sold or 0) * 2)
end

-- opps: { key, kind = "craft"|"vendor", output, yield, inputs = { { id, qty } }, stock }
-- env:  price(id) -> { now, low, median, days, listed } | nil, vendor(id) -> copper | nil,
--       have(id) -> count, sales(id) -> sold, expired, skip = { [key] = true }
function P.Plan(opps, env, budget)
  local candidates = {}
  for _, o in ipairs(opps) do
    local sale = not env.skip[o.key] and env.price(o.output)
    if sale and sale.now > 0 and sale.days >= P.MIN_DAYS then
      local cost, units = 0, {}
      for i, input in ipairs(o.inputs) do
        local vendor, ah = env.vendor(input[1]), env.price(input[1])
        local unit, source, supply = vendor, "vendor", math.huge
        if ah and ah.now > 0 and (not vendor or ah.now < vendor) then
          unit, source, supply = ah.now, "ah", floor(ah.listed * P.SUPPLY_SHARE)
        end
        if not unit then cost = nil break end
        units[i] = { id = input[1], qty = input[2], unit = unit, source = source, supply = supply }
        cost = cost + unit * input[2]
      end
      if cost and cost > 0 then
        local price = min(sale.now, sale.low)
        local profit = price * (1 - P.AH_CUT) * o.yield - cost
        if profit / cost >= P.MIN_RETURN then
          local cap = P.Target(sale.listed, env.sales(o.output)) - env.have(o.output)
          local runs = cap > 0 and max(1, floor(cap / o.yield)) or 0
          if o.stock then runs = min(runs, o.stock) end
          if runs > 0 then
            candidates[#candidates + 1] = { o = o, units = units, cost = cost, profit = profit, price = price, usual = sale.median, days = sale.days, runs = runs }
          end
        end
      end
    end
  end
  -- Total gain within one product's budget share: favours deep markets over many tiny ones.
  local share = budget * P.MAX_SHARE
  for _, c in ipairs(candidates) do c.score = c.profit * min(c.runs, max(1, floor(share / c.cost))) end
  table.sort(candidates, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return a.o.key < b.o.key
  end)

  local plan = { lines = {}, spend = 0, profit = 0 }
  local owned, supply, planned, left = {}, {}, {}, budget
  local least = max(100, min(1000, budget * 0.005)) -- skip trifles, but never let a big budget empty the plan
  for _, c in ipairs(candidates) do
    if #plan.lines >= P.MAX_LINES then break end
    if not planned[c.o.output] then
      for _, u in ipairs(c.units) do
        owned[u.id] = owned[u.id] or env.have(u.id)
        supply[u.id] = supply[u.id] or u.supply
      end
      local function cash(n)
        local total = 0
        for _, u in ipairs(c.units) do
          local buy = max(0, u.qty * n - owned[u.id])
          if buy > supply[u.id] then return math.huge end
          total = total + buy * u.unit
        end
        return total
      end
      local n = c.runs
      while n > 0 and cash(n) > min(left, share) do n = n - 1 end
      if n > 0 and c.profit * n >= least then
        local spend, inputs = cash(n), {}
        for i, u in ipairs(c.units) do
          local need = u.qty * n
          local buy = max(0, need - owned[u.id])
          owned[u.id] = max(0, owned[u.id] - need)
          supply[u.id] = supply[u.id] - buy
          inputs[i] = { id = u.id, qty = u.qty, unit = u.unit, source = u.source }
        end
        planned[c.o.output] = true
        left = left - spend
        plan.spend = plan.spend + spend
        plan.profit = plan.profit + c.profit * n
        plan.lines[#plan.lines + 1] = {
          key = c.o.key, kind = c.o.kind, output = c.o.output, yield = c.o.yield, inputs = inputs,
          recipe = c.o.recipe, prof = c.o.prof, left = n, runs = n, toPost = 0,
          unitCost = c.cost / c.o.yield, price = c.price, usual = c.usual, days = c.days, profit = c.profit * n,
        }
      end
    end
  end
  return plan
end

-- Lowest price worth posting at: anything below loses money after the cut.
function P.Floor(line)
  return math.ceil(line.unitCost / (1 - P.AH_CUT))
end

-- Materials still to get, given what is in the bags or on its way by mail.
function P.Shortages(lines, have)
  local need, order, out = {}, {}, {}
  for _, l in ipairs(lines) do
    if l.kind == "craft" and l.left > 0 then
      for _, i in ipairs(l.inputs) do
        if not need[i.id] then need[i.id] = { id = i.id, qty = 0, unit = i.unit, source = i.source } order[#order + 1] = i.id end
        need[i.id].qty = need[i.id].qty + i.qty * l.left
      end
    end
  end
  for _, id in ipairs(order) do
    local n = need[id]
    n.qty = n.qty - have(id)
    if n.qty > 0 then out[#out + 1] = n end
  end
  return out
end

-- A material became too expensive or ran out: shrink the plan to what we can still make.
function P.Shrink(lines, id, available)
  for _, l in ipairs(lines) do
    if l.kind == "craft" then
      for _, i in ipairs(l.inputs) do
        if i.id == id then
          l.left = min(l.left, floor(available / i.qty))
          available = available - l.left * i.qty
        end
      end
    end
  end
end
