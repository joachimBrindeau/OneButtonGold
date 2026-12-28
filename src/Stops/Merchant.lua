-- Buys from the merchant in front of us what the plan needs.
local _, ns = ...
local M = {}
ns.Merchant = M

function M.Go(phase, text, near, about)
  local step = ns.Core.Go(phase, text, near, about)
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
local function fresh(stack) return stack and time() - stack.at < ns.ANSWER end
-- One of the stacks still on their way, and how many there are.
local function onTheWay()
  local one, n = nil, 0
  for _, s in pairs(awaited) do if fresh(s) then one, n = s, n + 1 end end
  return one, n
end
local going -- the plan the player clicked to buy for: the next stacks follow by themselves

-- Goods shown in red, such as those for a higher level, count too: only trying tells whether the game refuses them.
local function eachItem(fn)
  local loaded = GetMerchantNumItems() > 0
  for i = 1, GetMerchantNumItems() do
    local id, info = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
    if not id or not info then
      loaded = false
    elseif not info.hasExtendedCost and info.price > 0 then
      fn(i, id, info.price / info.stackCount, (info.numAvailable or -1) >= 0 and info.numAvailable or nil, info.isPurchasable == false)
    end
  end
  return loaded
end

-- What a stack costs besides gold: { key, qty } each, "c" and a currency or "i" and an item. Nil while the game still loads it.
local function costsOf(slot)
  local out = {}
  for i = 1, MAX_ITEM_COST do
    local _, qty, link, currency = GetMerchantItemCostItem(slot, i)
    if (qty or 0) > 0 then
      local id = link and (currency and C_CurrencyInfo.GetCurrencyIDFromLink(link) or tonumber(link:match("item:(%d+)"))) or 0
      if id == 0 then return end
      out[#out + 1] = { key = (currency and "c" or "i") .. id, qty = qty }
    end
  end
  return out[1] and out
end

-- What he sells for more than gold. Apart from ns.db.vendor, so no plan for gold takes it for a price.
local function scanSpecial(who)
  local offered = {}
  for i = 1, GetMerchantNumItems() do
    local id, info = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
    if id and info and info.hasExtendedCost then
      offered[id] = true
      local costs = costsOf(i)
      if costs then
        ns.db.special[id] = { price = info.price, costs = costs, stock = (info.numAvailable or -1) >= 0 and info.numAvailable or nil, who = who }
      end
    end
  end
  return offered
end

local offers = {} -- gold prices of the in-stock items in this window only
local function scan()
  local who, offered, available = UnitName("npc"), {}, {}
  local changed = false
  local loaded = eachItem(function(_, id, unit, stock)
    local seen = ns.db.vendor[id]
    if stock == 0 and seen and seen.stock ~= 0 then changed = true end
    offered[id], ns.db.vendor[id] = true, { price = unit, stock = stock, who = who }
    if stock ~= 0 then available[id] = unit end
  end)
  -- Treat a missing listing like empty stock, not removal. An empty list, or one the player filters, tells nothing.
  local all, special = loaded and GetMerchantFilter() == LE_LOOT_FILTER_ALL, scanSpecial(who)
  for seen, listed in pairs(all and { [ns.db.vendor] = offered, [ns.db.special] = special } or {}) do
    for id, v in pairs(seen) do if v.who == who and not listed[id] and v.stock ~= 0 then v.stock, changed = 0, true end end
  end
  for id, unit in pairs(offers) do if available[id] ~= unit then changed = true break end end
  for id, unit in pairs(available) do if offers[id] ~= unit then changed = true break end end
  offers = available
  return loaded, changed
end

function M.LessonPrice(id)
  if ns.at.merchant and not ns.char.refused[id] then return offers[id] end
end

-- Away from the counter, only an offer we saw ourselves is worth an errand.
function M.LessonVendor(id, seller)
  local seen = ns.db.vendor[id]
  local who = seen and seen.who
  if who and (not seller or who == seller) and not (ns.at.merchant and who == UnitName("npc")) then
    local cost = ns.Sources.VendorPrice(id)
    local near = cost and ns.Nearest(who)
    if near then return near, cost end
  end
end

-- Waits until bought goods reach the bags, and counts them then. resale: the line these goods are for, nil for materials.
local function await(id, want, unit, resale, red)
  local net = 0 -- goods that left the bags must come back before new ones count as bought
  local stack = { id = id, qty = want, due = want, at = time(), red = red }
  buying, awaited[id] = stack, stack
  ns.Watch(id, function(change)
    if stack.due <= 0 then return end
    -- Too late, and away from him: these came from elsewhere.
    if not ns.at.merchant and time() - stack.at >= ns.ANSWER then return ns.Watch(id) end
    net = net + change
    if net <= 0 then return end
    net = math.min(net, stack.due) -- the player may have bought more than the plan needs
    ns.Pay(id, unit)
    if not ns.Lesson.Teaches(id) then ns.Core.Began() end
    ns.char.refused[id] = nil
    ns.Log("bought", { id = id, qty = net, copper = -net * unit })
    stack.due = stack.due - net
    if resale then ns.Planner.Bought(ns.LineFor(resale, unit), net, unit) end
    net = 0
    if stack.due > 0 then return end
    if awaited[id] == stack then awaited[id] = nil end
    if buying ~= stack then return end
    buying = onTheWay()
    if buying then return end
    -- One click buys every stack needed here. Ask Step again to recheck the price before each one.
    local step = going and going == ns.char.plan and ns.at.merchant and M.Step(true)
    if step and step.run then step.run() else going = nil end
  end)
  C_Timer.After(ns.ANSWER, ns.Refresh) -- in case the game says nothing at all
end

local ours = 0 -- purchases we are asking for right now: those made by hand go through the same function
local function buy(slot, id, want, unit, resale, red)
  await(id, want, unit, resale, red)
  ours = ours + 1
  BuyMerchantItem(slot, want)
  ours = ours - 1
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
  eachItem(function(i, id, unit, _, red)
    if i ~= slot then return end
    local coming = fresh(awaited[id]) and awaited[id] or nil
    local line, needed = ns.Line(id), 0
    local resale = line and ns.Planner.Resells(line) and line or nil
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
    local why = s.source == "vendor" and obstacle(s.id, s.limit)
    if why then
      for _, l in ipairs(s.tool and ns.Lines() or {}) do -- no craft without its tool
        for _, t in ipairs(l.recipe and ns.Sources.MissingTools(l.recipe) or {}) do if t.id == s.id then ns.Planner.Cut(l, 0) end end
      end
      ns.Planner.Shrink(ns.Lines(), s.id, ns.Incoming(s.id), ns.Incoming)
      ns.Changed(s.id, why)
    end
  end
end

-- Left over goods that the Auction House pays less for than a vendor: one stack for each click, at any vendor we visit.
-- Never by itself on arrival, and never a stack the plan needs a part of.
local function sellStep()
  for _, i in ipairs(ns.LeftOver()) do
    local _, loc = ns.Postable(i.id)
    if i.act == "vendor" and loc then
      local bag, slot = loc:GetBagAndSlot()
      local n, unit = C_Container.GetContainerItemInfo(bag, slot).stackCount, select(11, C_Item.GetItemInfo(i.id))
      if n <= math.min(i.qty, ns.Loose(i.id)) then
        return ns.Step("left", ("Sell %s to this vendor, %s"):format(ns.Goods(n, i.id), ns.Money(n * unit)), function()
          if not ns.at.merchant then return end -- elsewhere the same call would use the item
          ns.Watch(i.id, function(change)
            if change >= 0 then return end
            ns.Watch(i.id)
            ns.Mail.Vendored(i.id, math.min(n, -change), unit)
          end)
          C_Container.UseContainerItem(bag, slot)
        end, ("Left over. The Auction House pays less. They cost you %s"):format(ns.Money(n * ns.char.paid[i.id])))
      end
    end
  end
end

-- The same for one that costs more than gold: the button tells all of it.
local function special(item, limit)
  local seen = ns.db.special[item]
  if not seen or seen.who ~= UnitName("npc") or seen.stock == 0 or seen.price > limit or ns.Sources.VendorBlocked(item) or ns.Room(item) < 1 then return end
  for _, c in ipairs(seen.costs) do if ns.Sources.Have(c.key) < c.qty then return end end
  for i = 1, GetMerchantNumItems() do
    if GetMerchantItemID(i) == item then
      return ns.Step("learn", ("Buy %s, %s"):format(ns.Name(item), ns.Sources.CostText(seen.price, seen.costs)), function() buy(i, item, 1, seen.price) end)
    end
  end
end

-- Buys the item of a recipe worth learning, for this much at most. Nil when he does not sell it.
function M.Lesson(item, limit)
  if arriving() then return M.Step() end
  local step
  eachItem(function(slot, id, unit, stock, red)
    if id ~= item or unit > limit or stock == 0 or ns.Sources.VendorBlocked(id) or ns.Room(id) < 1 then return end
    step = ns.Step("learn", ("Buy %s, %s"):format(ns.Name(id), ns.Money(unit)), function() buy(slot, id, 1, unit, nil, red) end)
  end)
  return step or special(item, limit)
end

function M.Step(automatic)
  if arriving() then
    return ns.Step("vendor", ("Buying %d of %s..."):format(buying.qty - buying.due, ns.Goods(buying.qty, buying.id)))
  end
  M.DropBlocked()
  local short = {}
  for _, s in ipairs(ns.Shortages()) do short[s.id] = s end
  local money, room = ns.Core.Spendable()
  local best, first -- the bags may not hold everything
  eachItem(function(slot, id, unit, stock, red)
    -- The wait may have expired, but without an answer we cannot buy these goods again by ourselves.
    if automatic and awaited[id] then return end
    local s, line = short[id], ns.Line(id)
    local resale = line and ns.Planner.Resells(line) and line or nil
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
          going = ns.char.plan
          buy(slot, id, math.min(want, math.max(1, GetMerchantItemMaxStack(slot) or 1)), unit, resale, red)
        end, want < needed and ("Your bags have room for %d of %d"):format(want, needed) or nil)
    end
  end)
  return best or (not automatic and sellStep() or nil)
end

-- Buys by itself once per visit, as soon as the goods are known, and only for the plan the player came with.
-- What is left after that, such as when the bags were full, takes a click. So does the first round, and the first with another
-- profile: plans come by themselves, but the player must have agreed to spend gold on them.
local arrived -- that plan, until then
local function buyOnArrival(loaded)
  if not arrived or not loaded then return end
  local same = arrived == ns.char.plan
  arrived = nil
  local step = same and ns.Core.NextStep()
  if not (ns.char.rounds and step and step.here and step.phase == "vendor" and step.run) then return end
  step = M.Step(true)
  if step and step.run then step.run() ns.Refresh() end
end

ns.On("MERCHANT_SHOW", function()
  SetMerchantFilter(LE_LOOT_FILTER_ALL) -- Blizzard's filter would hide goods from us too
  local loaded, changed = scan()
  arrived = ns.char.plan
  ns.Opened("merchant", MerchantFrame)
  buyOnArrival(loaded)
  if changed then ns.Core.RefreshLessons() end
end)
ns.On("MERCHANT_UPDATE", function()
  if not ns.at.merchant then return end
  local loaded, changed = scan()
  buyOnArrival(loaded)
  if changed then ns.Core.RefreshLessons() end
  ns.Refresh()
end)
local LEVEL = ERR_PURCHASE_LEVEL_TOO_LOW:gsub("%%d", "(%%d+)")
-- Only what is about buying: after any other error the goods may still come, and we would pay twice.
-- Goods shown in red are not tried again after any error.
ns.On("UI_ERROR_MESSAGE", function(_, message)
  if not arriving() then return end -- too late to be about that purchase
  local level = tonumber((message or ""):match(LEVEL))
  local blocked = message == ERR_INV_FULL or message == ERR_BAG_FULL or message == ERR_NOT_ENOUGH_MONEY or message == ERR_ITEM_MAX_COUNT
  if not (level or buying.red or blocked) then return end
  -- It does not say which goods it is about. With several on their way, the others may be paid.
  local _, n = onTheWay()
  going = nil
  if n > 1 or buying.several then return ns.Refresh() end
  if not blocked then ns.char.refused[buying.id] = level or 0 end
  -- Surely refused: the same goods can still come from elsewhere.
  if blocked or level then ns.Watch(buying.id) end
  buying, awaited[buying.id] = nil, nil
  ns.Refresh()
end)
ns.On("PLAYER_LEVEL_UP", function() ns.char.refused = {} end) -- worth another try
ns.On("MERCHANT_CLOSED", function()
  local changed = next(offers)
  going, arrived, offers = nil, nil, {}
  ns.Closed("merchant")
  if changed then ns.Core.RefreshLessons() end
end)
