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
local function fresh(stack) return stack and not stack.uncertain and ns.Awaiting(stack.at) end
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
  if not ns.Worthwhile.Teaches(id) then ns.Core.Began() end
  ns.char.refused[id] = nil
  ns.Log("bought", { id = id, qty = qty, copper = -qty * unit })
  if resale then ns.Planner.Bought(ns.LineFor(resale, unit), qty, unit) end
end

-- Waits until bought goods reach the bags, and counts them then. resale: the line these goods are for, nil for materials.
local function await(id, want, unit, resale, red, delivery)
  local net = 0 -- goods that left the bags must come back before new ones count as bought
  local stack = { id = id, qty = want, due = want, at = time(), red = red, delivery = delivery }
  buying, awaited[id] = stack, stack
  ns.Watch(id, function(change)
    if stack.due <= 0 then return end
    -- Too late, and away from him: these came from elsewhere.
    if not ns.at.merchant and not ns.Awaiting(stack.at) then return ns.Watch(id) end
    net = net + change
    if net <= 0 then return end
    net = math.min(net, stack.due) -- the player may have bought more than the plan needs
    received(id, net, unit, resale)
    if delivery and ns.Deliveries.Next() == delivery then ns.Deliveries.Bought(id, net, "vendor") end
    stack.due = stack.due - net
    net = 0
    if stack.due > 0 then return end
    if awaited[id] == stack then awaited[id] = nil end
    if buying ~= stack then return end
    buying = onTheWay()
    if buying then return end
    -- Every stack needed here follows. Looked up again, to recheck the price before each one.
    local step = going and going == ns.char.plan and ns.at.merchant and automatic()
    if step then step.run() else going = nil end
  end)
  C_Timer.After(ns.ANSWER, ns.Refresh)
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

-- The line that resells an item and still needs some. Nil for materials.
local function resaleOf(id)
  local line = ns.Line(id)
  return line and ns.Planner.Resells(line) and line or nil
end
-- The most to pay for one of the goods a line resells.
local function resaleLimit(line) return line.inputs[1].unit * ns.Planner.SLIPPAGE end

-- Why no vendor sells it to us for this much, as last seen. Nil when one may.
local function obstacle(id, limit)
  local seen = ns.db.vendor[id]
  return ns.Sources.VendorBlocked(id) or seen and seen.price > limit
    and ("%s each; limit %s"):format(ns.Money(seen.price), ns.Money(math.floor(limit))) or nil
end

local function arriving() return fresh(buying) end

-- Bought by hand: goods of the plan count as when we buy them, or we would buy them again. More than it needs is the player's own.
-- qty: nil for one pack. Several clicks can come before the first goods do.
hooksecurefunc("BuyMerchantItem", function(slot, qty)
  if ours > 0 or not ns.char or not ns.at.merchant then return end
  M.EachOffer(function(i, id, unit, _, red)
    if i ~= slot then return end
    local coming = fresh(awaited[id]) and awaited[id] or nil
    local resale, needed = resaleOf(id), 0
    for _, s in ipairs(ns.Shortages()) do if s.id == id then needed = s.qty end end
    local want = (qty or C_MerchantFrame.GetItemInfo(slot).stackCount) + (coming and coming.due or 0)
    want = math.min(want, resale and resale.left or needed)
    if want > 0 then
      await(id, want, unit, resale, red)
      buying.several = coming ~= nil
    end
  end)
end)

-- What we cannot buy leaves the plan, or the next step would lead to its vendor for nothing. Not while goods still
-- arrive: they may be the last ones he had. So does what the profile has no use for.
function M.DropBlocked()
  if arriving() then return end
  for _, l in ipairs(ns.Lines()) do
    local why = ns.Core.Useless(l) and "Gives no skill" or ns.Planner.Resells(l) and obstacle(l.output, resaleLimit(l))
    if why then ns.Drop(l, why) end
  end
  for _, s in ipairs(ns.Shortages()) do
    local why = s.source == "vendor" and not s.delivery and obstacle(s.id, s.limit)
    if why then ns.Without(s.id, why) end
  end
end

local function sameCosts(a, b)
  if not (a and b) or #a ~= #b then return false end
  local by = {}
  for _, c in ipairs(a) do
    if not c.qty or by[c.key] then return false end
    by[c.key] = c.qty
  end
  for _, c in ipairs(b) do
    if not c.qty or by[c.key] ~= c.qty then return false end
    by[c.key] = nil
  end
  return true
end

local function balance(key)
  local id = tonumber(key:match("^i(%d+)$"))
  if id then return ns.Bags(id), id end
  return ns.Sources.Have(key)
