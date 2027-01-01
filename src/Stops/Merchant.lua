-- Opens the merchant stop and buys what the plan or a lesson needs.
local _, ns = ...
local M = {}
ns.Merchant = M

function M.Go(phase, text, near, about, skip)
  local step = ns.Core.Go(phase, text, near, about, skip)
  step.shop = near -- the destination even if its map does not allow waypoints
  return step
end

ns.On("GOSSIP_SHOW", function()
  if ns.at.merchant or InCombatLockdown() or IsShiftKeyDown() then return end
  local G = C_GossipInfo
  if G.GetNumAvailableQuests() ~= 0 or G.GetNumActiveQuests() ~= 0 then return end
  local options = G.GetOptions()
  local only = options[1]
  -- Forever exposes the vendor gossip icon (132060), not a service type. Let the game handle its own auto-selection.
  if #options ~= 1 or only.icon ~= 132060 or only.status ~= Enum.GossipOptionStatus.Available then return end
  if only.selectOptionWhenOnlyOption and not G.ForceGossip() then return end
  local shop = ns.Core.NextStep().shop
  if ns.AtStopNPC(shop) then G.SelectOptionByIndex(only.orderIndex) end
end)

local buying -- the newest stack the button waits for, until the goods arrive
local awaited = {} -- the stacks on their way, by item: the player can buy several goods by hand before the first arrive
local function fresh(stack) return stack and not stack.uncertain and ns.Recent(stack.at) end
-- One of the stacks still on their way, and how many there are.
local function onTheWay()
  local one, n = nil, 0
  for _, s in pairs(awaited) do if fresh(s) then one, n = s, n + 1 end end
  return one, n
end
local going -- the plan we are buying for: the next stacks follow by themselves
local automatic -- the next purchase that needs no click

local function received(id, qty, unit, resale)
  ns.Pay(id, resale and math.max(unit, resale.unitCost) or unit)
  ns.Brought(id, qty)
  if not ns.Worthwhile.Teaches(id) then ns.Core.Began() end
  ns.char.refused[id] = nil
  ns.Log("bought", { id = id, qty = qty, copper = -qty * unit })
  if resale then ns.Planner.Bought(ns.LineFor(resale, unit), qty, unit) end
end

-- Waits until bought goods reach the bags, and counts them then. resale: the line these goods are for, nil for materials.
local function await(id, want, unit, resale, red, delivery, forDelivery)
  local net = 0 -- goods that left the bags must come back before new ones count as bought
  local stack = { id = id, resale = resale ~= nil, due = want, at = ns.Asked(), red = red,
    delivery = delivery, forDelivery = delivery ~= nil or forDelivery }
  buying, awaited[id] = stack, stack
  ns.Watch(id, function(change)
    if stack.due <= 0 then return end
    -- Too late, and away from him: these came from elsewhere.
    if not ns.at.merchant and not ns.Recent(stack.at) then return ns.Watch(id) end
    net = net + change
    if net <= 0 then return end
    net = math.min(net, stack.due) -- the player may have bought more than the plan needs
    received(id, net, unit, resale)
    if delivery and ns.Deliveries.Next() == delivery then ns.Deliveries.Bought(id, net, "vendor") end
    stack.due = stack.due - net
    net = 0
    if stack.due > 0 then return end
    ns.Watch(id) -- all came: an old count must not reach a later post
    if awaited[id] == stack then awaited[id] = nil end
    if buying ~= stack then return end
    buying = onTheWay()
    if buying then return end
    -- Every stack needed here follows. Looked up again, to recheck the price before each one.
    local step = going and going == ns.char.plan and ns.at.merchant and automatic()
    if step then step.run() else going = nil end
  end)
end

local ours = 0 -- purchases we are asking for right now: those made by hand go through the same function
local function order(slot, want)
  ours = ours + 1
  BuyMerchantItem(slot, want)
  ours = ours - 1
end

local function buy(slot, id, want, unit, resale, red, delivery)
  await(id, want, unit, resale, red, delivery)
  order(slot, want)
end

-- Why this price is not paid: above what we may pay for one of these. Nil when it is not.
local function tooDear(s, unit)
  return unit > s.limit and ("%s each; limit %s"):format(ns.Money(unit), ns.Money(ns.BuyLimit(s))) or nil
end
-- Why no vendor sells us what we still need, as last seen. Nil when one may.
local function obstacle(s)
  local seen = ns.db.vendor[s.id]
  return ns.Sources.VendorBlocked(s.id) or seen and tooDear(s, seen.price)
