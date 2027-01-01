-- Replays the planner against recorded prices.
local P, dir, print, folder = ...
if not dir then return end

local function zero() return 0 end
local function nothing() end
local function count(t, id) return t[id] or 0 end
local function price(now, listed, lows)
  local lo, med = P.History(lows)
  return { now = now, listed = listed, low = lo, median = med, days = #lows }
end

local function scans()
  local all, days = {}, {}
  local file = io.open(dir .. "/scans.tsv")
  if file then
    local history = {}
    for row in file:lines() do
      local day, id, now, listed = row:match("^(%d+)\t(%d+)\t(%d+)\t(%d+)$")
      day, id = tonumber(day), tonumber(id)
      assert(day and (not days[#days] or day >= days[#days]), "scans.tsv must be in day order")
      if not all[day] then days[#days + 1], all[day] = day, {} end
      assert(not all[day][id], "duplicate item on a scan day")
      local lows = history[id] or {}
      history[id], lows[#lows + 1] = lows, tonumber(now)
      all[day][id] = price(tonumber(now), tonumber(listed), { unpack(lows) })
    end
    file:close()
    return all, days
  end
  local prices = {}
  for row in io.lines(dir .. "/history.tsv") do
    local id, now, listed, rest = row:match("^(%d+)\t(%d+)\t(%d+)\t(.+)$")
    assert(id, "invalid history.tsv row")
    local lows = {} for v in rest:gmatch("%d+") do lows[#lows + 1] = tonumber(v) end
    assert(#lows > 0, "missing prices in history.tsv row")
    prices[tonumber(id)] = price(tonumber(now), tonumber(listed), lows)
  end
  assert(next(prices), "history.tsv has no prices")
  for i = 1, 8 do days[i], all[i] = i, prices end
  return all, days, true
end

local function recipes()
  local vendor, byID, known, opps = {}, {}, {}, {}
  for row in io.lines(dir .. "/ctx.tsv") do
    local f = {} for x in (row .. "\t"):gmatch("(.-)\t") do f[#f + 1] = x end
    if f[1] == "V" then vendor[tonumber(f[2])] = tonumber(f[3])
    elseif f[1] == "D" and f[4] ~= "0" then
      local inputs = {} for id, q in f[7]:gmatch("(%d+):(%d+)") do inputs[#inputs + 1] = { key = "i" .. id, qty = tonumber(q) } end
      if #inputs > 0 then
        byID[f[2]] = { key = "r" .. f[2], kind = "craft", recipe = tonumber(f[2]), takes = { inputs },
          gives = { { key = "i" .. f[4], qty = math.max(1, math.floor(tonumber(f[5]))) } }, stock = tonumber(f[6]) > 60 and 1 or nil }
      end
    elseif f[1] == "R" then known[f[4]] = true end
  end
  for id, r in pairs(byID) do if known[id] then opps[#opps + 1] = r end end
  return opps, vendor
end

-- The same candidates as the planner of 93fe585 reads them: an output, a yield and input pairs.
local function oldForm(opps)
  local out = {}
  for i, o in ipairs(opps) do
    local inputs = {}
    for _, t in ipairs(o.takes[1]) do inputs[#inputs + 1] = { tonumber(t.key:sub(2)), t.qty } end
    out[i] = { key = o.key, kind = o.kind, output = tonumber(o.gives[1].key:sub(2)), yield = o.gives[1].qty, inputs = inputs, stock = o.stock }
  end
  return out
end

local function quote(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

local function hourly(folder, opps)
  local wanted, ids = {}, {}
  for _, r in ipairs(opps) do
    wanted[r.output] = true
    for _, m in ipairs(r.inputs) do wanted[m[1]] = true end
  end
  for id in pairs(wanted) do ids[#ids + 1] = id end
  local input = assert(io.popen("python3 tools/snapshots.py replay -- " .. quote(folder) .. " " .. table.concat(ids, " ")))
  local load = dofile("tests/Rounds/SnapshotPrices.lua")
  local ok, all, moments, breaks = pcall(load, input:lines(), price, print)
  input:close()
  assert(ok, all)
  return all, moments, breaks
end

local function oldPlanner()
  local root = os.getenv("TMPDIR") or "/tmp"
  local tmp = assert(io.popen("mktemp -d " .. quote(root .. "/onebuttongold.XXXXXXXX")))
  local dirOld = tmp:read("*l")
  tmp:close()
  assert(dirOld, "could not make a scratch folder for planner 93fe585")
  local ns = {}
  local files = { "Prices", "Lines", "Planner", "Materials" }
  local ok, err = pcall(function()
    for _, name in ipairs(files) do
      local path = dirOld .. "/" .. name .. ".lua"
      assert(os.execute("git show 93fe585:src/Plan/Planner/" .. name .. ".lua > " .. quote(path)) == 0, "could not read planner 93fe585")
      assert(loadfile(path))("OneButtonGold", ns)
    end
  end)
  for _, name in ipairs(files) do os.remove(dirOld .. "/" .. name .. ".lua") end
  assert(os.remove(dirOld))
  assert(ok, err)
  assert(ns.Planner.DAYS == 5, "expected the five-day planner from 93fe585")
  return ns.Planner
end

local START = 1000000
local function replay(label, planner, opps, vendor, all, days, first, last, rolling, share, limit)
  local money, spent, earned, gain, peak, plans, casts = START, 0, 0, 0, 0, 0, 0
  local bags, goods, lines = {}, {}, {}
  local function free(id) return bags[id] and bags[id].qty or 0 end
  local function materialsCost()
    local cost = 0
    for _, b in pairs(bags) do cost = cost + b.cost end
    return cost
  end
  local function goodsCost()
    local cost = 0
    for _, g in ipairs(goods) do cost = cost + g.qty * g.cost end
    return cost
  end
  -- Keep the copper paid, even as materials become goods or go up for sale.
  local function atWork() return materialsCost() + goodsCost() end
  local ns = { Core = { Profile = function() return P.BASE end }, char = { limit = limit }, AtWork = atWork }
  local budgetFile = assert(loadfile((os.getenv("ONEBUTTONGOLD_DIR") or ".") .. "/src/Plan/Budget.lua"))
  setfenv(budgetFile, { GetMoney = function() return money end, StaticPopupDialogs = {}, math = math })("OneButtonGold", ns)

  for visit = first, last do
    local prices, have = all[days[visit]], {}
    for _, g in ipairs(goods) do
      if g.ask then
        -- Fractional sales count expected receipts, not observed sales.
        local sold = g.qty * share
        g.qty, money, earned = g.qty - sold, money + planner.Net(g.ask) * sold, earned + (planner.Net(g.ask) - g.cost) * sold
      elseif prices[g.id] then
        local ask = math.min(g.price, prices[g.id].now)
        if ask >= planner.Floor({ unitCost = g.cost }) then g.ask = ask end
      end
      have[g.id] = count(have, g.id) + g.qty
    end
    if rolling or #lines == 0 then
      local budget, before = ns.Core.Budget(), atWork()
      local plan = planner.Plan(opps, {
        price = function(id) return prices[id] end, vendor = function(id) return vendor[id] end,
        have = function(id) return count(have, id) + free(id) end, free = free,
        paid = rolling and function(id) return bags[id] and bags[id].paid or 0 end or nil,
        sales = function() return 0, 0 end, deposit = nothing,
        most = function() return math.huge end, -- the old planner still asks for it
        seconds = zero, errand = nothing, skip = {},
      }, budget)
      lines, plans = plan.lines, plans + (#plan.lines > 0 and 1 or 0)
      assert(plan.spend <= budget, label .. ": planned spend exceeds budget")
      assert(not limit or before + plan.spend <= limit + 0.0001, label .. ": planned spend exceeds gold limit")
      local bought = 0
      for _, s in ipairs(planner.Shortages(lines, free)) do
        local cost = s.qty * s.unit
        local b = bags[s.id] or { qty = 0, cost = 0, paid = 0 }
        b.qty, b.cost, b.paid = b.qty + s.qty, b.cost + cost, math.max(b.paid, s.unit)
        bags[s.id], bought = b, bought + cost
      end
      assert(bought == plan.spend, label .. ": purchases do not match planned spend")
      money, spent = money - bought, spent + bought
      peak = math.max(peak, atWork())
      assert(not limit or peak <= limit + 0.0001, label .. ": purchases exceed gold limit")
    end
    for i = #lines, 1, -1 do
      local l, cost = lines[i], 0
      local runs = math.ceil(l.left / 2)
      for _, m in ipairs(l.inputs) do
        local b, qty = bags[m.id], runs * m.qty
        assert(b and b.qty >= qty, label .. ": not enough materials to craft")
        local used = b.cost * qty / b.qty
        b.qty, b.cost, cost = b.qty - qty, b.cost - used, cost + used
        if b.qty == 0 then bags[m.id] = nil end
      end
      local qty = runs * l.yield
      goods[#goods + 1] = { id = l.output, qty = qty, cost = cost / qty, price = l.price }
      l.left, casts, gain = l.left - runs, casts + runs, gain + planner.Net(l.price) * qty - cost
      if l.left == 0 then table.remove(lines, i) end
    end
    assert(math.abs(money + atWork() - START - earned) < 0.0001, label .. ": gold does not add up")
  end
  print(("%s: %d visits, %d nonempty plans, %d crafts, spent %.2fg, crafted margin %.2fg, sales profit %.2fg (%s per gold spent), "
      .. "peak at work %.2fg, unsold goods %.2fg, unused materials %.2fg")
    :format(label, last - first + 1, plans, casts, spent / 10000, gain / 10000, earned / 10000,
      spent > 0 and ("%.1f%%"):format(100 * earned / spent) or "none", peak / 10000, goodsCost() / 10000, materialsCost() / 10000))
  return peak, spent
end

local old = oldPlanner()
local opps, vendor = recipes()
assert(#opps > 0, "ctx.tsv has no known recipes with inputs")
local oldOpps = oldForm(opps)
local all, days, snapshot, breaks
if folder then all, days, breaks = hourly(folder, oldOpps) else all, days, snapshot = scans() end
print("Same assumption for both: half of posted stock sells per visit at its posted price. With no daily sales data, both use listing counts for demand.")
local function compare(label, first, last)
  replay(label .. " old", old, oldOpps, vendor, all, days, first, last, false, 0.5)
  replay(label .. " rolling", P, opps, vendor, all, days, first, last, true, 0.5)
  replay(label .. " old, 15g limit", old, oldOpps, vendor, all, days, first, last, false, 0.5, 150000)
  replay(label .. " rolling, 15g limit", P, opps, vendor, all, days, first, last, true, 0.5, 150000)
end
local limit = 500000
local noSalesFirst = math.max(1, #days - 7)
if folder then
  local function when(at) return os.date("!%Y-%m-%d %H:%M UTC", at) end
  local first, split = 1, math.floor((math.floor(days[1] / 86400) + math.floor(days[#days] / 86400)) / 2)
  local function window(last)
    local part = math.floor(days[1] / 86400) == math.floor(days[#days] / 86400) and "Hourly"
      or (math.floor(days[first] / 86400) <= split and "Early" or "Late")
    compare(("%s %s to %s"):format(part, when(days[first]), when(days[last])), first, last)
  end
  print(("Blizzard Auction House: %d complete hourly snapshots. Each comparison starts with empty bags and carries no stock across a gap."):format(#days))
  print(("Products still require %d observed days of price history per item."):format(P.MIN_DAYS))
  for i = 2, #days do
    local day = math.floor(days[i] / 86400)
    if breaks[i] or (day > split and math.floor(days[i - 1] / 86400) <= split) then window(i - 1); first = i end
    if breaks[i] then noSalesFirst = math.max(noSalesFirst, i) end
  end
  window(#days)
elseif snapshot then
  compare("Snapshot", 1, #days)
else
  local first = P.MIN_DAYS
  local mid = math.floor((first + #days) / 2)
  assert(mid > first and #days - mid > 1, "not enough dated scans for two replay windows")
  compare(("Early %d to %d"):format(days[first], days[mid]), first, mid)
  compare(("Late %d to %d"):format(days[mid + 1], days[#days]), mid + 1, #days)
end
replay("Rolling, no sales, 50g limit", P, opps, vendor, all, days, noSalesFirst, #days, true, 0, limit)

-- A small market that can use the whole limit, then has no headroom on later visits.
local market, small = {}, { [1] = price(5000, 10000, { 5000 }) }
for id = 2, 6 do
  market[#market + 1] = { key = tostring(id), kind = "craft", recipe = id, takes = { { { key = "i" .. 1, qty = 1 } } }, gives = { { key = "i" .. id, qty = 1 } } }
  small[id] = price(10000, 10000, { 10000, 10000, 10000, 10000, 10000 })
end
local peak, spent = replay("Limit check, no sales", P, market, {}, { small, small, small }, { 1, 2, 3 }, 1, 3, true, 0, limit)
assert(peak == limit and spent == limit, "limit check must fill the limit without buying more")
