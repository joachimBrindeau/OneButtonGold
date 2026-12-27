-- Buys from the merchant in front of us what the plan needs.
local _, ns = ...
local M = {}
ns.Merchant = M

local buying -- the current stack, until the goods arrive
local going -- the plan the player clicked to buy for: the next stacks follow by themselves

-- Goods shown in red, such as those for a higher level, count too: only trying tells whether the game refuses them.
local function eachItem(fn)
  for i = 1, GetMerchantNumItems() do
    local id, info = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
    if id and info and not info.hasExtendedCost and info.price > 0 then
      local stock = info.numAvailable
      fn(i, id, info.price / info.stackCount, stock and stock >= 0 and stock or nil, info.isPurchasable == false)
    end
  end
end

local function scan()
  local who = UnitName("npc")
  eachItem(function(_, id, unit, stock) ns.db.vendor[id] = { price = unit, stock = stock, who = who } end)
end

-- resale: the line these goods are for, nil for materials.
local function buy(slot, id, want, unit, resale, red)
  local net = 0 -- goods that left the bags must come back before new ones count as bought
  local stack = { id = id, qty = want, due = want, at = time(), red = red }
  buying = stack
  ns.Watch(id, function(change)
    net = net + change
    if net <= 0 then return end
    ns.Pay(id, unit)
    ns.char.refused[id] = nil
    ns.Log("bought", { id = id, qty = net, copper = -net * unit })
    stack.due = stack.due - net
    if stack.due <= 0 then
      buying = nil
      ns.Time.Did("vendor")
    end
    if resale then
      -- By item, not by line: a new plan may have replaced the line meanwhile, or dropped it.
      local line = ns.Line(id)
      if not line then
        line, resale.left, resale.toPost = resale, 0, 0
        resale.spend, resale.profit, resale.share = 0, 0, 0
        table.insert(ns.Lines(), line)
      end
      if line.kind == "vendor" then line.left = math.max(0, line.left - net) end -- else it is crafted now
      line.toPost = line.toPost + net
      line.unitCost = math.max(line.unitCost, unit)
    end
    net = 0
    if buying then return end
    -- One click buys every stack needed here. Ask Step again to recheck the price before each one.
    local step = going and going == ns.char.plan and ns.at.merchant and M.Step()
    if step and step.run then step.run() else going = nil end
  end)
  BuyMerchantItem(slot, want)
  C_Timer.After(ns.ANSWER, ns.Refresh) -- in case the game says nothing at all
end

-- Why we cannot buy it here. Nil when we can.
local function obstacle(id)
  local level = ns.char.refused[id]
  if level then return level > 0 and "Needs level " .. level or "Vendor refused" end
  if ns.Sources.SoldOut(id) and ns.db.vendor[id].who == UnitName("npc") then return "Sold out" end
end

-- What we cannot buy here leaves the plan, or the next step would lead here for ever.
local function dropBlocked()
  for _, l in ipairs(ns.Lines()) do
    local why = obstacle(l.output)
    if why and l.kind == "vendor" and l.left > 0 then
      ns.Planner.Cut(l, 0)
      ns.Changed(l.output, why)
    end
  end
  for _, s in ipairs(ns.Shortages()) do
    local why = obstacle(s.id)
    if why and s.source == "vendor" and not s.tool then
      ns.Planner.Shrink(ns.Lines(), s.id, ns.Incoming(s.id))
      ns.Changed(s.id, why)
    end
  end
end

function M.Step()
  if buying and time() - buying.at < ns.ANSWER then
    return ns.Step("vendor", ("Buying %d of %d %s..."):format(buying.qty - buying.due, buying.qty, ns.Name(buying.id)))
  end
  dropBlocked()
  local short = {}
  for _, s in ipairs(ns.Shortages()) do short[s.id] = s end
  local best, first -- the bags may not hold everything
  eachItem(function(slot, id, unit, stock, red)
    local s, line = short[id], ns.Line(id)
    local resale = line and line.kind == "vendor" and line.left > 0 and line or nil
    if not resale and not s then return end
    local limit = resale and resale.inputs[1].unit * ns.Planner.SLIPPAGE or s.limit
    local needed = math.min(resale and resale.left or s.qty, stock or math.huge, math.floor(GetMoney() / unit))
    local want = unit <= limit and math.min(needed, ns.Room(id)) or 0
    if want <= 0 then return end
    local rank = ns.Rank(id, needed)
    if not first or rank < first then
      first = rank
      best = ns.Step("vendor", ("Buy %d %s, %s"):format(want, ns.Name(id), ns.Money(want * unit)),
        function()
          going = ns.char.plan
          buy(slot, id, math.min(want, math.max(1, GetMerchantItemMaxStack(slot) or 1)), unit, resale, red)
        end, want < needed and ("Your bags have room for %d of %d"):format(want, needed) or nil)
    end
  end)
  return best
end

local function loaded()
  for i = 1, GetMerchantNumItems() do
    if not (GetMerchantItemID(i) and C_MerchantFrame.GetItemInfo(i)) then return false end
  end
  return true
end

-- Buys by itself once per visit, as soon as the goods are known, and only for the plan the player came with.
-- What is left after that, such as when the bags were full, takes a click.
local arrived -- that plan, until then
local function buyOnArrival()
  if not arrived or not loaded() then return end
  local same = arrived == ns.char.plan
  arrived = nil
  local step = same and ns.Core.NextStep()
  if step and step.here and step.phase == "vendor" and step.run then ns.Core.Run() end
end

ns.On("MERCHANT_SHOW", function()
  scan()
  arrived = ns.char.plan
  ns.Opened("merchant", MerchantFrame)
  buyOnArrival()
end)
ns.On("MERCHANT_UPDATE", function()
  if not ns.at.merchant then return end
  scan()
  buyOnArrival()
  ns.Refresh()
end)
local LEVEL = ERR_PURCHASE_LEVEL_TOO_LOW:gsub("%%d", "(%%d+)")
-- Only what is about buying: after any other error the goods may still come, and we would pay twice.
-- Goods shown in red are not tried again after any error.
ns.On("UI_ERROR_MESSAGE", function(_, message)
  local level = buying and tonumber((message or ""):match(LEVEL))
  if level or buying and buying.red and message ~= ERR_INV_FULL and message ~= ERR_BAG_FULL and message ~= ERR_NOT_ENOUGH_MONEY
    and message ~= ERR_ITEM_MAX_COUNT then
    ns.char.refused[buying.id] = level or 0
  elseif not buying or message ~= ERR_INV_FULL and message ~= ERR_BAG_FULL and message ~= ERR_NOT_ENOUGH_MONEY
    and message ~= ERR_ITEM_MAX_COUNT then return end
  buying, going = nil, nil
  ns.Refresh()
end)
ns.On("PLAYER_LEVEL_UP", function() ns.char.refused = {} end) -- worth another try
ns.On("MERCHANT_CLOSED", function() going, arrived = nil, nil ns.Closed("merchant") end)
