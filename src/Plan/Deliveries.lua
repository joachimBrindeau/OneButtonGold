-- Goods committed to deliveries, separate from goods waiting to be sold.
local _, ns = ...
local D = {}
ns.Deliveries = D

function D.List() return ns.char.deliveries end

function D.Quest(s) return tonumber(s.id:match("^q(%d+)$")) end

local function loaded()
  return not ns.Exchanges.Missing() and ns.Exchanges.Ready()
end

function D.Remaining(s)
  if s.closed then return 0 end
  local r = ns.Exchanges.Get(s.id)
  if r and r.by.quest and r.limits and r.limits.once and loaded() then
    return s.done == 0 and not C_QuestLog.IsQuestFlaggedCompleted(r.by.quest) and 1 or 0
  end
  return s.runs - s.done
end

local function matches(kept, costs)
  if not costs then return false end
  local count = 0
  for _ in pairs(kept) do count = count + 1 end
  if count ~= #costs then return false end
  for _, cost in ipairs(costs) do if kept[cost.key] ~= cost.qty then return false end end
  return true
end

local function validate()
  local list = D.List()
  if not list[1] or not loaded() then return end
  for _, s in ipairs(list) do
    if D.Remaining(s) > 0 then
      local r = ns.Exchanges.Get(s.id)
      if not r then s.closed = "Delivery " .. s.id .. " is no longer known"
      elseif not matches(s.kept, r.takes and r.takes[s.alt]) then s.closed = "Delivery " .. s.id .. " changed" end
      if s.closed then ns.Say(s.closed) end
    end
  end
end
ns.On("PLAYER_LOGIN", function() ns.Exchanges.OnChange(validate) end)

function D.Set(chain)
  local out = {}
  for _, s in ipairs(chain.steps) do
    local r, kept = ns.Exchanges.Get(s.id), {}
    for _, cost in ipairs(r and r.takes and r.takes[s.alt] or {}) do
      kept[cost.key] = cost.qty
    end
    local quest = r and r.by.quest
    out[#out + 1] = { id = s.id, alt = s.alt, runs = s.runs, done = 0, kept = kept, accepted = quest and C_QuestLog.IsOnQuest(quest) or nil }
  end
  local buys = {}
  for id, b in pairs(chain.buys) do
    local vendor = ns.Sources.VendorPrice(id)
    buys[id] = { qty = b.qty, unit = b.unit, source = vendor and vendor <= b.unit and "vendor" or "ah" }
  end
  ns.char.deliveries, ns.char.deliveryBuys = out, buys
  ns.char.deliveryAt = #out > 0 and time() or nil
  -- The existing Auction House purchase bookkeeping needs a plan even when we buy only for deliveries.
  if #out > 0 and not ns.char.plan then ns.char.plan = ns.Planner.NewPlan() end
end

function D.Active()
  return D.Next() ~= nil
end

function D.HoldsPlan()
  local s, at = D.Next(), ns.char.deliveryAt
  return s and not s.refused and at and time() - at <= ns.Sources.OLD or false
end

function D.Ready()
  return D.Active() and loaded()
end

function D.Next()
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
  local n, net, planned = 0, 0, {}
  for _, step in ipairs(D.List()) do
    local r = buying and ns.Exchanges.Get(step.id)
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
  s.done, s.accepted = s.done + 1, nil
  ns.Settle()
end

local recovered = {} -- a completion flag already counted this turn-in; a new acceptance starts the next run
function D.Accepted(id)
  recovered[id] = nil
  for _, s in ipairs(D.List()) do
    if not s.closed and s.done < s.runs and D.Quest(s) == id then s.accepted = true return end
  end
end

function D.Removed(id)
  local list = D.List()
  for _, s in ipairs(list) do
    if s.accepted and not s.closed and s.done < s.runs and D.Quest(s) == id then
      local done = s.done
      C_Timer.After(ns.ANSWER, function()
        if D.List() ~= list or s.closed or s.done ~= done then return end
        if C_QuestLog.IsQuestFlaggedCompleted(id) then
          recovered[id] = true
          return D.Finish(s)
        end
        if C_QuestLog.IsOnQuest(id) then return end
        s.accepted, s.closed = nil, "Delivery " .. s.id .. " was abandoned"
        ns.Say(s.closed)
        ns.Refresh()
      end)
      return
    end
  end
end

function D.TurnedIn(id)
  if recovered[id] then return end
  for _, s in ipairs(D.List()) do
    if not s.closed and s.done < s.runs and D.Quest(s) == id then return D.Finish(s) end
    if D.Remaining(s) > 0 then return end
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
