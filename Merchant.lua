-- Buys from the merchant in front of us what the plan needs.
local _, ns = ...
local M = {}
ns.Merchant = M

local ANSWER = 10 -- seconds the goods get to reach the bags
local buying -- when we last ordered, until the goods arrive
local ordered -- what that was, for the button
local going -- the plan the player clicked to buy for: the next stacks follow by themselves

local function eachItem(fn)
  for i = 1, GetMerchantNumItems() do
    local id, info = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
    if id and info and not info.hasExtendedCost and info.isPurchasable ~= false and info.price > 0 then
      local stock = info.numAvailable
      if stock and stock < 0 then stock = nil end
      fn(i, id, info.price / info.stackCount, stock)
    end
  end
end

local function scan()
  local who = UnitName("npc")
  eachItem(function(_, id, unit, stock) ns.db.vendor[id] = { price = unit, stock = stock, who = who } end)
end

-- resale: the line these goods are for, nil for materials.
local function buy(slot, id, want, unit, resale)
  local net, due = 0, want -- goods that left the bags must come back before new ones count as bought
  buying, ordered = time(), ("Buying %d %s..."):format(want, ns.Name(id))
  ns.Watch(id, function(change)
    net = net + change
    if net <= 0 then return end
    ns.Pay(id, unit)
    due = due - net
    if due <= 0 then buying = nil end
    if resale then
      -- By item, not by line: a new plan may have replaced the line meanwhile, or dropped it.
      local line = ns.Line(id)
      if not line then
        line, resale.left, resale.toPost, resale.profit = resale, 0, 0, 0
        table.insert(ns.Lines(), line)
      end
      if line.kind == "vendor" then line.left = math.max(0, line.left - net) end -- else it is crafted now
      line.toPost = line.toPost + net
      line.unitCost = math.max(line.unitCost, unit)
    end
    net = 0
    if not buying then M.Continue() end
  end)
  BuyMerchantItem(slot, want)
  C_Timer.NewTicker(ANSWER, ns.Refresh, 1) -- a refused purchase brings no event
end

-- One click buys all that is needed here, a stack at a time. Each one is checked against its price limit again.
function M.Continue()
  local step = going and going == ns.char.plan and ns.at.merchant and M.Step()
  if step and step.run then step.run() else going = nil end
end

function M.Step()
  if buying and time() - buying < ANSWER then return ns.Step("vendor", ordered) end
  local slippage = ns.Planner.SLIPPAGE
  local best
  local short = {}
  for _, s in ipairs(ns.Shortages()) do short[s.id] = s end
  eachItem(function(slot, id, unit, stock)
    if best then return end
    local want, limit, line = 0, 0, nil
    if short[id] then want, limit = short[id].qty, short[id].limit end
    local l = ns.Line(id)
    if l and l.kind == "vendor" and l.left > 0 then want, limit, line = l.left, l.inputs[1].unit * slippage, l end
    if stock then want = math.min(want, stock) end
    want = math.min(want, math.floor(GetMoney() / unit))
    if want > 0 and unit <= limit then
      best = ns.Step("vendor", ("Buy %d %s, %s"):format(want, ns.Name(id), ns.Money(want * unit)),
        function()
          going = ns.char.plan
          buy(slot, id, math.min(want, math.max(1, GetMerchantItemMaxStack(slot) or 1)), unit, line)
        end)
    end
  end)
  return best
end

ns.On("MERCHANT_SHOW", function() scan() ns.Opened("merchant", MerchantFrame) end)
ns.On("MERCHANT_UPDATE", function() if ns.at.merchant then scan() ns.Refresh() end end)
ns.On("MERCHANT_CLOSED", function() going = nil ns.Closed("merchant") end)
