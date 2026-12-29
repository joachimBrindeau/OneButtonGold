-- Which of our goods the plan may use as materials: not those that wait to be posted.
local _, ns = ...

-- What could be posted but does not wait for it: soulbound ones can be left over while the others are for sale.
function ns.Loose(id) return math.max(0, ns.AtHand(id) - ns.ToPost(id)) end
-- What crafting may use: goods waiting to be posted are not materials.
function ns.Free(id) return math.max(0, ns.Bags(id) - ns.ToPost(id)) end

-- Materials that need not be bought: in the bags, on their way by mail, or in the bank.
function ns.Arriving(id) return ns.Free(id) + ns.Mailed(id) end
-- Goods to post that the player put in the bank, and what else is there: only that is material.
function ns.BankedGoods(id, toPost)
  if toPost <= 0 then return 0 end
  local bank = ns.Bank(id)
  if bank <= 0 then return 0 end
  return math.max(0, math.min(toPost - ns.Postable(id), bank))
end
function ns.BankedMaterials(id) return ns.Bank(id) - ns.BankedGoods(id, ns.ToPost(id)) end
function ns.Incoming(id) return ns.Arriving(id) + ns.BankedMaterials(id) end
-- True for a material that we paid for and still have, or wait for.
function ns.PaidFor(id) return ns.char.paid[id] ~= nil and ns.Incoming(id) > 0 end