end

local function canPay(costs, paying)
  for _, c in ipairs(costs or {}) do
    local amount, id = balance(c.key)
    if id then amount = ns.PaymentStock(id, paying) end
    if amount == nil or c.qty == nil or amount < c.qty then return false end
  end
  return true
end

local checkout -- the live receipt; the saved lock remains if the answer is lost on reload
local function payment(before)
  local unknown, unpaid
  for key, target in pairs(before) do
    local amount = balance(key)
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
    checkout, ns.char.merchantOrder = nil, nil
    received(c.id, 1, c.gold, c.resale)
    if c.confirmed then c.confirmed() end
  elseif expired then
    checkout = nil
    if paid == false then
      ns.char.merchantOrder = nil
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
    local amount = balance(c.key)
    if amount == nil then return end
    before[c.key] = (before[c.key] or amount) - c.qty
  end
  local c = { id = id, stock = ns.Bags(id), before = before, gold = gold, resale = resale, refuse = refuse, confirmed = confirmed }
  ns.char.merchantOrder = { id = id, line = resale and resale.key, item = skip and skip.learn and skip.learn.item }
  going, checkout = nil, c
  order(slot, 1)
  checkCheckout()
  C_Timer.After(ns.ANSWER, function() if checkout == c then checkCheckout(true) end end)
end

function M.Checkout(phase, id, skip)
  local pending = ns.char.merchantOrder
  if not pending or pending.id ~= id then return end
  if checkout then return ns.Step(phase, "Buying " .. ns.Name(id) .. "...") end
  return ns.Step(phase, "Purchase of " .. ns.Name(id) .. " not confirmed", nil, nil, skip)
end

function M.Unconfirmed()
  local pending = ns.char.merchantOrder
  if pending then return M.Checkout("vendor", pending.id, { pass = "merchantOrder" }) end
end

local function skipCheckout(item)
  local pending = ns.char.merchantOrder
  if pending and (item.pass == "merchantOrder" or item.line and item.line.key == pending.line or item.learn and item.learn.item == pending.item) then
    checkout, ns.char.merchantOrder = nil, nil
  end
end

ns.On("PLAYER_LOGIN", function() ns.Deliveries.OnSkip(skipCheckout) end)
ns.On("BAG_UPDATE_DELAYED CURRENCY_DISPLAY_UPDATE PLAYER_MONEY", function() checkCheckout() end)

function M.Exchange(phase, id, gold, costs, near, skip, refuse, confirmed, resale, paying)
  local pending = M.Checkout(phase, id, skip)
  if pending then return pending end
  if not (ns.at.merchant and ns.AtStopNPC(near)) then return end
  if ns.char.merchantOrder then return end
  if arriving() then return M.Step() end
  local found, listed, unknown, slot
  local loaded = M.EachOffer(function(i, item, unit, stock, red)
    if item ~= id then return end
    listed = true
    local live = M.OfferCosts(i)
    unknown = unknown or live == nil
    if not (unit == gold and sameCosts(costs, live) and C_MerchantFrame.GetItemInfo(i).stackCount == 1) then return end
    found = true
    local money, room = ns.Core.Spendable()
    if red or stock == 0 or ns.Room(id) < 1 or gold > math.min(money, room or money) then return end
    if not canPay(costs, paying) then return end
    slot = i
  end, true)
  if not slot then
    if not (found or unknown) and loaded and GetMerchantFilter() == LE_LOOT_FILTER_ALL then
      -- A listing can still be here at a gold-only price.
      if not listed then
        M.EachOffer(function(_, item) if item == id then listed = true end end)
      end
      refuse("The merchant's offer changed", listed)
    end
    if found then return ns.Step(phase, "Cannot buy " .. ns.Name(id) .. " now", nil, nil, skip) end
    return
  end
  return ns.Step(phase, ("Buy %s, %s"):format(ns.Name(id), ns.Sources.CostText(gold, costs)), function()
    buySpecial(slot, id, gold, costs, skip, refuse, confirmed, resale)
  end, nil, skip)
end

