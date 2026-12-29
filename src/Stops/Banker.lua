-- Takes from the open bank what the plan needs, or a recipe or bag worth getting.
local _, ns = ...
local B = {}
ns.Banker = B

-- Whole stacks, as a right-click in Blizzard's bank does. Those already on their way are locked, and count.
local function take(id, qty)
  if not ns.at.bank then return end -- elsewhere the same call would use the item
  for _, bag in ipairs(C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      if qty <= 0 then return end
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == id then
        qty = qty - info.stackCount
        if not info.isLocked then C_Container.UseContainerItem(bag, slot) end
      end
    end
  end
end

-- One click for each item. Nil when none of it fits.
function B.Take(phase, id, qty)
  local n = math.min(qty, ns.Room(id))
  if n > 0 then return ns.Step(phase, ("Take %s from your bank"):format(ns.Goods(n, id)), function() take(id, n) end) end
end

function B.Step()
  for _, g in ipairs(ns.ToWithdraw()) do
    local step = B.Take(g.source, g.id, g.qty)
    if step then return step end
  end
end
