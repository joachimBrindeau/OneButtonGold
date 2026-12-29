-- Which of our goods the plan may use, after deliveries and posting.
local _, ns = ...

function ns.AfterDeliveries(id, count) return math.max(0, count - ns.KeptAside(id)) end
function ns.Loose(id) return math.max(0, ns.AfterDeliveries(id, ns.AtHand(id)) - ns.ToPost(id)) end
function ns.Free(id) return math.max(0, ns.AfterDeliveries(id, ns.Bags(id)) - ns.ToPost(id)) end

-- Reserve the bags first, then mail, then the bank.
function ns.ArrivingMail(id) return math.min(ns.Mailed(id), ns.AfterDeliveries(id, ns.Bags(id) + ns.Mailed(id))) end
function ns.Arriving(id) return ns.Free(id) + ns.ArrivingMail(id) end
function ns.PostingStock(id)
  local n, loc = ns.Postable(id)
  return ns.AfterDeliveries(id, n), loc
end

-- Goods to post that the player put in the bank, and what else is there: only that is material.
local function bankAfterDeliveries(id)
  return math.min(ns.Bank(id), ns.AfterDeliveries(id, ns.Owned(id)))
end
function ns.BankedGoods(id, toPost)
  if toPost <= 0 then return 0 end
  local bank = bankAfterDeliveries(id)
  if bank <= 0 then return 0 end
  return math.max(0, math.min(toPost - ns.PostingStock(id), bank))
end
function ns.BankedMaterials(id) return bankAfterDeliveries(id) - ns.BankedGoods(id, ns.ToPost(id)) end
function ns.Incoming(id, spare)
  local n = ns.Arriving(id) + ns.BankedMaterials(id)
  return spare and math.min(n + spare, ns.AfterDeliveries(id, ns.Owned(id))) or n
end
-- True for a material that we paid for and still have, or wait for.
function ns.PaidFor(id) return ns.char.paid[id] ~= nil and ns.Incoming(id) > 0 end