end

local function arriving() return fresh(buying) end

-- How many a purchase asks for. qty: nil for one pack.
function M.Ordered(slot, qty) return qty or C_MerchantFrame.GetItemInfo(slot).stackCount end

-- Bought by hand: goods of the plan count as when we buy them, or we would buy them again. More than it needs is the player's own.
-- Several clicks can come before the first goods do.
hooksecurefunc("BuyMerchantItem", function(slot, qty)
  if ours > 0 or not ns.char or not ns.at.merchant then return end
  M.EachOffer(function(i, id, unit, _, red)
    if i ~= slot then return end
    local coming = fresh(awaited[id]) and awaited[id] or nil
    local _, orders = ns.Purchases()
    local s = orders[id]
    if not s then return end
    local want = math.min(s.qty, M.Ordered(slot, qty) + (coming and coming.due or 0))
    if want > 0 then
      await(id, want, unit, s.line, red, nil, s.delivery ~= nil)
      buying.several = coming ~= nil
    end
  end)
end)

-- What we cannot buy leaves the plan, or the next step would lead to its vendor for nothing. Not while goods still
-- arrive: they may be the last ones he had. So does what the profile has no use for.
function M.DropBlocked()
  if arriving() then return end
  for _, l in ipairs(ns.Lines()) do
    local why = ns.Core.Useless(l)
    if why then ns.Drop(l, why) end
  end
  -- A delivery ends with the resale it was for. A refused one still tells why, and a paid one still waits for its goods.
  local step = ns.Deliveries.Next()
  if step and not step.refused and not ns.char.merchantOrder then ns.Deliveries.Adopted() end
  for _, s in ipairs(ns.Purchases()) do
    local why = s.source == "vendor" and not s.delivery and obstacle(s)
    if why then if s.line then ns.Drop(s.line, why) else ns.Without(s.id, why) end end
  end
end

local function canPay(costs, paying)
  local total = {}
  for _, c in ipairs(costs or {}) do
    local id = ns.Planner.ItemOf(c.key)
    local amount = id and ns.PaymentStock(id, paying) or ns.Sources.Have(c.key)
    if amount == nil or c.qty == nil then return false end
    total[c.key] = (total[c.key] or 0) + c.qty
    if amount < total[c.key] then return false end
  end
  return true
end

local checkout -- the live receipt; the saved lock remains if the answer is lost on reload
local function endCheckout() checkout, ns.char.merchantOrder = nil, nil end
local function payment(before)
  local unknown, unpaid
  for key, target in pairs(before) do
    local amount = ns.Sources.Have(key)
    if amount == nil then unknown = true elseif amount > target then unpaid = true end
  end
  if unknown then return end
  return not unpaid
end

local function checkCheckout(expired)
  local c = checkout
  if not c then return end
  local paid = payment(c.before)
  local arrived = ns.Bags(c.id) > c.stock
  if paid and arrived then
    endCheckout()
    received(c.id, 1, c.gold, c.resale)
    if c.confirmed then c.confirmed() end
  elseif expired then
    checkout = nil
    if paid == false then
      endCheckout()
      if c.refuse then c.refuse(c.reason or "The game did not confirm the purchase") end
    end
  else return end
  ns.Refresh()
end

local function buySpecial(slot, id, gold, costs, skip, refuse, confirmed, resale)
  if ns.char.merchantOrder then return end
  local before = {}
  if gold > 0 then before.g = GetMoney() - gold end
  for _, c in ipairs(costs) do
    local amount = ns.Sources.Have(c.key)
    if amount == nil then return end
    before[c.key] = (before[c.key] or amount) - c.qty
  end
  local c = { id = id, stock = ns.Bags(id), before = before, gold = gold, resale = resale, refuse = refuse, confirmed = confirmed }
  ns.char.merchantOrder = { id = id, line = resale and resale.key, item = skip and skip.learn and skip.learn.item }
  going, checkout = nil, c
  order(slot, 1)
  checkCheckout()
  ns.Asked(function() if checkout == c then checkCheckout(true) end end)
end

function M.Checkout(phase, id, skip)
  local pending = ns.char.merchantOrder
  if not pending or pending.id ~= id then return end
  if checkout then return ns.Buying(phase, ns.Name(id)) end
  return ns.Step(phase, "Purchase of " .. ns.Name(id) .. " not confirmed", nil, nil, skip)
end

