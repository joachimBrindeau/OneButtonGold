-- Checks the plan against live Auction House prices.
local _, ns = ...
local A = ns.Auction

local failed -- a check took something off the plan since it was made, or since we came here
local replan -- all is checked and something failed: plan again with what we found
local checked = {} -- plan lines and materials whose price was checked before the first purchase
local silent = {} -- when we gave up waiting for the prices of a material, by ID: products that need one wait, the others go on

-- The plan changed.
function A.Reset()
  checked, silent, A.checkingSince, failed, replan = {}, {}, nil, nil, nil
  A.DropQuote()
end

-- Without an ID, keep plan order. A requested ID returns only its shortage.
function A.Shortages(id)
  local out = {}
  for _, s in ipairs(ns.Shortages()) do
    if s.source == "ah" and (not id or s.id == id) then out[#out + 1] = s end
  end
  if id then return out[1] end
  return out
end

local function uses(l, id)
  for _, i in ipairs(l.kind == "craft" and l.left > 0 and l.inputs or {}) do if i.id == id then return true end end
end

-- The lines that need nothing without prices, and what to buy for them. All of them when no price is missing.
local function buyable()
  local short, without, more = A.Shortages(), {}, false
  for _, s in ipairs(short) do if silent[s.id] then without[s.id], more = true, true end end
  if not more then return short, ns.Lines() end
  local function waits(l)
    for id in pairs(without) do if uses(l, id) then return true end end
  end
  while more do -- a part that waits makes what needs it wait too
    more = false
    for _, l in ipairs(ns.Lines()) do if l.part and not without[l.output] and waits(l) then without[l.output], more = true, true end end
  end
  local lines, qty, out = {}, {}, {}
  for _, l in ipairs(ns.Lines()) do if not waits(l) then lines[#lines + 1] = l end end
  ns.Planner.Parts(lines, ns.Incoming)
  for _, s in ipairs(ns.Planner.Shortages(lines, ns.Incoming)) do qty[s.id] = s.qty end
  ns.Planner.Parts(ns.Lines(), ns.Incoming) -- as they were
  for _, s in ipairs(short) do -- at the limit of the whole plan
    if qty[s.id] then s.qty = math.min(s.qty, qty[s.id]) out[#out + 1] = s end
  end
  return out, lines
end

-- The first purchase ends the checks, but not for products that wait: nothing is paid for those yet. id: what is bought.
function A.Paying(id)
  local first, going = not ns.char.plan.bought, {}
  if not silent[id] then for _, l in ipairs(select(2, buyable())) do going[l] = true end end
  for _, l in ipairs(ns.Lines()) do
    if silent[id] or going[l] then
      if uses(l, id) then ns.Planner.Late(l, nil) end
    elseif first then ns.Planner.Late(l, true) end
  end
end

-- The materials to check before buying. After the first purchase, only those that no paid product needs.
local function unchecked()
  local out = {}
  for _, s in ipairs((buyable())) do
    local paid = false
    for _, l in ipairs(ns.char.plan.bought and ns.Lines() or {}) do paid = paid or not l.late and uses(l, s.id) end
    if not checked[s.id] and not paid then out[#out + 1] = s end
  end
  return out
end

-- What the listings offer of a material: quantity, total price, and our unit limit. gold: the most to spend, if any.
local function offer(s, gold)
  if not A.live.commodity then return 0 end
  local limit, qty, total = ns.BuyLimit(s), 0, 0
  for _, tier in ipairs(A.live.tiers) do
    if tier.price > limit or qty >= s.qty then break end
    local take = math.min(tier.qty, s.qty - qty, math.floor(((gold or math.huge) - total) / tier.price))
    qty, total = qty + take, total + take * tier.price
  end
  return qty, total, limit
end

-- Plan only what we can make with this many more of a material.
local function shrink(s, qty)
  ns.db.single[s.id] = not A.live.commodity or nil
  ns.Changed(s.id, A.live.commodity and ("%d of %d at %s or less"):format(qty, s.qty, ns.Money(ns.BuyLimit(s))) or "Not sold in bulk")
  local _, lines = buyable()
  ns.Planner.Shrink(lines, s.id, ns.Incoming(s.id) + qty, ns.Incoming)
  ns.Sources.live[s.id], failed = { supply = qty }, true
end

local function uncheckedProduct(line)
  return not ns.char.plan.bought and line.kind == "craft" and not line.part and line.left > 0 and not checked[line]
end

-- What the checks below will ask for, in their order, for A.Ahead.
function A.ChecksSoon()
  local ids = {}
  for _, l in ipairs(ns.Lines()) do if uncheckedProduct(l) then ids[#ids + 1] = l.output end end
  local short = unchecked()
  for i = #short, 1, -1 do ids[#ids + 1] = short[i].id end
  return ids
end

-- How far the checks below are. Everything checked, and what still has to be.
local function progress(id, about)
  local done, total = 0, 0
  for _ in pairs(checked) do done = done + 1 end
  for _, l in ipairs(ns.Lines()) do if uncheckedProduct(l) then total = total + 1 end end
  return A.CheckingStep("ah", id, about, (" (%d of %d)"):format(done + 1, done + total + #unchecked()))
end

-- Before the first purchase: does each product still sell for enough, and can we get all its materials?
-- Not after it: giving up then would strand what is already paid for. Only products that waited are not paid. Nil when all is checked.
local function checkStep()
  local P, plan = ns.Planner, ns.char.plan
  if not plan.expected then P.Total(plan) plan.expected = plan.profit end -- before a check takes something off
  for _, l in ipairs(ns.Lines()) do
    if uncheckedProduct(l) then
      local ready = A.Lookup("ah", l.output)
      if not A.Settled(ready) then return progress(l.output, "Does it still sell for enough?") end
      checked[l] = true
      local price, cheapest = A.MatchPrice(l, l.left * l.yield, ready and A.live.tiers or {})
      if not ready then
        ns.Say("I could not check the price of " .. ns.Name(l.output) .. ", so I trust the last scan.")
      elseif not price or not P.Covers(P.Net(price), l.unitCost, l.spend / (l.runs * l.yield)) then
        ns.Drop(l, "Sells too low")
        ns.Sources.live[l.output], failed = { price = price or cheapest }, true
      else
        P.Reprice(l, math.min(l.price, price)) -- sells for less: its materials may cost less too
      end
    end
  end
  local short = unchecked()
  local s = short[#short] -- the first one last: we buy it next, from the same listings
  if s then
    local ready = A.Lookup("ah", s.id)
    if not A.Settled(ready) then return progress(s.id, "Are enough on sale at a good price?") end
    if ready then
      checked[s.id] = true
      local qty = offer(s)
      if qty < s.qty then shrink(s, qty) end
    else silent[s.id] = time() end
    return checkStep()
  end
  if ns.char.plan.bought or failed and ns.Core.GoesOn() then failed = nil return end -- goes on with what is left of it
  P.Total(plan)
  -- Little was lost: buying now beats planning again.
  if failed and plan.profit > 0 and plan.profit >= plan.expected * P.FILLED then failed = nil return end
  -- Plans again with what we found, by itself within a second. When no plan can be made, we go on with what is left of this one.
  replan = failed and function() failed, replan = nil, nil ns.Core.NewPlan() end or nil
  return replan and ns.Step("plan", "Make a new plan", replan, "Prices or stock changed. Uses your gold for what pays now") or nil
end
-- Planning spends nothing, so it needs no click. Not once materials are paid, such as by hand meanwhile.
function A.Replan() if replan and not ns.Core.InUse() then replan() end end

-- The material without prices that we asked for longest ago.
local function silentOne()
  local first
  for _, s in ipairs(A.Shortages()) do
    if silent[s.id] and (not first or silent[s.id] < silent[first]) then first = s.id end
  end
  return first
end
function A.NoPricesStep()
  local id = silentOne()
  return id and ns.Step("ah", "No complete prices for " .. ns.Name(id) .. " yet", nil, "Still asking. Skip what needs it, or come back later")
end
-- Nothing else to buy: ask for those again, one after the other. Nil meanwhile, as there may be other things to do.
local function askAgain()
  local id = silentOne()
  if not id then return end
  local ready = A.Lookup("ah", id)
  if not A.Settled(ready) then return end
  if not ready then silent[id] = time() return end
  silent[id] = nil
  for k in pairs(checked) do if type(k) == "number" then checked[k] = nil end end -- its product needs more of the others too
  return A.BuyStep()
end

function A.BuyStep()
  if not buyable()[1] and not failed then return askAgain() end
  local checking = checkStep()
  if checking then return checking end
  local s = buyable()[1] -- the check may have shrunk the plan
  if not s then return askAgain() end
  local ready = A.Lookup("ah", s.id)
  if not A.Settled(ready) then return A.CheckingStep("ah", s.id, "Looking up its price again before you buy") end
  if not ready then silent[s.id] = time() return A.BuyStep() end
  local qty, total, limit = offer(s)
  if qty ~= 0 then
    local part, cost = offer(s, GetMoney()) -- as at a vendor: what the gold allows
    if part > 0 then qty, total = part, cost end
    return A.OrderStep(s.id, qty, total, limit)
  end
  shrink(s, qty)
  return A.BuyStep()
end
