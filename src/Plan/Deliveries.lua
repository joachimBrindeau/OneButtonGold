-- Goods committed to deliveries, separate from goods waiting to be sold.
local _, ns = ...
local D = {}
local P = ns.Planner
ns.Deliveries = D

function D.List() return ns.char.deliveries end

function D.Quest(s) return tonumber(s.id:match("^q(%d+)$")) end

function D.Remaining(s)
  if s.closed or ns.char.deliveryEnd then return 0 end
  local r = ns.Exchanges.Get(s.id)
  if r and r.by.quest and ns.Exchanges.Ready() then
    if r.limits and r.limits.once and s.done > 0 then return 0 end
    return math.min(s.runs - s.done, ns.Exchanges.Left(r))
  end
  return s.runs - s.done
end

local function ended(outcome)
  ns.char.deliveryEnd, ns.char.deliveryBuys, ns.char.deliveryAt, ns.char.deliveryCrafts = outcome, nil, nil, nil
end

local function close(s, why)
  s.closed = "Delivery " .. s.id .. " " .. why
  ended("closed")
  ns.Say(s.closed)
end

local function validate()
  local list = D.List()
  if not list[1] or not ns.Exchanges.Ready() then return end
  for _, s in ipairs(list) do
    if D.Remaining(s) > 0 then
      local r = ns.Exchanges.Get(s.id)
      if not r then return close(s, "is no longer known") end
      if not ns.Sources.SameCosts(ns.Sources.CostList(s.kept), r.takes and r.takes[s.alt]) then return close(s, "changed") end
    end
  end
end
ns.On("PLAYER_LOGIN", function() ns.Exchanges.OnChange(validate) end)