function M.Unconfirmed()
  local pending = ns.char.merchantOrder
  if pending then return M.Checkout("vendor", pending.id, { pass = "merchantOrder" }) end
end

local function skipCheckout(item)
  local pending = ns.char.merchantOrder
  if pending and (item.pass == "merchantOrder" or item.line and item.line.key == pending.line or item.learn and item.learn.item == pending.item) then
    endCheckout()
  end
end

ns.On("PLAYER_LOGIN", function() ns.Deliveries.OnSkip(skipCheckout) end)
ns.On("BAG_UPDATE_DELAYED CURRENCY_DISPLAY_UPDATE PLAYER_MONEY", function() checkCheckout() end)

-- Whether he has it at any price, in gold or not.
local function lists(id)
  local found = false
  local function look(_, item) found = found or item == id end
  M.EachOffer(look)
  M.EachOffer(look, true)
  return found
end

function M.Exchange(phase, id, gold, costs, near, skip, refuse, confirmed, resale, paying)
  local pending = M.Checkout(phase, id, skip)
  if pending then return pending end
  if not (ns.at.merchant and ns.AtStopNPC(near)) then return end
  if ns.char.merchantOrder then return end
  if arriving() then return M.Step() end
  local found, unknown, slot
  local _, complete = M.EachOffer(function(i, item, unit, stock, red)
    if item ~= id then return end
    local live = M.OfferCosts(i)
    unknown = unknown or live == nil
    if not (unit == gold and ns.Sources.SameCosts(costs, live) and C_MerchantFrame.GetItemInfo(i).stackCount == 1) then return end
    found = true
    if red or stock == 0 or ns.Room(id) < 1 or ns.Core.Short(id, 1, gold) or not canPay(costs, paying) then return end
    slot = i
  end, true)
  if not slot then
    if not (found or unknown) and complete then refuse("The merchant's offer changed", lists(id)) end
    if found then return ns.Step(phase, "Cannot buy " .. ns.Name(id) .. " now", nil, nil, skip) end
    return
  end
  return ns.BuyStep(phase, ns.Name(id), ns.Sources.CostText(gold, costs), function()
    buySpecial(slot, id, gold, costs, skip, refuse, confirmed, resale)
  end, nil, skip)
end

function M.Delivery(s, r)
  local D, resale = ns.Deliveries, nil
  local gold, costs = ns.Sources.SplitCosts(ns.Sources.CostList(s.kept))
  local skip = D.SkipItem()
  if s.resale then
    resale = skip and skip.line
    if not resale or resale.left == 0 then return end
  end
  return M.Exchange("delivery", r.by.item, gold, costs, r.place and ns.Nearest(r.place), skip, function(why)
    if D.Next() ~= s then return end
    if resale then ns.Drop(resale, why) end
    D.Refuse(s, why)
  end, function() if D.Next() == s then D.Finish(s) end end, resale, s)
end

-- Buys a gold-only lesson for at most its limit. Also returns whether he lists it at any price, and whether his whole list is known.
function M.Lesson(item, limit)
  local pending = M.Checkout("learn", item)
  if pending then return pending end
  if arriving() then return M.Step() end
  local step
  local _, complete = M.EachOffer(function(slot, id, unit, stock, red)
    if id ~= item then return end
    if step or unit > limit or stock == 0 or ns.Sources.VendorBlocked(id) or ns.Room(id) < 1 then return end
    step = ns.BuyStep("learn", ns.Name(id), ns.Money(unit), function()
      going = ns.char.plan
      buy(slot, id, 1, unit, nil, red)
    end)
    step.buys = id
  end)
  return step, step ~= nil or lists(item), complete
end

