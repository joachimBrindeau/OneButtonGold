-- Takes from the open bank what the plan needs, or a recipe or bag worth getting. By itself, one item after the other.
local _, ns = ...
local B = {}
ns.Banker = B

local going -- while it goes on by itself: { id, left }, how many the bank has once the last ones have left it

-- Whole stacks, as a right-click in Blizzard's bank does. Those already on their way are locked, and count.
local function fitting(id, qty)
  local stacks, asked, total, room = {}, 0, 0, ns.Room(id)
  for _, bag in ipairs(C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = total < qty and C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == id and info.stackCount <= room - total then
        total = total + info.stackCount
        if not info.isLocked then stacks[#stacks + 1], asked = { bag, slot }, asked + info.stackCount end
      end
    end
  end
  return total, stacks, asked
end

local function take(id, qty)
  if not ns.at.bank then return end -- elsewhere the same call would use the item
  local _, stacks, asked = fitting(id, qty)
  if asked > 0 then going = { id = id, left = ns.Bank(id) - asked } end
  for _, s in ipairs(stacks) do
    if not ns.at.bank then return end
    C_Container.UseContainerItem(s[1], s[2])
  end
end

-- Nil when none of it fits.
function B.Take(phase, id, qty)
  local n = fitting(id, qty)
  if n <= 0 then return end
  local step = ns.Step(phase, ("Take %s from your bank"):format(ns.Goods(n, id)), function() take(id, qty) end)
  step.takes = true
  return step
end

function B.Step()
  for _, g in ipairs(ns.ToWithdraw()) do
    local step = B.Take("bank", g.id, g.qty)
    if step then step.skip = { pass = "bank" } return step end
  end
end

-- The next item, once the last one has left the bank: only then the room in the bags is right. What the game refuses
-- stays there and stops it, so it takes a click. So does what the player puts in the bank later.
local function goOn()
  if not going or going.id and ns.Bank(going.id) > going.left then return end
  local step = ns.Core.NextStep()
  if step.here and step.takes then step.run() else going = nil end
end
ns.On("BANKFRAME_OPENED", function() going = {} goOn() end)
ns.On("BAG_UPDATE_DELAYED", goOn)
ns.On("BANKFRAME_CLOSED", function() going = nil end)
