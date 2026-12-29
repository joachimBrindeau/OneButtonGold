-- Sells leftover goods to the merchant in front of us.
local _, ns = ...
local M = ns.Merchant

-- Left over goods that the Auction House pays less for than a vendor: one stack for each click, at any vendor we visit.
-- Never by itself on arrival, and never a stack the plan needs a part of.
function M.SellStep()
  for _, i in ipairs(ns.LeftOver()) do
    local free, loc = ns.PostingStock(i.id)
    if i.act == "vendor" and loc then
      local bag, slot = loc:GetBagAndSlot()
      local n, unit = C_Container.GetContainerItemInfo(bag, slot).stackCount, select(11, C_Item.GetItemInfo(i.id))
      if n <= math.min(i.qty, free, ns.Loose(i.id)) then
        return ns.Step("sell", ("Sell %s to this vendor, %s"):format(ns.Goods(n, i.id), ns.Money(n * unit)), function()
          if not ns.at.merchant then return end -- elsewhere the same call would use the item
          ns.Watch(i.id, function(change)
            if change >= 0 then return end
            ns.Watch(i.id)
            ns.Ledger.Vendored(i.id, math.min(n, -change), unit)
          end)
          C_Container.UseContainerItem(bag, slot)
        end, ("Not in your plan. The Auction House pays less. They cost you %s"):format(ns.Money(n * ns.char.paid[i.id])))
      end
    end
  end
end
