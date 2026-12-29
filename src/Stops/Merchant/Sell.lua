-- Sells leftover goods to the merchant in front of us.
local _, ns = ...
local M = ns.Merchant

-- Stacks on their way out in this visit, by item: { at, stacks }. The next can be clicked before the first has left the bags.
-- stacks: by place, so that one the vendor refused counts once when it is clicked again: { bag, slot, qty, cost } each.
local selling = {}
-- Waits until sold goods leave the bags, and counts them then. cost: what one was paid, as a new plan may forget it meanwhile.
local function await(id, bag, slot, qty, unit)
  local sale = selling[id]
  local new = not (sale and next(sale.stacks) and ns.Awaiting(sale.at))
  if new then sale = { stacks = {} } selling[id] = sale end
  sale.at, sale.stacks[bag .. ":" .. slot] = time(), { bag = bag, slot = slot, qty = qty, cost = ns.char.paid[id] }
  if not new then return end
  ns.Watch(id, function(change)
    if not ns.Awaiting(sale.at) then return ns.Watch(id) end -- refused: these went elsewhere
    local gone = -change
    for place, s in pairs(sale.stacks) do
      local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
      local n = not (info and info.itemID == id) and math.min(s.qty, gone) or 0
      if n > 0 then
        sale.stacks[place], gone = nil, gone - n
        ns.Ledger.Vendored(id, n, unit, s.cost)
      end
    end
    if not next(sale.stacks) then ns.Watch(id) end
  end)
end
ns.On("MERCHANT_CLOSED", function() selling = {} end) -- what is on its way still counts

-- Left over goods that the Auction House pays less for than a vendor: one stack for each click, at any vendor we visit.
-- Never by itself on arrival, and never a stack the plan needs a part of.
function M.SellStep()
  for _, i in ipairs(ns.LeftOver()) do
    local _, loc = ns.Postable(i.id)
    if i.act == "vendor" and loc and not ns.Core.Passed("sell" .. i.id) then
      local bag, slot = loc:GetBagAndSlot()
      local n, unit = C_Container.GetContainerItemInfo(bag, slot).stackCount, select(11, C_Item.GetItemInfo(i.id))
      if n <= math.min(i.qty, ns.Loose(i.id)) then
        return ns.Step("sell", ("Sell %s to this vendor, %s"):format(ns.Goods(n, i.id), ns.Money(n * unit)), function()
          if not ns.at.merchant then return end -- elsewhere the same call would use the item
          await(i.id, bag, slot, n, unit)
          C_Container.UseContainerItem(bag, slot)
        end, ("Not in your plan. The Auction House pays less. They cost you %s"):format(ns.Money(n * ns.char.paid[i.id])), { pass = "sell" .. i.id })
      end
    end
  end
end
