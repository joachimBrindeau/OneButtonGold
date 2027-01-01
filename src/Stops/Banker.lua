-- Takes from the open bank what the plan needs, or a recipe or bag worth getting. By itself, all at once when all fits.
local _, ns = ...
local B = {}
ns.Banker = B

local going -- while it goes on by itself: how many of each item the bank has once the last ones have left it

-- Whole stacks, as a right-click in Blizzard's bank does. Those already on their way are locked, and count.
local function fitting(id, qty)
  local stacks, asked, total, room = {}, 0, 0, ns.Room(id)
  for _, bag in ipairs(C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = total < qty and C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == id and info.stackCount <= room - total and ns.MayTake(info, bag, slot) then
        total = total + info.stackCount
        if not info.isLocked then stacks[#stacks + 1], asked = { bag, slot }, asked + info.stackCount end
      end
    end
  end
  return total, stacks, asked
end

-- goods: { id, qty } each, that fit in the bags together.
local function take(goods)
  if not ns.at.bank then return end -- elsewhere the same call would use the item
  local all, left = {}, {}
  for _, g in ipairs(goods) do
    local _, stacks, asked = fitting(g.id, g.qty)
    if asked > 0 then left[g.id] = ns.Bank(g.id) - asked end
    tAppendAll(all, stacks)
  end
  if all[1] then going = left end
  for _, s in ipairs(all) do
    if not ns.at.bank then return end
    C_Container.UseContainerItem(s[1], s[2])
  end
end

-- Nil when none of it fits. others: goods to take with it, when all of them fit together.
function B.Take(phase, id, qty, others)
  local n = fitting(id, qty)
  if n <= 0 then return end
  local goods, sizes, seen = { { id = id, qty = qty } }, { { id = id, qty = n } }, { [id] = true }
  for _, g in ipairs(others or {}) do
    local more = not seen[g.id] and fitting(g.id, g.qty) or 0
    if more > 0 then
      seen[g.id], goods[#goods + 1], sizes[#sizes + 1] = true, g, { id = g.id, qty = more }
      if not ns.FitAll(sizes) then goods[#goods], sizes[#sizes] = nil, nil end
    end
  end
  local text = ns.Goods(n, id) .. (goods[2] and " and " .. #goods - 1 .. " more" or "")
  local step = ns.Step(phase, ("Take %s from your bank"):format(text), function() take(goods) end)
  step.takes = true
  return step
end

function B.Step()
  local list = ns.ToWithdraw()
  for _, g in ipairs(list) do
    local step = B.Take("bank", g.id, g.qty, list)
    if step then step.skip = { pass = "bank" } return step end
  end
end

-- What is left, once the last ones have left the bank: only then the room in the bags is right. What the game refuses
-- stays there and stops it, so it takes a click. So does what the player puts in the bank later.
local function goOn()
  if not going then return end
  for id, left in pairs(going) do if ns.Bank(id) > left then return end end
  local step = ns.Core.NextStep()
  if step.here and step.takes then step.run() else going = nil end
end
ns.On("BANKFRAME_OPENED", function() going = {} goOn() end)
ns.On("BAG_UPDATE_DELAYED", goOn)
ns.On("BANKFRAME_CLOSED", function() going = nil end)
