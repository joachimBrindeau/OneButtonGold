-- Goods committed to deliveries, separate from goods waiting to be sold.
local _, ns = ...
local D = {}
ns.Deliveries = D

function D.List() return ns.char.deliveries end

function D.Remaining(s)
  if s.closed then return 0 end
  local r = s.record
  if r and r.by.quest and r.limits and r.limits.once then
    return s.done == 0 and not C_QuestLog.IsQuestFlaggedCompleted(r.by.quest) and 1 or 0
  end
  return s.runs - s.done
end

local function copy(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do out[k] = copy(v) end
  return out
end

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

local function loaded()
  return not ns.Exchanges.Missing() and ns.Exchanges.Ready()
end

local function validate()
  local list = D.List()
  if not list[1] or not loaded() then return end
  for _, s in ipairs(list) do
    if D.Remaining(s) > 0 then
      local r = ns.Exchanges.Get(s.id)
      if not r then s.closed = "Delivery " .. s.id .. " is no longer known"
      elseif not same(s.record, r) then s.closed = "Delivery " .. s.id .. " changed" end
      if s.closed then ns.Say(s.closed) end
    end
  end
end

function D.Set(chain)
  local out = {}
  for _, s in ipairs(chain.steps) do
    local r, kept = ns.Exchanges.Get(s.id), {}
    for _, cost in ipairs(r and r.takes and r.takes[s.alt] or {}) do
      kept[cost.key] = cost.qty
    end
    out[#out + 1] = { id = s.id, alt = s.alt, runs = s.runs, done = 0, kept = kept, record = copy(r) }
  end
  local buys = {}
  for id, b in pairs(chain.buys) do
    local vendor = ns.Sources.VendorPrice(id)
    buys[id] = { qty = b.qty, unit = b.unit, source = vendor and vendor <= b.unit and "vendor" or "ah" }
  end
  ns.char.deliveries, ns.char.deliveryBuys = out, buys
  if #out > 0 and not ns.char.plan then ns.char.plan = ns.Planner.NewPlan() end
end

function D.Active()
  return D.Next() ~= nil
end

function D.Ready()
  return D.Active() and loaded()
end

function D.Next()
  validate()
  for _, s in ipairs(D.List()) do
    if D.Remaining(s) > 0 then return s, ns.Exchanges.Get(s.id) end
  end
end

local function quantity(takes, key)
  local n = 0
  for _, cost in ipairs(takes or {}) do
    if cost.key == key and cost.qty then n = n + cost.qty end
  end
  return n
end

-- Future exchanges may supply a later step, but cannot supply an earlier one.
local function needed(key, buying)
  validate()
  local n, net, planned = 0, 0, {}
  for _, step in ipairs(D.List()) do
    local r = step.record
    local runs = D.Remaining(step)
    if runs > 0 then
      planned[step.id] = true
      local total = runs * (step.kept[key] or 0)
      if buying and total > 0 and r and r.by.starter and key == "i" .. r.by.starter and C_QuestLog.IsOnQuest(r.by.quest) then total = total - 1 end
      net = net + total
      n = math.max(n, net)
      if buying and r then net = net - runs * quantity(r.gives, key) end
    end
  end
  for _, r in ipairs(ns.Exchanges.Taking(key)) do
    if not planned[r.id] and r.by.quest and r.takes and C_QuestLog.IsOnQuest(r.by.quest) then
      -- Until the game identifies a chosen alternative, none of its goods are safe to sell.
      local most = 0
      for _, takes in ipairs(r.takes) do most = math.max(most, quantity(takes, key)) end
      n = n + most
    end
  end
  return n
end

function ns.KeptAside(id) return needed("i" .. id) end

local function canSupply()
  local s = D.Next()
  return s and not s.refused and loaded()
end

function D.Fetch(have, stock)
  local out, seen = {}, {}
  if not canSupply() then return out end
  for _, s in ipairs(D.List()) do
    local r = ns.Exchanges.Get(s.id)
    for _, cost in ipairs(r and D.Remaining(s) > 0 and r.takes and r.takes[s.alt] or {}) do
      local id = tonumber(cost.key:match("^i(%d+)$"))
      if id and not seen[id] then
        local qty = math.min(needed(cost.key, true) - have(id), stock(id))
        if qty > 0 then out[#out + 1] = { id = id, qty = qty } end
        seen[id] = true
      end
    end
  end
  return out
end

function D.Shortages(have)
  local out = {}
  if not canSupply() then return out end
  for id, b in pairs(ns.char.deliveryBuys or {}) do
    local n = needed("i" .. id, true)
    local qty = math.min(b.qty, n - have(id))
    if qty > 0 then
      local seen = b.source == "ah" and ns.Sources.Price(id)
      local unit = b.source == "vendor" and ns.Sources.VendorPrice(id) or seen and seen.now
      if unit then
        out[#out + 1] = { id = id, qty = qty, unit = unit, limit = b.unit * ns.Planner.SLIPPAGE, source = b.source, delivery = qty }
      end
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

function D.Finish(s)
  if s.closed or s.done >= s.runs then return end
  s.done = s.done + 1
  ns.Settle()
end

function D.TurnedIn(id)
  validate()
  for _, s in ipairs(D.List()) do
    local r = s.record
    if not s.closed and s.done < s.runs and r and r.by.quest == id then
      return D.Finish(s)
    end
  end
end

function D.Refuse(s, reason)
  if D.Next() ~= s then return end
  s.refused = reason
  ns.Refresh()
end

function D.Scanned()
  for _, s in ipairs(D.List()) do s.refused = nil end
end
