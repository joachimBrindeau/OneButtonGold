-- Checks the plan against live Auction House prices.
local _, ns = ...
local A = ns.Auction

local failed -- a check took something off the plan since it was made, or since we came here
local replan -- all is checked and something failed: plan again with what we found
local checked = {} -- plan lines and materials whose price was checked before the first purchase

-- The plan changed.
function A.Reset()
  checked, A.checkingSince, failed, replan = {}, nil, nil, nil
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
  ns.Planner.Shrink(ns.Lines(), s.id, ns.Incoming(s.id) + qty, ns.Incoming)
  ns.Sources.live[s.id], failed = { supply = qty }, true
end

local function uncheckedProduct(line)
  return line.kind == "craft" and not line.part and line.left > 0 and not checked[line]
end

-- How far the checks below are. Everything checked, and what still has to be.
local function progress(id, about)
  local done, total = 0, 0
  for _ in pairs(checked) do done = done + 1 end
  for _, l in ipairs(ns.Lines()) do if uncheckedProduct(l) then total = total + 1 end end
  for _, s in ipairs(A.Shortages()) do if not checked[s.id] then total = total + 1 end end
  return A.CheckingStep("ah", id, about, (" (%d of %d)"):format(done + 1, done + total))
end

-- Before the first purchase: does each product still sell for enough, and can we get all its materials?
-- Not after it: giving up then would strand what is already paid for. Nil when all is checked.
local function checkStep()
  if ns.char.plan.bought then return end
  local P = ns.Planner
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
  local short = A.Shortages()
  for i = #short, 1, -1 do -- the first one last: we buy it next, from the same listings
    local s = short[i]
    if not checked[s.id] then
      if not A.Lookup("ah", s.id) then return progress(s.id, "Are enough on sale at a good price?") end
      checked[s.id] = true
      local qty = offer(s)
      if qty < s.qty then
        shrink(s, qty)
        return checkStep()
      end
    end
  end
  -- Plans again with what we found, by itself within a second. When no plan can be made, we go on with what is left of this one.
  replan = failed and function() failed, replan = nil, nil ns.Core.NewPlan() end or nil
  return replan and ns.Step("plan", "Make a new plan", replan, "Prices or stock changed. Uses your gold for what pays now") or nil
end
-- Planning spends nothing, so it needs no click. Not once materials are paid, such as by hand meanwhile.
function A.Replan() if replan and not ns.Core.InUse() then replan() end end

function A.BuyStep()
  if not A.Shortages()[1] and not failed then return end
  local checking = checkStep()
  if checking then return checking end
  local s = A.Shortages()[1] -- the check may have shrunk the plan
  if not s then return end
  if not A.Lookup("ah", s.id) then return A.CheckingStep("ah", s.id, "Looking up its price again before you buy") end
  local qty, total, limit = offer(s)
  if qty ~= 0 then
    local part, cost = offer(s, GetMoney()) -- as at a vendor: what the gold allows
    if part > 0 then qty, total = part, cost end
    return A.OrderStep(s.id, qty, total, limit)
  end
  shrink(s, qty)
  return A.BuyStep()
end
