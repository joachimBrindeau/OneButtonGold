-- Goods committed to deliveries, separate from goods waiting to be sold.
local _, ns = ...
local D = {}
local P = ns.Planner
ns.Deliveries = D

function D.List() return ns.char.deliveries end

function D.Quest(s) return tonumber(s.id:match("^q(%d+)$")) end

local function loaded()
  return not ns.Exchanges.Missing() and ns.Exchanges.Ready()
end

function D.Remaining(s)
  if s.closed or ns.char.deliveryEnd then return 0 end
  local r = ns.Exchanges.Get(s.id)
  if r and r.by.quest and loaded() then
    if r.limits and r.limits.once and s.done > 0 then return 0 end
    return math.min(s.runs - s.done, ns.Exchanges.Left(r))
  end
  return s.runs - s.done
end

local function ended(outcome)
  ns.char.deliveryEnd, ns.char.deliveryBuys, ns.char.deliveryAt, ns.char.deliveryCrafts = outcome, nil, nil, nil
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
      if s.closed then
        ended("closed")
        ns.Say(s.closed)
        return
      end
    end
  end
end
ns.On("PLAYER_LOGIN", function() ns.Exchanges.OnChange(validate) end)

function D.Set(chain, owner)
  local out = {}
  for _, s in ipairs(chain.steps) do
    local r, kept = ns.Exchanges.Get(s.id), {}
    for _, cost in ipairs(r and r.takes and r.takes[s.alt] or {}) do
      kept[cost.key] = cost.qty
    end
    if s.resale then kept = s.resale end
    local quest = r and r.by.quest
    local onQuest = quest and C_QuestLog.IsOnQuest(quest)
    out[#out + 1] = { id = s.id, alt = s.alt, runs = s.runs, done = 0, kept = kept, resale = s.resale,
      accepted = onQuest or nil, incompleteAtAccept = onQuest and not C_QuestLog.IsQuestFlaggedCompleted(quest) or nil }
  end
  local buys = {}
  for id, b in pairs(chain.buys) do
    local vendor = not b.source and ns.Sources.VendorPrice(id)
    buys[id] = { qty = b.qty, unit = b.unit, source = b.source or (vendor and vendor <= b.unit and "vendor" or "ah") }
  end
  local crafts, placed, ids = {}, {}, {}
  for id, m in pairs(chain.makes or {}) do
    local recipe = ns.char.recipes[m.recipe]
    if not recipe or P.Product(recipe) ~= id or m.qty % P.Yield(recipe) ~= 0 then return end
    ids[#ids + 1] = id
  end
  table.sort(ids)
  local function add(id, m)
    if placed[id] then return end
    placed[id] = true
    for _, u in ipairs(m.units) do
      local input = chain.makes[u.id]
      if input then add(u.id, input) end
    end
    local recipe = ns.char.recipes[m.recipe]
    local line = P.NewLine(recipe, m.units, m.unit)
    P.Grow(line, m.qty / line.yield)
    crafts[#crafts + 1] = line
  end
  for _, id in ipairs(ids) do add(id, chain.makes[id]) end
  ns.char.deliveryCrafts = crafts
  ns.char.deliveries, ns.char.deliveryBuys = out, buys
  ns.char.deliveryOwner, ns.char.deliveryEnd = owner, nil
  ns.char.deliveryAt = #out > 0 and time() or nil
  D.SizeCrafts()
  -- The existing Auction House purchase bookkeeping needs a plan even when we buy only for deliveries.
  if #out > 0 and not ns.char.plan then ns.char.plan = ns.Planner.NewPlan() end
  return true
end

function D.Choose(way, line)
  if D.Active() or ns.Settling() then return end
  if line then
    if not loaded() or not ns.Exchanges.Get(way.exchange) then return end
    local steps, chain = {}, way.chain
    for i, s in ipairs(chain and chain.steps or {}) do steps[i] = s end
    local costs, gold = {}, way.baseCost or way.cost
    if gold > 0 then costs.g = gold end
    for _, c in ipairs(way.costs) do costs[c.key] = c.qty end
    steps[#steps + 1] = { id = way.exchange, alt = 1, runs = 1, resale = costs }
    return D.Set({ steps = steps, buys = chain and chain.buys or {}, makes = chain and chain.makes }, { line = line.key })
  elseif way.chain then
    if D.Earned(way) then return end
    return D.Set(way.chain, { recipe = way.recipe, stop = way.stop })
  end
end

-- The new plan is installed. Lessons can be checked once their fresh list is available.
function D.Adopted(ways)
  local owner = ns.char.deliveryOwner
  if not owner then return end
  if owner.line then
    for _, line in ipairs(ns.Lines()) do
      if line.key == owner.line and line.exchange and line.left > 0 then return end
    end
  elseif ways then
    for _, way in ipairs(ways) do if not way.farm and way.recipe == owner.recipe and way.stop == owner.stop then return end end
  else return end
  if not ns.char.deliveryEnd then ended("skipped") end
  ns.char.deliveryOwner = nil
end

function D.SkipItem()
  local owner = ns.char.deliveryOwner
  if not owner or ns.char.deliveryEnd then return end
  if owner.line then
    for _, line in ipairs(ns.Lines()) do if line.key == owner.line then return { line = line } end end
  else
    for _, l in ipairs(ns.Worthwhile.All()) do
      if l.recipe == owner.recipe and l.stop == owner.stop then return { learn = l } end
    end
    return { learn = owner }
  end
end

local skipped = {}
function D.OnSkip(fn) skipped[#skipped + 1] = fn end

function D.Skip(item)
  for _, fn in ipairs(skipped) do fn(item) end
  local owner = ns.char.deliveryOwner
  local l = item.learn
  if owner and (item.line and item.line.key == owner.line or l and l.recipe == owner.recipe and l.stop == owner.stop) then
    ended("skipped")
    if l then ns.Sources.Close(l, "Skipped") end
  end
end

function D.Earned(way)
  local owner = ns.char.deliveryOwner
  return owner and owner.recipe == way.recipe and owner.stop == way.stop and ns.char.deliveryEnd == "done"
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

local function text(r, costs)
  local gold, other = 0, {}
  for _, c in ipairs(costs or {}) do
    if c.key == "g" then gold = gold + (c.qty or 0) else other[#other + 1] = c end
  end
  local q = r.by.quest and ns.Quest(r.by.quest)
  local title = r.by.quest and C_QuestLog.GetTitleForQuestID(r.by.quest)
  local id = r.by.item or r.by.use
  local price = (#other > 0 or gold > 0) and ns.Sources.CostText(gold, #other > 0 and other or nil) or nil
  return id and ns.Name(id) or title or q and q.name or r.id, price
end

local function accepted(r, planned)
  return not planned[r.id] and r.by.quest and r.takes and C_QuestLog.IsOnQuest(r.by.quest)
end

local function quantity(takes, key)
  local n = 0
  for _, cost in ipairs(takes or {}) do
    if cost.key == key and cost.qty then n = n + cost.qty end
  end
  return n
end

local function questReserve(r, key)
  local most = 0
  for _, takes in ipairs(r.takes) do most = math.max(most, quantity(takes, key)) end
  return most
end

function D.Rows()
  local out, planned, kept = {}, {}, {}
  for _, line in ipairs(D.CraftParts()) do
    if line.left > 0 then
      out[#out + 1] = { name = "Craft " .. ns.Name(line.output), qty = line.left * line.yield }
    end
  end
  for _, s in ipairs(D.List()) do
    local r, n = ns.Exchanges.Get(s.id), D.Remaining(s)
    if r and n > 0 then
      planned[r.id] = true
      local name, cost = text(r, r.takes and r.takes[s.alt])
      local near = r.place and ns.Nearest(r.place)
      out[#out + 1] = { name = name .. (near and " at " .. near.name or ""), qty = n, note = s.refused or cost }
    end
  end
  ns.Exchanges.Each(function(r)
    if not accepted(r, planned) then return end
    local costs, seen = {}, {}
    for _, takes in ipairs(r.takes) do
      for _, cost in ipairs(takes) do
        local key = cost.key
        if key:sub(1, 1) == "i" and not seen[key] then
          seen[key] = true
          local qty = questReserve(r, key)
          if qty > 0 then costs[#costs + 1] = { key = key, qty = qty } end
        end
      end
    end
    if not costs[1] then return end
    table.sort(costs, function(a, b) return a.key < b.key end)
    local name, cost = text(r, costs)
    kept[#kept + 1] = { name = name, note = "Kept aside: " .. cost, key = r.id }
  end)
  table.sort(kept, function(a, b) return a.name < b.name or a.name == b.name and a.key < b.key end)
  for _, row in ipairs(kept) do out[#out + 1] = row end
  return out
end

-- Future exchanges may supply a later step, but cannot supply an earlier one.
local function needed(key, buying, paying)
  local n, net, planned = 0, 0, {}
  for _, step in ipairs(D.List()) do
    local r = buying and ns.Exchanges.Get(step.id)
    local runs = D.Remaining(step)
    if runs > 0 then
      planned[step.id] = true
      local total = (runs - (step == paying and 1 or 0)) * (step.kept[key] or 0)
      if buying and total > 0 and r and r.by.starter and key == "i" .. r.by.starter and C_QuestLog.IsOnQuest(r.by.quest) then total = total - 1 end
      net = net + total
      n = math.max(n, net)
      if buying and r then net = net - runs * quantity(r.gives, key) end
    end
  end
  if buying then return n end
  local other = 0
  for _, r in ipairs(ns.Exchanges.Taking(key)) do
    if accepted(r, planned) then
      -- Until the game identifies a chosen alternative, none of its goods are safe to sell.
      other = other + questReserve(r, key)
    end
  end
  return n + other, other
end

local function canSupply()
  local s = D.Next()
  return s and not s.refused and loaded()
end

local function demand(id) return needed("i" .. id, true) end

local function supply(id, qty)
  local _, other = needed("i" .. id)
  return math.max(0, qty - other)
end

-- The saved crafts still wanted. held: also while the delivery cannot go on, because its materials stay aside until it ends.
local function craftParts(held)
  local lines = {}
  if not (held and D.Next() or canSupply()) then return lines end
  for _, line in ipairs(ns.char.deliveryCrafts or {}) do
    if ns.Sources.Knows(line.recipe) and not ns.db.never[line.key] then lines[#lines + 1] = line end
  end
  return lines
end

function D.CraftParts() return craftParts() end

function D.SizeCrafts()
  local lines = D.CraftParts()
  if lines[1] then P.Parts(lines, function(id) return supply(id, ns.Owned(id)) end, demand) end
end

function D.IsCraft(line)
  for _, part in ipairs(ns.char.deliveryCrafts or {}) do if part == line then return true end end
end

function D.CraftStock(id)
  return math.max(0, supply(id, ns.Bags(id)) - demand(id))
end

-- What the plan's resales claim of an item until their delivery holds it. A new plan may use it for something else.
local function claimed(key)
  local n, owner = 0, D.Active() and ns.char.deliveryOwner
  for _, l in ipairs(ns.Core.Planning() and {} or ns.Lines()) do
    if l.exchange and l.left > 0 and not (owner and owner.line == l.key) then n = n + (l.exchange.claimed and l.exchange.claimed[key] or 0) end
  end
  return n
end

-- What is kept of an item, then the part of it that our own deliveries, their crafts and the plan's resales keep.
function ns.KeptAside(id, paying)
  local n, other = needed("i" .. id, nil, paying)
  local crafts = craftParts(true)
  local materials = crafts[1] and P.Needs(crafts)
  local kept = n + (materials and materials[id] and materials[id].qty or 0) + claimed("i" .. id)
  return kept, kept - other
end

function D.Fetch(have, stock)
  local out, seen = {}, {}
  if not canSupply() then return out end
  local materials, order = P.Needs(D.CraftParts())
  local function fetch(id)
    if seen[id] then return end
    local material = materials[id]
    local qty = math.min(demand(id) + (material and material.qty or 0) - supply(id, have(id)), stock(id))
    if qty > 0 then out[#out + 1] = { id = id, qty = qty } end
    seen[id] = true
  end
  for _, s in ipairs(D.List()) do
    local r = ns.Exchanges.Get(s.id)
    for _, cost in ipairs(r and D.Remaining(s) > 0 and r.takes and r.takes[s.alt] or {}) do
      local id = tonumber(cost.key:match("^i(%d+)$"))
      if id then fetch(id) end
    end
  end
  for _, n in ipairs(order) do fetch(n.id) end
  return out
end

function D.Shortages(have)
  local out = {}
  if not canSupply() then return out end
  local crafts = D.CraftParts()
  local materials = {}
  for _, s in ipairs(P.Shortages(crafts, function(id) return supply(id, have(id)) - demand(id) end)) do materials[s.id] = s end
  for id, b in pairs(ns.char.deliveryBuys or {}) do
    local s = materials[id]
    local qty = math.min(b.qty, s and s.qty or demand(id) - have(id))
    if qty > 0 then
      local seen = b.source == "ah" and ns.Sources.Price(id)
      local unit = b.source == "vendor" and ns.Sources.VendorPrice(id) or seen and seen.now
      if unit then
        local limit = math.min(b.unit * P.SLIPPAGE, s and s.limit or math.huge)
        out[#out + 1] = { id = id, qty = qty, unit = unit, limit = limit, source = b.source, delivery = qty }
      else
        return {}, "No price for " .. ns.Name(id)
      end
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

-- Store the remaining approval with the chain. An auction refusal can restore only its own order.
function D.Bought(id, qty, source)
  local b = (ns.char.deliveryBuys or {})[id]
  if not (b and b.source == source and qty > 0) then return end
  qty = math.min(qty, b.qty)
  b.qty = b.qty - qty
  return function() b.qty = b.qty + qty end
end

function D.Finish(s, copper)
  if ns.char.deliveryEnd or s.closed or s.done >= s.runs then return end
  local current
  for _, step in ipairs(D.List()) do if step == s then current = true break end end
  if not current then return end
  s.done, s.accepted, s.incompleteAtAccept = s.done + 1, nil, nil
  local r = ns.Exchanges.Get(s.id)
  if r and not r.by.vendor then
    ns.Log("delivered", { name = text(r), qty = 1, copper = copper and copper > 0 and copper or nil })
  end
  if not D.Active() then
    ended("done")
    if ns.char.deliveryOwner then C_Timer.After(0.5, ns.Core.RefreshLessons) end
  end
  D.SizeCrafts()
  ns.Settle()
end

local recovered = {} -- a completion flag already counted this turn-in; a new acceptance starts the next run
function D.Accepted(id)
  recovered[id] = nil
  if ns.char.deliveryEnd then return end
  for _, s in ipairs(D.List()) do
    if not s.closed and s.done < s.runs and D.Quest(s) == id then
      if not s.accepted then s.incompleteAtAccept = not C_QuestLog.IsQuestFlaggedCompleted(id) or nil end
      s.accepted = true
      return
    end
  end
end

function D.Removed(id)
  if ns.char.deliveryEnd then return end
  local list = D.List()
  for _, s in ipairs(list) do
    if s.accepted and not s.closed and s.done < s.runs and D.Quest(s) == id then
      local done = s.done
      C_Timer.After(ns.ANSWER, function()
        if D.List() ~= list or ns.char.deliveryEnd or s.closed or s.done ~= done then return end
        if s.incompleteAtAccept and C_QuestLog.IsQuestFlaggedCompleted(id) then
          recovered[id] = true
          return D.Finish(s)
        end
        if C_QuestLog.IsOnQuest(id) then return end
        s.accepted, s.closed = nil, "Delivery " .. s.id .. " was abandoned"
        ended("closed")
        ns.Say(s.closed)
        ns.Refresh()
      end)
      return
    end
  end
end

function D.TurnedIn(id, _, copper)
  if recovered[id] then return end
  for _, s in ipairs(D.List()) do
    if not s.closed and s.done < s.runs and D.Quest(s) == id then return D.Finish(s, copper) end
    if D.Remaining(s) > 0 then return end
  end
end

function D.Refuse(s, reason)
  if D.Next() ~= s then return end
  s.refused = reason
  ns.Refresh()
end

function D.Scanned()
  if ns.char.deliveryEnd then return end
  for _, s in ipairs(D.List()) do
    if s.resale and s.refused then
      ended("closed")
      return
    end
    s.refused = nil
  end
end