function M.Delivery(s, r)
  local D, gold, costs, resale = ns.Deliveries, 0, {}, nil
  for key, qty in pairs(s.kept) do
    if key == "g" then gold = qty else costs[#costs + 1] = { key = key, qty = qty } end
  end
  table.sort(costs, function(a, b) return a.key < b.key end)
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

-- Buys a gold-only lesson for at most its limit. A special offer still counts as listed.
function M.Lesson(item, limit)
  local pending = M.Checkout("learn", item)
  if pending then return pending end
  if arriving() then return M.Step() end
  local step, listed
  local loaded = M.EachOffer(function(slot, id, unit, stock, red)
    if id ~= item then return end
    listed = true
    if step or unit > limit or stock == 0 or ns.Sources.VendorBlocked(id) or ns.Room(id) < 1 then return end
    step = ns.Step("learn", ("Buy %s, %s"):format(ns.Name(id), ns.Money(unit)), function()
      going = ns.char.plan
      buy(slot, id, 1, unit, nil, red)
    end)
    step.buys = id
  end)
  if not listed then
    M.EachOffer(function(_, id) if id == item then listed = true end end, true)
  end
  return step, listed, loaded
end

-- unasked: without a click.
function M.Step(unasked)
  if arriving() then
    return ns.Step("vendor", ("Buying %d of %s..."):format(buying.qty - buying.due, ns.Goods(buying.qty, buying.id)))
  end
  M.DropBlocked()
  local short, delivery = {}, {}
  local shortages = ns.Shortages()
  for _, s in ipairs(shortages) do
    if not s.delivery then short[s.id] = s
    else delivery[s.id] = s end
  end
  local money, room = ns.Core.Spendable()
  local current = ns.Deliveries.Next()
  local prices = {}
  local best, first -- the bags may not hold everything
  local loaded = M.EachOffer(function(slot, id, unit, stock, red)
    if ns.char.merchantOrder and ns.char.merchantOrder.id == id then return end
    -- The wait may have expired, but without an answer we cannot buy these goods again by ourselves.
    if unasked and awaited[id] then return end
    local s, resale = short[id], resaleOf(id)
    if delivery[id] then
      if delivery[id].source ~= "vendor" then return end
      s, resale = delivery[id], nil
      prices[id] = math.min(prices[id] or unit, unit)
      if unasked then return end
    elseif (s or resale) and ns.KeptAside(id) > ns.Owned(id) then
      return -- the delivery would take the next copy even with no approved purchase here
    end
    if not resale and not s then return end
    local limit = resale and resaleLimit(resale) or s.limit
    local needed = math.min(resale and resale.left or s.qty, stock or math.huge, math.floor(money / unit))
    if room then
      local firstCost, cost = ns.PurchaseCost(id, 1, unit)
      needed = math.min(needed, 1 + math.floor((room - firstCost) / cost))
    end
    local want = unit <= limit and math.min(needed, ns.Room(id)) or 0
    if want <= 0 then return end
    local rank = ns.Rank(id, needed)
    if not first or rank < first then
      first = rank
      best = ns.Step("vendor", ("Buy %s, %s"):format(ns.Goods(want, id), ns.Money(want * unit)),
        function()
          going = not (s and s.delivery) and ns.char.plan or nil
          buy(slot, id, math.min(want, math.max(1, GetMerchantItemMaxStack(slot) or 1)), unit, resale, red, s and s.delivery and current)
        end, want < needed and ("Your bags have room for %d of %d"):format(want, needed) or nil,
        s and s.delivery and ns.Deliveries.SkipItem() or { goods = id })
      best.buys = not (s and s.delivery) and id or nil
    end
  end)
  if current and loaded and GetMerchantFilter() == LE_LOOT_FILTER_ALL then
    for _, s in ipairs(shortages) do
      local unit = s.delivery and prices[s.id]
      if unit and unit > s.limit then
        ns.Deliveries.Refuse(current, ("%s each; limit %s"):format(ns.Money(unit), ns.Money(ns.BuyLimit(s))))
        return M.Step(unasked)
      end
    end
  end
  return best or (not unasked and M.SellStep() or nil)
end

function automatic()
  local step = ns.Core.NextStep()
  if not (step.here and step.buys) then return end
  if step.phase == "vendor" then return M.Step(true) end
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
    going = ns.char.plan
    step.run()
    ns.Refresh()
  end
end

ns.On("MERCHANT_SHOW", function()
  SetMerchantFilter(LE_LOOT_FILTER_ALL) -- Blizzard's filter would hide goods from us too
  local loaded, changed = M.ScanOffers()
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
  if delivery and (blocked or level) and ns.Deliveries.Next() == delivery then ns.Deliveries.Refuse(delivery, message)
  else ns.Refresh() end
end)
ns.On("PLAYER_LEVEL_UP", function() ns.char.refused = {} end) -- worth another try
ns.On("MERCHANT_CLOSED", function()
  going, arrived = nil, nil
  local changed = M.ClearOffers()
  ns.Closed("merchant")
  if changed then ns.Core.RefreshLessons() end
end)
