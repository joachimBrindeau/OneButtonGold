-- What we paid for the goods we have.
local _, ns = ...

-- The most we paid for one of an item, while we have any: old and new ones look the same in the bags.
function ns.Pay(id, unit) ns.char.paid[id] = math.max(ns.char.paid[id] or 0, unit) end
-- That purchase failed: back to what we paid before it, unless something dearer came since.
function ns.Unpay(id, unit, before) if ns.char.paid[id] == unit then ns.char.paid[id] = before end end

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

-- True for a material that we paid for and still have, or wait for.
function ns.PaidFor(id) return ns.char.paid[id] ~= nil and ns.Incoming(id) > 0 end
