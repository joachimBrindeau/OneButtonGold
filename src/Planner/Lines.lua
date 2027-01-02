-- The lines of a plan. Only this file changes one: the rest of the addon tells it what happened.
local _, ns = ...
local P = ns.Planner

-- One recipe to make, or goods to resell. left: runs still to do. runs: those and the ones done. toPost: goods ready to sell.
-- unitCost: the most one of them cost us. held: what one would lose now, while it waits for a better price.
-- loss: how much less than that one may bring, for the skill it gives. Nil for none.
-- sale: how it sells. Without it the line is a part, a material we make ourselves: never posted.
-- o: a craft or resale, or a line to take over.
function P.NewLine(o, units, unitCost, sale)
  local inputs = {}
  for i, u in ipairs(units) do inputs[i] = { id = u.id, qty = u.qty, unit = u.unit, source = u.source, made = u.recipe and true } end
  sale = sale or {}
  return { key = o.key, output = o.output or P.Product(o), yield = o.yield or P.Yield(o), inputs = inputs, recipe = o.recipe, prof = o.prof, part = not sale.price or nil,
    left = 0, runs = 0, toPost = 0, unitCost = unitCost, spend = 0, profit = 0, exchange = o.exchange,
    price = sale.price, usual = sale.usual, days = sale.days, share = sale.share or 0, loss = sale.loss }
end

-- A saved part that makes goods for a delivery, not for the current sale plan.
function P.MarkDelivery(l) l.delivery = true end

-- Plans more runs. batch: what they cost and gain, nil for a part.
function P.Grow(l, n, batch)
  if batch then
    local loss = ((l.loss or 0) * l.runs + (batch.loss or 0) / l.yield) / (l.runs + n)
    l.loss = loss > 0 and loss or nil
    l.unitCost = (l.unitCost * l.runs + batch.cost / l.yield) / (l.runs + n)
    l.spend, l.profit = l.spend + batch.spend, l.profit + batch.profit
    l.share = (l.share * l.runs + (batch.share or l.share) * n) / (l.runs + n)
  end
  l.left, l.runs = l.left + n, l.runs + n
end

-- A plan that costs and gains nothing yet. lines: goods still to post, if any.
function P.NewPlan(lines) return { lines = lines or {}, spend = 0, profit = 0 } end

-- Notes which loss for a point to accept before this profession gives any: plan.needs, nil when there is none.
function P.NoteLoss(plan, prof, loss)
  plan.needs = plan.needs or {}
  plan.needs[prof] = loss
end

-- What a plan costs and gains: the sum of its lines.
function P.Total(plan)
  plan.spend, plan.profit = 0, 0
  for _, l in ipairs(plan.lines) do plan.spend, plan.profit = plan.spend + l.spend, plan.profit + l.profit end
end

-- Leaves this many runs of a line to do, with its part of the cost and the gain. Runs already done still count.
function P.Cut(l, left)
  local runs = l.part and left or l.runs - l.left + left
  local part = l.runs > 0 and runs / l.runs or 0
  l.left, l.runs, l.spend, l.profit = left, runs, l.spend * part, l.profit * part
end

-- Replaces the resale quote when its allocation changes but the plan's cost stays the same.
function P.Requote(l, way) l.exchange = way end

-- A product now sells for another price. A retired line promises nothing at any price.
function P.Reprice(l, price)
  local function each(at) return P.Profit(P.Net(at), l.unitCost, l.share, 0) end
  if l.share > 0 then l.profit = l.profit + (each(price) - each(l.price)) * l.yield * l.runs end
  l.price = price
end

-- What still needs this many of a part decides how often to make it.
function P.Need(l, qty) l.left = math.max(0, math.min(l.runs, math.ceil(qty / l.yield))) end

-- Goods may have cost more than planned. Never less: old and new ones look the same in the bags.
function P.Paid(l, unit) l.unitCost = math.max(l.unitCost, unit) end

-- Bought to resell. A new plan may craft them instead: then its runs stay.
function P.Bought(l, qty, unit)
  if not l.recipe then l.left = math.max(0, l.left - qty) end
  l.toPost, l.spare = l.toPost + qty, nil
  P.Paid(l, unit)
end

-- One craft is done. Parts are counted from the bags, see P.Parts. Returns true when it was the last one.
function P.Made(l, unit)
  P.Paid(l, unit)
  if l.part then
    l.runs = l.runs - 1
    l.left = math.min(l.left, l.runs) -- the next craft can come before the bags are counted again
  else l.left, l.toPost, l.spare = l.left - 1, l.toPost + (l.output and l.yield or 0), nil end
  return (l.part and l.runs or l.left) == 0
end

-- posted: some were, so a line without runs of its own is done rather than dropped.
function P.Posted(l, qty) l.toPost, l.posted = math.max(0, l.toPost - qty), qty > 0 or l.posted end
-- Goods came back. unknown: how many of them the plan did not count on. They replace goods still to buy, but no crafts:
-- their materials may be paid.
function P.Returned(l, qty, unknown)
  l.toPost, l.held, l.spare = l.toPost + qty, nil, l.spare and l.unitCost == 0 or nil -- what nobody paid for is looked at again
  if P.FromVendor(l) and unknown > 0 then P.Cut(l, math.max(0, l.left - unknown)) end
end
function P.Hold(l, loss) l.held = loss end
-- A new visit: look at the price again. owned: the player may have sold some by hand.
function P.Recheck(l, owned) l.toPost, l.held = math.min(l.toPost, owned), nil end

-- Only its goods stay, as no part of what the next plan costs and gains.
function P.Retire(l, toPost) l.left, l.toPost, l.spend, l.profit, l.share, l.posted = 0, toPost, 0, 0, 0, nil end
-- Left over by this plan, only to post. The next plan looks at them again, unless other goods join them.
function P.Spare(l) l.spare = true end
-- late: it waited for prices when the first purchase was made, so nothing is paid for it yet.
function P.Late(l, late) l.late = late end
-- Another line has the same goods: this one takes them over. None may sell for less than either line allows.
function P.Inherit(l, old)
  local least = math.max(P.Least(l), P.Least(old))
  l.toPost, l.unitCost = l.toPost + old.toPost, math.max(l.unitCost, old.unitCost)
  l.loss = l.unitCost > least and l.unitCost - least or nil
end