function D.Set(chain, owner)
  local out = {}
  for _, s in ipairs(chain.steps) do
    local r, kept = ns.Exchanges.Get(s.id), {}
    for _, cost in ipairs(r and r.takes and r.takes[s.alt] or {}) do
      kept[cost.key] = cost.qty and (kept[cost.key] or 0) + cost.qty
    end
    if s.resale then kept = s.resale end
    local quest = r and r.by.quest
    local onQuest = quest and C_QuestLog.IsOnQuest(quest)
    out[#out + 1] = { id = s.id, alt = s.alt, runs = s.runs, done = 0, kept = kept, resale = s.resale,
      gain = owner and owner.round and (s.gain or 0),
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
  if #out > 0 then ns.Core.HavePlan() end
  return true
end

function D.Choose(way, line)
  if D.Active() or ns.Settling() then return end
  if line then
    if not ns.Exchanges.Ready() or not ns.Exchanges.Get(way.exchange) then return end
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

-- The round of paying quests from the Auction House and back that brings the most at this wage, as a chain for D.Set.
-- Chosen by the straight line, as the route planner is too slow to ask for every pair. Its own times then decide.
-- jobs: from X.Jobs, the same for every wage and budget of one plan.
function D.Round(jobs, earn, have, wage, budget)
  local town, T = ns.Nearest("Auctioneer"), ns.Time
  if D.Active() or not town or not ns.Exchanges.Ready() then return end
  local known = {}
  local function far(a, b)
    known[a] = known[a] or {}
    known[a][b] = known[a][b] or T.Rough(a, b)
    return known[a][b]
  end
  local round = P.Round(jobs, { start = town, finish = town, wage = wage, far = far, pause = ns.Pause }, budget)
  if not round then return end
  local costs, byKey, from, gain, seconds, cost = {}, {}, town, 0, 0, 0
  for _, job in ipairs(round) do
    gain, cost, seconds, from = gain + job.gain, cost + job.cost, seconds + job.seconds + T.Way(from, job.place), job.place
    for _, c in ipairs(job.takes) do
      if not byKey[c.key] then byKey[c.key] = { key = c.key, qty = 0 } costs[#costs + 1] = byKey[c.key] end
      byKey[c.key].qty = byKey[c.key].qty + c.qty
    end
  end
  -- Priced again as one: together they may need more than is listed.
  local way = P.PriceWay({ cost = 0, buy = true, costs = costs }, have, earn)
  if not way or P.WayGold(way) > budget then return end
  gain, cost, seconds = gain - math.max(0, P.WayGold(way) - cost), P.WayGold(way), seconds + T.Way(from, town)
  if gain / seconds <= wage then return end
  local chain = way.chain or { steps = {}, buys = {} }
  local steps = { unpack(chain.steps) }
  for _, job in ipairs(round) do steps[#steps + 1] = { id = job.id, alt = 1, runs = 1, gain = job.gain } end
  return { steps = steps, buys = chain.buys, makes = chain.makes, gain = gain, cost = cost, seconds = seconds }
end
-- Keep completed quests in the forecast, since the plan time includes them. Leave shared costs charged to the round.
function D.RoundGain()
  local gain = (ns.char.deliveryOwner or {}).round
  if not gain then return 0 end
  for _, s in ipairs(D.List()) do
    if s.done < s.runs and (s.closed or ns.char.deliveryEnd) then
      if not s.gain then return 0 end -- older rounds saved only a total, not what the dropped step would earn
      gain = gain - s.gain
    end
  end
  return math.max(0, gain)
end

-- A round goes on without the quests that need this item. Nil for another chain.
local function drop(test, why)
  if not (ns.char.deliveryOwner or {}).round then return end
  for _, s in ipairs(D.List()) do if D.Remaining(s) > 0 and test(s) then s.closed = why end end
  if not D.Next() then ended("done") end
  ns.Refresh()
  return true
end
function D.Without(id, why) return drop(function(s) return s.kept[P.ItemKey(id)] end, why) end

-- True when the chain was chosen for this line of the plan, or this way to a recipe. A bag has neither.
local function owns(o)
  local owner = ns.char.deliveryOwner
  if not owner then return false end
  if owner.line then return o.key == owner.line end
  return owner.recipe ~= nil and owner.recipe == o.recipe and owner.stop == o.stop
end
-- The one of these that it was chosen for and that still needs it: goods to post can have the key of a resale.
local function owned(list)
  for _, o in ipairs(list) do
    if owns(o) and not o.farm and (not o.key or o.exchange and o.left > 0) then return o end
  end
end

-- The new plan is installed. Lessons can be checked once their fresh list is available.
function D.Adopted(ways)
  local owner = ns.char.deliveryOwner
  if not owner then return end
  if owner.round then -- once begun it stays until it ends, whatever is planned
    if ns.char.deliveryEnd then ns.char.deliveryOwner = nil end
    return
  end
  local among = owner.line and ns.Lines() or ways
  if not among or owned(among) then return end
  if not ns.char.deliveryEnd then ended("skipped") end
  ns.char.deliveryOwner = nil
end

function D.SkipItem()
  local owner = ns.char.deliveryOwner
  if not owner or ns.char.deliveryEnd then return end
  if owner.round then return { pass = "round" } end
  if not owner.line then return { learn = owned(ns.Worthwhile.All()) or owner } end
  local line = owned(ns.Lines())
  return line and { line = line }
end

local skipped = {}
function D.OnSkip(fn) skipped[#skipped + 1] = fn end

function D.Skip(item)
  for _, fn in ipairs(skipped) do fn(item) end
  local l = item.learn
  local round = item.pass == "round" and (ns.char.deliveryOwner or {}).round
  if round or item.line and owns(item.line) or l and owns(l) then
    ended("skipped")
    if l then ns.Sources.Close(l, "Skipped") end
  end
end

function D.Earned(way)
  return owns(way) and ns.char.deliveryEnd == "done"
end

function D.Active()
  return D.Next() ~= nil
end

-- Something was bought, made, accepted or handed in for it.
function D.Began() if ns.char.deliveryOwner then ns.char.deliveryOwner.begun = true end end
-- Work in progress. A round, and the resale of a plan once its step shows, are only chosen: until work begins, a new plan may drop them.
function D.Begun()
  local owner = ns.char.deliveryOwner
  return D.Active() and not (owner and (owner.line or owner.round) and not owner.begun)
end

-- A new plan chooses the round again, as there can be more gold for it by now.
function D.Reopen()
  if D.Active() and not D.Begun() and ns.char.deliveryOwner.round then
    ended("skipped")
    ns.char.deliveryOwner = nil
  end
end

function D.HoldsPlan()
  local s, at = D.Next(), ns.char.deliveryAt
  return s and D.Begun() and not s.refused and ns.Recent(at, ns.Sources.OLD) or false
end

function D.Ready()
  return D.Active() and ns.Exchanges.Ready()
end

function D.Next()
  for _, s in ipairs(D.List()) do
    if D.Remaining(s) > 0 then return s, ns.Exchanges.Get(s.id) end
  end
end

local function text(r, costs)
  local gold, other = ns.Sources.SplitCosts(costs)
  if not gold then table.insert(other, 1, { key = "g" }) gold = 0 end -- said as unknown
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

-- The steps to do and the goods kept aside. Then what the chain buys from a vendor for more than gold, which the window lists under Buy.
function D.Rows()
  local out, buys, planned, kept = {}, {}, {}, {}
  for _, line in ipairs(D.CraftParts()) do
    if line.left > 0 then
      out[#out + 1] = { name = "Craft " .. ns.Name(line.output), qty = line.left * line.yield }
    end
  end
  for _, s in ipairs(D.List()) do
    local r, n = ns.Exchanges.Get(s.id), D.Remaining(s)
    if r and n > 0 then
      planned[r.id] = true
      local near = r.place and ns.Nearest(r.place)
      if r.by.vendor then
        local costs = {}
        for i, c in ipairs(r.takes and r.takes[s.alt] or {}) do costs[i] = { key = c.key, qty = c.qty and c.qty * n } end
        local _, cost = text(r, costs)
        buys[#buys + 1] = { id = r.by.item, qty = n, source = "vendor", seller = near and near.name, note = s.refused or cost,
          gold = ns.Sources.SplitCosts(costs), line = s.resale and (D.SkipItem() or {}).line or nil }
      else
        local name, cost = text(r, r.takes and r.takes[s.alt])
        out[#out + 1] = { name = name .. (near and " at " .. near.name or ""), qty = n, note = s.refused or cost }
      end
    end
  end
  ns.Exchanges.Each(function(r)
    if not accepted(r, planned) then return end
    local costs, seen = {}, {}
    for _, takes in ipairs(r.takes) do
      for _, cost in ipairs(takes) do
        local key = cost.key
        if ns.Planner.ItemOf(key) and not seen[key] then
          seen[key] = true
          local qty = questReserve(r, key)
          if qty > 0 then costs[#costs + 1] = { key = key, qty = qty } end
        end
      end
    end
    if not costs[1] then return end
    P.SortBy(costs, "key")
    local name, cost = text(r, costs)
    kept[#kept + 1] = { name = name, note = "Kept aside: " .. cost, key = r.id }
  end)
  table.sort(kept, function(a, b) return a.name < b.name or a.name == b.name and a.key < b.key end)
  for _, row in ipairs(kept) do out[#out + 1] = row end
  return out, buys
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
      if buying and total > 0 and r and r.by.starter and key == P.ItemKey(r.by.starter) and C_QuestLog.IsOnQuest(r.by.quest) then total = total - 1 end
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
  return s and not s.refused and ns.Exchanges.Ready()
end

local function demand(id) return needed(P.ItemKey(id), true) end

local function supply(id, qty)
  local _, other = needed(P.ItemKey(id))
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
  local n, other = needed(P.ItemKey(id), nil, paying)
  local crafts = craftParts(true)
  local materials = crafts[1] and P.Needs(crafts)
  local kept = n + (materials and materials[id] and materials[id].qty or 0) + claimed(P.ItemKey(id))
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
      local id = P.ItemOf(cost.key)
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
  return P.SortBy(out, "id")
end

-- Store the remaining approval with the chain. An auction refusal can restore only its own order.
function D.Bought(id, qty, source)
  local b = (ns.char.deliveryBuys or {})[id]
  if not (b and b.source == source and qty > 0) then return end
  D.Began()
  qty = math.min(qty, b.qty)
  b.qty = b.qty - qty
  return function() b.qty = b.qty + qty end
end

function D.Finish(s, copper)
  if ns.char.deliveryEnd or s.closed or s.done >= s.runs then return end
  local current
  for _, step in ipairs(D.List()) do if step == s then current = true break end end
  if not current then return end
  D.Began()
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

-- The first step that still waits for this quest. Then whether it is its turn: nothing before it is left to do.
local function awaiting(id)
  local turn = true
  for _, s in ipairs(D.List()) do
    if not s.closed and s.done < s.runs and D.Quest(s) == id then return s, turn end
    turn = turn and D.Remaining(s) <= 0
  end
end

local recovered = {} -- a completion flag already counted this turn-in; a new acceptance starts the next run
function D.Accepted(id)
  recovered[id] = nil
  if ns.char.deliveryEnd then return end
  local s = awaiting(id)
  if not s then return end
  if not s.accepted then s.incompleteAtAccept = not C_QuestLog.IsQuestFlaggedCompleted(id) or nil end
  s.accepted = true
  D.Began()
end

function D.Removed(id)
  if ns.char.deliveryEnd then return end
  local list, s = D.List(), awaiting(id)
  if not (s and s.accepted) then return end
  local done = s.done
  C_Timer.After(ns.ANSWER, function()
    if D.List() ~= list or ns.char.deliveryEnd or s.closed or s.done ~= done then return end
    if s.incompleteAtAccept and C_QuestLog.IsQuestFlaggedCompleted(id) then
      recovered[id] = true
      return D.Finish(s)
    end
    if C_QuestLog.IsOnQuest(id) then return end
    s.accepted = nil
    close(s, "was abandoned")
    ns.Refresh()
  end)
end

function D.TurnedIn(id, _, copper)
  if recovered[id] then return end
  local s, turn = awaiting(id)
  if s and turn then D.Finish(s, copper) end
end

function D.Refuse(s, reason)
  if D.Next() ~= s or drop(function(step) return step == s end, reason) then return end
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
