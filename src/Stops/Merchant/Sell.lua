-- Sells leftover goods to the merchant in front of us.
local _, ns = ...
local M = ns.Merchant

-- Stacks on their way out in this visit, by item: { at, stacks }. The next can be clicked before the first has left the bags.
-- stacks: by place, so that one the vendor refused counts once when it is clicked again: { bag, slot, qty, cost } each.
local selling = {}
local sales = {} -- what we sold since login, oldest first: { id, qty, own, unit, cost, asked } each. asked: when the player wanted it back
-- Waits until sold goods leave the bags, and counts them then. cost: what one was paid, as a new plan may forget it meanwhile.
local function await(id, bag, slot, qty, unit)
  local sale = selling[id]
  local new = not (sale and next(sale.stacks) and ns.Recent(sale.at))
  if new then sale = { stacks = {} } selling[id] = sale end
  sale.at, sale.stacks[bag .. ":" .. slot] = time(), { bag = bag, slot = slot, qty = qty, cost = ns.char.paid[id] or 0 }
  if not new then return end
  ns.Watch(id, function(change)
    if not ns.Recent(sale.at) then return ns.Watch(id, nil, "sell") end -- refused: these went elsewhere
    local gone = -change
    for place, s in pairs(sale.stacks) do
      local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
      local n = not (info and info.itemID == id) and math.min(s.qty, gone) or 0
      if n > 0 then
        sale.stacks[place], gone = nil, gone - n
        sales[#sales + 1] = { id = id, qty = n, own = ns.Ledger.Vendored(id, n, unit, s.cost), unit = unit, cost = s.cost }
      end
    end
    if not next(sale.stacks) then ns.Watch(id, nil, "sell") end
    return change + gone
  end, "sell")
end
ns.On("MERCHANT_CLOSED", function() selling = {} end) -- what is on its way still counts

-- The vendor gives back whole stacks. Those the player sold by hand were never counted.
hooksecurefunc("BuybackItem", function(index)
  local id, qty = C_MerchantFrame.GetBuybackItemID(index), select(4, GetBuybackItemInfo(index))
  local function asked(s) return ns.Recent(s.asked) end -- later it was refused
  local sale
  for _, s in ipairs(sales) do if s.id == id and s.qty == qty and not asked(s) then sale = s end end
  if not sale then return end
  sale.asked = time()
  ns.Watch(id, function(change)
    local back, waiting = 0, false
    for i = #sales, 1, -1 do
      local s = sales[i]
      if s.id == id and asked(s) and s.qty <= change - back then
        back = back + s.qty
        table.remove(sales, i)
        ns.Ledger.BoughtBack(id, s.qty, s.own, s.unit, s.cost)
      elseif s.id == id and asked(s) then waiting = true end
    end
    if not waiting then ns.Watch(id, nil, "back") end
    return back
  end, "back")
end)

-- The first stack of an item that is not in use and whose size is in this range: its bag, slot and size.
local function findStack(id, least, most)
  local bag, slot, n
  ns.EachVendorable(id, function(info, b, s)
    if not n and not info.isLocked and info.stackCount >= least and info.stackCount <= most then bag, slot, n = b, s, info.stackCount end
  end)
  return bag, slot, n
end

-- Goods from the bank can join a stack that the player keeps: puts them in an empty slot of their own, to be sold by the next click.
local function splitStep(id, n)
  local bag, from = findStack(id, n + 1, math.huge)
  local toBag, toSlot = ns.EmptySlot()
  if not (from and toBag) then return end
  return ns.Step("sell", ("Separate %s from your own"):format(ns.Goods(n, id)), function()
    ClearCursor()
    C_Container.SplitContainerItem(bag, from, n)
    C_Container.PickupContainerItem(toBag, toSlot)
  end, "They came from your bank. The next click sells them", { pass = ns.SellKey(id) })
end

-- Left over goods that the Auction House pays less for than a vendor: one stack for each click, at any vendor we visit.
-- Never by itself on arrival, and never a stack the plan needs a part of.
function M.SellStep()
  for _, i in ipairs(ns.LeftOver()) do
    if i.act == "vendor" and not ns.Core.Passed(ns.SellKey(i.id)) then
      local most = math.min(i.qty, ns.VendorStock(i.id))
      local bag, slot, n = findStack(i.id, 1, most)
      local unit, paid = ns.Sources.VendorPays(i.id), ns.char.paid[i.id]
      if n and unit then
        return ns.Step("sell", ("Sell %s to this vendor, %s"):format(ns.Goods(n, i.id), ns.Money(n * unit)), function()
          if not ns.at.merchant then return end -- elsewhere the same call would use the item
          await(i.id, bag, slot, n, unit)
          C_Container.UseContainerItem(bag, slot)
        end, "Not in your plan. The Auction House pays less." .. (paid and " They cost you " .. ns.Money(n * paid) or ""), { pass = ns.SellKey(i.id) })
      end
      local split = most > 0 and ns.char.keepBags and ns.Core.Cleans() and splitStep(i.id, most)
      if split then return split end
    end
  end
end
