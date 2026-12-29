-- Sells leftover goods to the merchant in front of us.
local _, ns = ...
local M = ns.Merchant

local selling = {} -- stacks on their way out, by item: { due, at }. The next can be clicked before the first has left the bags
-- Waits until sold goods leave the bags, and counts them then.
local function await(id, qty, unit)
  local sale = selling[id]
  if sale and sale.due > 0 and ns.Awaiting(sale.at) then sale.due, sale.at = sale.due + qty, time() return end
  sale = { due = qty, at = time() }
  selling[id] = sale
  ns.Watch(id, function(change)
    if not ns.Awaiting(sale.at) then return ns.Watch(id) end -- refused: these went elsewhere
    local n = math.min(sale.due, -change)
    if n <= 0 then return end
    sale.due = sale.due - n
    if sale.due == 0 then ns.Watch(id) end
    ns.Ledger.Vendored(id, n, unit)
  end)
end

-- Left over goods that the Auction House pays less for than a vendor: one stack for each click, at any vendor we visit.
-- Never by itself on arrival, and never a stack the plan needs a part of.
function M.SellStep()
  for _, i in ipairs(ns.LeftOver()) do
    local free, loc = ns.PostingStock(i.id)
    if i.act == "vendor" and loc and not ns.Core.Passed("sell" .. i.id) then
      local bag, slot = loc:GetBagAndSlot()
      local n, unit = C_Container.GetContainerItemInfo(bag, slot).stackCount, select(11, C_Item.GetItemInfo(i.id))
      if n <= math.min(i.qty, free, ns.Loose(i.id)) then
        return ns.Step("sell", ("Sell %s to this vendor, %s"):format(ns.Goods(n, i.id), ns.Money(n * unit)), function()
          if not ns.at.merchant then return end -- elsewhere the same call would use the item
          await(i.id, n, unit)
          C_Container.UseContainerItem(bag, slot)
        end, ("Not in your plan. The Auction House pays less. They cost you %s"):format(ns.Money(n * ns.char.paid[i.id])), { pass = "sell" .. i.id })
      end
    end
  end
end
