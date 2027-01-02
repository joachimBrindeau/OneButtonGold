-- Which of our goods the plan may use, after deliveries and posting.
local _, ns = ...

-- The part of a stock count not held for a delivery.
function ns.AfterDeliveries(id, count, paying) return math.max(0, count - ns.KeptAside(id, paying)) end

function ns.PaymentStock(id, paying) return ns.AfterDeliveries(id, ns.Bags(id), paying) end

-- Direct item payments use unreserved bags. Other keys, including inputs to earn the price, use incoming stock.
function ns.PaymentView(way, incoming, claims, items)
  local direct = {}
  for _, cost in ipairs(way.costs or {}) do
    local id = ns.Planner.ItemOf(cost.key)
    if id then direct[cost.key] = id end
  end
  items = items or ns.PaymentStock
  local function have(key)
    local id = direct[key]
    if id then return items(id) end
    return incoming(key)
  end
  local view = next(direct) and have or incoming
  return claims and ns.Planner.BalancesLeft(view, claims) or view
end

-- Loose to sell or use, including goods not yet in the bags.
function ns.Loose(id) return math.max(0, ns.AfterDeliveries(id, ns.PlanAtHand(id)) - ns.ToPost(id)) end
-- In the bags and free for the plan's other work.
function ns.Free(id) return math.max(0, ns.AfterDeliveries(id, ns.PlanBags(id)) - ns.ToPost(id)) end

-- Mail not needed for deliveries after those in the bags, before bank stock.
function ns.ArrivingMail(id) return math.min(ns.Mailed(id), ns.AfterDeliveries(id, ns.PlanBags(id) + ns.Mailed(id))) end
-- Materials we can use now or after taking the mail.
function ns.Arriving(id) return ns.Free(id) + ns.ArrivingMail(id) end
-- Tradable bag stock not held back for deliveries, with its first stack location.
function ns.PostingStock(id)
  local n, loc = ns.PlanPostable(id)
  return ns.AfterDeliveries(id, n), loc
end
-- Where the goods of a line to post are: "bags", "bank" or "nowhere". Nil when a delivery keeps them.
function ns.PostingPlace(id)
  if ns.PostingStock(id) > 0 then return "bags" end
  return ns.PlanBank(id) > 0 and "bank" or ns.KeptAside(id) == 0 and "nowhere" or nil
end
-- What can be posted without waiting for mail.
function ns.PlanAtHand(id) return ns.PlanPostable(id) + ns.PlanBank(id) end
-- What a vendor may have of what is in the bags.
function ns.VendorStock(id)
  if ns.Core.Cleans() then return ns.AfterDeliveries(id, ns.PlanVendorable(id)) end
  return math.min(ns.PostingStock(id), ns.Loose(id))
end
local function owned(id) return ns.PlanBags(id) + ns.PlanBank(id) + ns.Mailed(id) end

-- Goods to post that the player put in the bank, and what else is there: only that is material.
local function bankAfterDeliveries(id)
  return math.min(ns.PlanBank(id), ns.AfterDeliveries(id, owned(id)))
end
function ns.BankedGoods(id, toPost)
  if toPost <= 0 then return 0 end
  local bank = bankAfterDeliveries(id)
  if bank <= 0 then return 0 end
  return math.max(0, math.min(toPost - ns.PostingStock(id), bank))
end
-- Banked materials after backing both deliveries and goods to post.
function ns.BankedMaterials(id) return bankAfterDeliveries(id) - ns.BankedGoods(id, ns.ToPost(id)) end
-- Materials we own, optionally including up to spare copies set aside for posting.
function ns.Incoming(id, spare)
  local n = ns.Arriving(id) + ns.BankedMaterials(id)
  return spare and math.min(n + spare, ns.AfterDeliveries(id, owned(id))) or n
end
-- True for a material that we paid for and still have, or wait for.
function ns.PaidFor(id) return ns.char.paid[id] ~= nil and ns.Incoming(id) > 0 end
