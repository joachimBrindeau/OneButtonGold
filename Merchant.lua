-- Buys from the merchant in front of us what the plan needs.
local _, ns = ...
local M = {}
ns.Merchant = M

local buying -- the current stack, until the goods arrive
local going -- the plan the player clicked to buy for: the next stacks follow by themselves

-- refused: called for what the game does not let this character buy, such as goods for a higher level.
local function eachItem(fn, refused)
  for i = 1, GetMerchantNumItems() do
    local id, info = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
    if id and info and not info.hasExtendedCost and info.price > 0 then
      local stock = info.numAvailable
      if info.isPurchasable ~= false then fn(i, id, info.price / info.stackCount, stock and stock >= 0 and stock or nil)
      elseif refused and stock ~= 0 then refused(id) end
    end
  end
end

local function scan()
  local who = UnitName("npc")
  eachItem(function(_, id, unit, stock)
    ns.db.vendor[id] = { price = unit, stock = stock, who = who }
    ns.char.refused[id] = nil
  end, function(id) ns.char.refused[id] = true end)
end

-- resale: the line these goods are for, nil for materials.
local function buy(slot, id, want, unit, resale)
  local net = 0 -- goods that left the bags must come back before new ones count as bought
  local stack = { id = id, qty = want, due = want, at = time() }
  buying = stack
  ns.Watch(id, function(change)
    net = net + change
    if net <= 0 then return end
    ns.Pay(id, unit)
    stack.due = stack.due - net
    if stack.due <= 0 then buying = nil end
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

-- Why we cannot buy it here: a note for the list, and a text for the chat. Nil when we can.
local function obstacle(id)
  if ns.char.refused[id] then return "Not for you yet", " cannot be bought by this character yet" end
  if ns.Sources.SoldOut(id) and ns.db.vendor[id].who == UnitName("npc") then return "Sold out", " is sold out here" end
end

-- What we cannot buy here leaves the plan, or the next step would lead here for ever.
local function dropBlocked()
  for _, l in ipairs(ns.Lines()) do
    local note, why = obstacle(l.output)
    if note and l.kind == "vendor" and l.left > 0 then
      ns.Planner.Cut(l, 0)
      ns.Changed(l.output, note, why .. ", so I took it off the plan.")
    end
  end
  for _, s in ipairs(ns.Shortages()) do
    local note, why = obstacle(s.id)
    if note and s.source == "vendor" and not s.tool then
      ns.Planner.Shrink(ns.Lines(), s.id, ns.Incoming(s.id))
      ns.Changed(s.id, note, why .. ", so I shrank the plan.")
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
  eachItem(function(slot, id, unit, stock)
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
          buy(slot, id, math.min(want, math.max(1, GetMerchantItemMaxStack(slot) or 1)), unit, resale)
        end, want < needed and ("Your bags have room for %d of %d"):format(want, needed) or nil)
    end
  end)
  return best
end

ns.On("MERCHANT_SHOW", function() scan() ns.Opened("merchant", MerchantFrame) end)
ns.On("MERCHANT_UPDATE", function() if ns.at.merchant then scan() ns.Refresh() end end)
-- Only what is about buying: after any other error the goods may still come, and we would pay twice.
ns.On("UI_ERROR_MESSAGE", function(_, message)
  if not buying or message ~= ERR_INV_FULL and message ~= ERR_BAG_FULL and message ~= ERR_NOT_ENOUGH_MONEY
    and message ~= ERR_ITEM_MAX_COUNT then return end
  buying, going = nil, nil
  ns.Refresh()
end)
ns.On("PLAYER_LEVEL_UP", function() ns.char.refused = {} end) -- the next visit tells again
ns.On("MERCHANT_CLOSED", function() going = nil ns.Closed("merchant") end)
