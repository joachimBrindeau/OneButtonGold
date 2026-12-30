-- What we paid for the goods we have.
local _, ns = ...

-- The most we paid for one of an item, while we have any: old and new ones look the same in the bags.
function ns.Pay(id, unit) ns.char.paid[id] = math.max(ns.char.paid[id] or 0, unit) end
-- That purchase failed: back to what we paid before it, unless something dearer came since.
function ns.Unpay(id, unit, before) if ns.char.paid[id] == unit then ns.char.paid[id] = before end end

-- Goods the player bought for himself, which no plan asked for: they are gold at work, but what they earn is not ours.
-- What we bought or made leaves first, so no more of his are left than we still have.
function ns.BoughtOwn(id, qty)
  ns.CountAtMost("own", id, ns.Owned(id)) -- before the new ones are counted
  ns.Count("own", id, qty)
end
-- This many just left the bags: how many of them were his.
function ns.TakeOwn(id, qty)
  local gone = math.min(qty, math.max(0, (ns.char.own[id] or 0) - ns.Owned(id)))
  ns.Count("own", id, -gone)
  return gone
end

-- Gold at work: what we paid for all we can still find, in the bags, the bank, the mail and our auctions.
-- The records of unsold goods know what auctions cost, also cancelled and expired ones: a new plan may forget what we paid.
-- They are found by name: old ones have no item ID.
function ns.AtWork()
  local total = 0
  for id, unit in pairs(ns.char.paid) do total = total + unit * ns.Owned(id) end
  local unsold = {}
  for _, where in ipairs({ "listed", "returning", "expired" }) do
    for id, qty in pairs(ns.char[where]) do unsold[id] = (unsold[id] or 0) + qty end
  end
  for id, qty in pairs(unsold) do
    local name = ns.Name(id)
    local p = ns.char.posted[name]
    if p then total = total + math.min(qty, p.qty) * p.cost / p.qty
    elseif name == ns.LOADING then total = total + qty * (ns.char.paid[id] or 0) end
  end
  return total
end

-- The added gold at work: buying dearer also raises the recorded cost of goods we already own.
function ns.PurchaseCost(id, qty, total)
  local paid = ns.char.paid[id] or 0
  local unit = total / qty
  return math.max(total, qty * paid) + math.max(0, unit - paid) * ns.Owned(id), math.max(unit, paid)
end