-- unasked: without a click.
function M.Step(unasked)
  if arriving() then
    local progress
    if not buying.forDelivery then
      for _, s in ipairs(ns.Purchases()) do
        if s.id == buying.id and not s.delivery and (s.line ~= nil) == buying.resale then progress = ns.ItemProgress(s) break end
      end
    end
    return ns.Buying("vendor", progress and ns.Goods(progress, buying.id) or ns.Name(buying.id))
  end
  local rows, orders = ns.Purchases()
  local current = ns.Deliveries.Next()
  local prices = {}
  local best, first -- the bags may not hold everything
  local _, complete = M.EachOffer(function(slot, id, unit, stock, red)
    if ns.char.merchantOrder and ns.char.merchantOrder.id == id then return end
    -- The wait may have expired, but without an answer we cannot buy these goods again by ourselves.
    if unasked and awaited[id] then return end
    local s = orders[id]
    if not s or not ns.CanBuy(s) then return end
    if s.delivery then
      if s.source ~= "vendor" then return end
      prices[id] = math.min(prices[id] or unit, unit)
      if unasked then return end
    end
    local needed = ns.Core.Affordable(id, math.min(s.qty, stock or math.huge), unit)
    local want = unit <= s.limit and math.min(needed, ns.Room(id)) or 0
    if want <= 0 then return end
    local rank = ns.Rank(id, needed)
    if not first or rank < first then
      first = rank
      best = ns.BuyStep("vendor", ns.Goods(want, id), ns.Money(want * unit),
        function()
          going = not s.delivery and ns.char.plan or nil
          buy(slot, id, math.min(want, math.max(1, GetMerchantItemMaxStack(slot) or 1)), unit, s.line, red, s.delivery and current)
        end, want < needed and ("Your bags have room for %d of %d"):format(want, needed) or nil,
        s.delivery and ns.Deliveries.SkipItem() or { goods = id })
      best.buys = not s.delivery and id or nil
    end
  end)
  if current and complete then
    for _, s in ipairs(rows) do
      local why = s.delivery and prices[s.id] and tooDear(s, prices[s.id])
      if why then
        ns.Deliveries.Refuse(current, why)
        return M.Step(unasked)
      end
    end
  end
  return best or (not unasked and M.SellStep() or nil)
end

function automatic()
  local step = ns.Core.NextStep()
  if not (step.here and step.buys) then return end
  if step.phase == "vendor" and awaited[step.buys] then return M.Step(true) end
  return not awaited[step.buys] and step or nil -- without an answer we cannot buy it again by ourselves
end

-- Buys by itself once per visit, as soon as the goods are known, and only for the plan the player came with.
-- What is left after that, such as when the bags were full, takes a click.
local arrived -- that plan, until then
local function buyOnArrival(loaded)
  if not arrived or not loaded then return end
  local step = arrived == ns.char.plan and automatic()
  arrived = nil
  if step then
    step.run()
    ns.Refresh()
  end
end

ns.On("MERCHANT_SHOW", function()
  SetMerchantFilter(LE_LOOT_FILTER_ALL) -- Blizzard's filter would hide goods from us too
  local loaded, changed = M.ScanOffers() -- before the button is drawn: what he had last time could take goods off the plan
  arrived = ns.char.plan
  ns.Opened("merchant", MerchantFrame)
  buyOnArrival(loaded)
  if changed then ns.Core.RefreshLessons() end
end)
ns.On("MERCHANT_UPDATE", function()
  if not ns.at.merchant then return end
  local loaded, changed = M.ScanOffers()
  buyOnArrival(loaded)
  if changed then ns.Core.RefreshLessons() end
  ns.Refresh()
end)
local LEVEL = ERR_PURCHASE_LEVEL_TOO_LOW:gsub("%%d", "(%%d+)")
-- Only what is about buying: after any other error the goods may still come, and we would pay twice.
-- Goods shown in red are not tried again after any error.
ns.On("UI_ERROR_MESSAGE", function(_, message)
  if not ns.at.merchant then return end
  if checkout then checkout.reason = message return end
  if not arriving() then return end -- too late to be about that purchase
  local level = tonumber((message or ""):match(LEVEL))
  local blocked = message == ERR_INV_FULL or message == ERR_BAG_FULL or message == ERR_NOT_ENOUGH_MONEY or message == ERR_ITEM_MAX_COUNT
  if not (level or buying.red or blocked) then return end
  -- It does not say which goods it is about. With several on their way, the others may be paid.
  local _, n = onTheWay()
  going = nil
  if n > 1 or buying.several then return ns.Refresh() end
  if not blocked then ns.char.refused[buying.id] = level or 0 end
  if blocked or level then
    ns.Watch(buying.id)
    awaited[buying.id] = nil
  else
    -- Release the button but do not assume the order failed: the error may be about something else.
    buying.uncertain = true
  end
  local delivery = buying.delivery
  buying = nil
  if delivery and (blocked or level) then ns.Deliveries.Refuse(delivery, message) end
  ns.Refresh()
end)
ns.On("PLAYER_LEVEL_UP", function() ns.char.refused = {} end) -- worth another try
ns.On("MERCHANT_CLOSED", function()
  going, arrived = nil, nil
  local changed = M.ClearOffers()
  ns.Closed("merchant")
  if changed then ns.Core.RefreshLessons() end
end)
