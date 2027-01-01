-- Checks the plan against live Auction House prices.
local _, ns = ...
local A = ns.Auction

local failed -- a check took something off the plan since it was made, or since we came here
local replan -- all is checked and something failed: plan again with what we found
local checked = {} -- plan lines and materials whose price was checked before the first purchase
-- When we gave up waiting for a price, by ID for a material and by line for a product: products without all prices wait, the others go on.
local silent = {}

-- The plan changed.
function A.Reset()
  checked, silent, failed, replan = {}, {}, nil, nil
  A.DropQuote()
  A.ResetPriceWait(true)
end

-- List buyable shortages in plan order. A lookup by ID also sees held shortages for receipt accounting.
function A.Shortages(id)
  local out = {}
  for _, s in ipairs(ns.Shortages()) do
    if s.source == "ah" then
      if id == s.id then return s end
      if not id and ns.CanBuy(s) then out[#out + 1] = s end
    end
  end
  if not id then return out end
end

local function uses(l, ids)
  for _, i in ipairs(ns.Planner.Inputs(l)) do if ids[i.id] then return true end end
end

-- Waiting for or paying for a material also affects the parts made from it.
local function related(lines, ids)
  local more = true
  while more do
    more = false
    for _, l in ipairs(lines) do
      if l.part and not ids[l.output] and uses(l, ids) then ids[l.output], more = true, true end
    end
  end
  return ids
end

-- The lines that wait for no price, and what to buy for them. All of them when no price is missing.
local function buyable()
  local short, without = A.Shortages(), {}
  for _, s in ipairs(short) do without[s.id] = silent[s.id] end
  related(ns.Lines(), without)
  local lines, waiting = {}, {}
  for _, l in ipairs(ns.Lines()) do table.insert((silent[l] or uses(l, without)) and waiting or lines, l) end
  if not waiting[1] and not next(without) then return short, ns.Lines() end
  -- A part that only waiting lines use waits with them. From the end: a part comes before what needs it.
  for n = #lines, 1, -1 do
    local function needed(list) for _, l in ipairs(list) do if uses(l, { [lines[n].output] = true }) then return true end end end
    if lines[n].part and needed(waiting) and not needed(lines) then table.insert(waiting, table.remove(lines, n)) end
  end
  local qty, out = {}, {}
  ns.Planner.Parts(lines, ns.Incoming)
  for _, s in ipairs(ns.Planner.Shortages(lines, ns.Incoming)) do qty[s.id] = s.qty end
  ns.Planner.Parts(ns.Lines(), ns.Incoming) -- as they were
  for _, s in ipairs(short) do -- at the limit of the whole plan
    local available = not silent[s.id] and (qty[s.id] or 0) + (s.delivery or 0)
    if available and available > 0 then s.qty = math.min(s.qty, available) out[#out + 1] = s end
  end
  return out, lines
end

-- The first purchase ends the checks, but not for products that wait: nothing is paid for those yet. id: what is bought.
-- When only waiting products use it, the player bought it by hand, and those are paid.
function A.Paying(id)
  local first, going, used = not ns.char.plan.bought, {}, false
  local _, lines = buyable()
  for _, l in ipairs(lines) do going[l], used = true, used or uses(l, { [id] = true }) end
  local paid = related(used and lines or ns.Lines(), { [id] = true })
  for _, l in ipairs(ns.Lines()) do
    if (going[l] or not used) and uses(l, paid) then
      ns.Planner.Late(l, nil)
      silent[l] = nil
    elseif first and not going[l] then
      ns.Planner.Late(l, true)
      checked[l] = nil -- its sale was checked before it had to wait
    end
  end
end

-- The materials to check before buying. After the first purchase, only those that no paid product needs.
local function unchecked()
  local out = {}
  for _, s in ipairs((buyable())) do
    local paid, id = false, { [s.id] = true }
    for _, l in ipairs(ns.char.plan.bought and ns.Lines() or {}) do paid = paid or not l.late and uses(l, id) end
    if not checked[s.id] and not paid then out[#out + 1] = s end
  end
  return out
end

-- What the listings offer of a material: quantity, total price, our unit limit, and what stops the next one: "gold" or "cap".
-- affordable: how many more the order can take, as ns.Core.Affordable tells. Without it, the order is not paid yet, only checked.
local function offer(s, tiers, commodity, affordable)
  if not (commodity or s.delivery) then return 0 end -- one by one only for a delivery, which needs few
  local limit, qty, total, short = ns.BuyLimit(s), 0, 0, nil
  for _, tier in ipairs(tiers) do
    if tier.price > limit or qty >= s.qty then break end
    local take = math.min(tier.qty, s.qty - qty)
    if affordable then take, short = affordable(s.id, take, tier.price, qty, total) end
    qty, total = qty + take, total + take * tier.price
    if short then break end
  end
  return qty, total, limit, short
end

-- Plan only what we can make with this many more of a material.
local function shrink(s, qty, commodity)
  ns.db.single[s.id] = not commodity or nil
  ns.Changed(s.id, commodity and ("%s at %s or less"):format(ns.Of(qty, s.qty), ns.Money(ns.BuyLimit(s))) or "Not sold in bulk")
  local _, lines = buyable()
  ns.Planner.Shrink(lines, s.id, ns.Incoming(s.id) + math.max(0, qty - (s.delivery or 0)), ns.Incoming)
  ns.Sources.live[s.id], failed = { supply = qty }, true
end

local function uncheckedProducts()
  local bought, out = ns.char.plan.bought, {}
  local lines = bought and select(2, buyable()) or ns.Lines()
  for _, l in ipairs(lines) do
    if (not bought or l.late) and l.recipe and l.output and not l.part and l.left > 0 and not (checked[l] or silent[l]) then out[#out + 1] = l end
  end
  return out
end

-- What the checks below will ask for, in their order, for A.Ahead.
function A.ChecksSoon()
  local ids = {}
  for _, l in ipairs(uncheckedProducts()) do ids[#ids + 1] = l.output end
  local short = unchecked()
  for i = #short, 1, -1 do ids[#ids + 1] = short[i].id end
  return ids
end

-- How far the checks below are. Everything checked, and what still has to be.
local function progress(id, about)
  local done = 0
  for _ in pairs(checked) do done = done + 1 end
  return A.CheckingStep("ah", id, about, done + 1, done + #uncheckedProducts() + #unchecked())
end

-- Before the first purchase: does each product still sell for enough, and can we get all its materials?
-- Not after it: giving up then would strand what is already paid for. Only products that waited are not paid. Nil when all is checked.
local function checkStep()
  local P, plan = ns.Planner, ns.char.plan
  if not plan.expected then P.Total(plan) plan.expected = plan.profit end -- before a check takes something off
  for _, l in ipairs(uncheckedProducts()) do
    local tiers = A.Lookup("ah", l.output)
    if not A.Settled(tiers) then return progress(l.output, "Does it still sell for enough?") end
    if tiers then
      checked[l] = true
      local price, cheapest = A.MatchPrice(l, l.left * l.yield, tiers)
      if not price or not P.Covers(P.Net(price) + (l.loss or 0), l.unitCost, l.spend / (l.runs * l.yield)) then
        ns.Drop(l, "Sells too low")
        ns.Sources.live[l.output], failed = { price = price or cheapest }, true
      else
        P.Reprice(l, math.min(l.price, price)) -- sells for less: its materials may cost less too
      end
    else silent[l] = time() end
  end
  local short = unchecked()
  local s = short[#short] -- the first one last: we buy it next, from the same listings
  if s then
    local tiers, commodity = A.Lookup("ah", s.id)
    if not A.Settled(tiers) then return progress(s.id, "Are enough on sale at a good price?") end
    if tiers then
      checked[s.id] = true
      local qty = offer(s, tiers, commodity)
      if qty < s.qty then shrink(s, qty, commodity) end
    else silent[s.id] = time() end
    return checkStep()
  end
  P.Total(plan)
  -- Goes on with what is left of it, also when little was lost: buying now beats planning again.
  if not failed or plan.bought or ns.Core.GoesOn() or plan.profit > 0 and plan.profit >= plan.expected * P.FILLED then
    failed, replan = nil, nil
    return
  end
  -- Plans again with what we found, by itself within a second. When no plan can be made, we go on with what is left of this one.
  replan = function() failed, replan = nil, nil ns.Core.NewPlan() end
  A.Look()
  return ns.Step("plan", "Make a new plan", replan, "Prices or stock changed. Uses your gold for what pays now")
end
-- Planning spends nothing, so it needs no click. Not once materials are paid, such as by hand meanwhile.
function A.Replan() if replan and not ns.Core.InUse() then replan() end end

-- What we asked for longest ago of all that has no price: its key in silent, and its item.
local function silentOne()
  local first, item
  local function look(key, id) if silent[key] and (not first or silent[key] < silent[first]) then first, item = key, id end end
  for _, s in ipairs(A.Shortages()) do look(s.id, s.id) end
  for _, l in ipairs(ns.Lines()) do if l.left > 0 then look(l, l.output) end end
  return first, item
end
function A.NoPricesStep()
  local key, id = silentOne()
  local goods = not key and A.SilentPost()
  if goods then
    return ns.Step("ah", "No complete prices for " .. ns.Name(goods.output) .. " yet", nil,
      "It is posted once its price is known. You can skip it or come back later.", { line = goods })
  end
  if not key then return end
  local product = key ~= id
  return ns.Step("ah", "No complete prices for " .. ns.Name(id) .. " yet", nil,
    product and "Nothing is bought for it until its price is known. You can skip it or come back later."
      or "Products that need this item wait for its prices. You can skip them or come back later.",
    product and { line = key } or { goods = id })
end
-- Nothing else to buy: ask for those again, one after the other. Nil meanwhile, as there may be other things to do.
local function askAgain()
  local key, id = silentOne()
  if not key then return end
  local tiers = A.Lookup("ah", id)
  if not A.Settled(tiers) then return end
  if not tiers then silent[key] = time() return end
  silent[key] = nil
  for k in pairs(checked) do if type(k) == "number" then checked[k] = nil end end -- its product needs more of the others too
  for _, l in ipairs(ns.Lines()) do if l.late then checked[l] = nil end end
  return A.BuyStep()
end

function A.BuyStep()
  if not buyable()[1] and not failed then return askAgain() end
  local checking = checkStep()
  if checking then return checking end
  local s = buyable()[1] -- the check may have shrunk the plan
  if not s then return askAgain() end
  local tiers, commodity = A.Lookup("ah", s.id)
  if not A.Settled(tiers) then return A.CheckingStep("ah", s.id, "Looking up its price again before you buy") end
  if not tiers then silent[s.id] = time() return A.BuyStep() end
  local qty, total, limit = offer(s, tiers, commodity)
  if qty ~= 0 and not commodity then return A.BuyoutStep(s.id, tiers, limit) end
  if qty ~= 0 then
    if ns.Core.Short(s.id, qty, total) then
      local part, cost, _, short = offer(s, tiers, commodity, ns.Core.Affordable)
      if part == 0 and short == "cap" then return ns.Core.CapStep("ah", s.id) end
      if part > 0 then qty, total = part, cost end
    end
    return A.OrderStep(s.id, qty, total, limit)
  end
  shrink(s, qty, commodity)
  if s.delivery and not ns.Deliveries.Without(s.id, "Costs too much now") then
    return ns.Step("ah", "No goods within your limit for " .. ns.Name(s.id), nil, "Check again after the next scan")
  end
  return A.BuyStep()
end
