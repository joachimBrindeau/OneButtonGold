-- Leads to the recipes and bags worth getting, and learns or wears them: one click for each. Only vendors and the bank need none.
local _, ns = ...
local L = {}
ns.Lesson = L

local bid -- a recipe we asked the Auction House for, until it answers: { item, auction, at }

local function nameOf(l) return l.name or ns.Sources.RecipeName(l.recipe) end
-- The most to pay: what it brings, less the trip.
local function gold(l) return l.baseCost or l.cost end
local function limit(l) return math.min(gold(l) + l.worth, ns.Core.Budget()) end
local function most(l) return l.stop and "At most " .. ns.Rounded(limit(l)) or "Worth paying up to " .. ns.Rounded(gold(l) + l.worth) end
local function inBags(l) return ns.AfterDeliveries(l.item, l.slots and ns.Postable(l.item) or ns.Bags(l.item)) > 0 end

-- We have the item, but it asks for a standing we still lack. What its seller or quest asked no longer matters.
local function tooEarly(l)
  local standing = l.recipe and l.item and ns.Worthwhile.Owned(l) and ns.ItemAsks(l.recipe, l.item).standing
  return standing and ns.Sources.LacksStanding(standing)
end

-- What can be learned at our skill, best first. Those we already have the item of come before the others.
local function open()
  local have, out = {}, {}
  for _, l in ipairs(ns.Worthwhile.All()) do
    if not l.skill and ns.Sources.Open(l) and not (l.stop and ns.Sources.Closed(l)) and (not l.farm or ns.Worthwhile.Owned(l))
      and not tooEarly(l) then
      table.insert(ns.Worthwhile.Owned(l) and have or out, l)
    end
  end
  tAppendAll(have, out)
  return have
end

local moved -- a bag we moved out of the one it replaces, until it can be worn: { item, at }
-- From the cursor, as on Blizzard's bag bar, which never uses C_Item.EquipItemByName. The game moves what is in the old bag.
local function putOn(item)
  local _, place = ns.Postable(item)
  if not place or InCombatLockdown() then return end
  local old, bag, slot = ns.SmallestBag(), place:GetBagAndSlot()
  local toBag, toSlot
  if bag == old then -- it cannot replace the bag it lies in
    if moved and ns.Recent(moved.at) then return end -- on its way out
    toBag, toSlot = ns.EmptySlot(old)
    if not toBag then return ns.Say("Free a slot in another bag first: the new bag is inside the one it replaces.") end
  end
  moved = toBag and { item = item, at = time() } or nil
  ClearCursor()
  C_Container.PickupContainerItem(bag, slot)
  if toBag then C_Container.PickupContainerItem(toBag, toSlot)
  else PutItemInBag(C_Container.ContainerIDToInventoryID(old)) end
end

-- In place of the smallest bag.
local function wear(l)
  return ns.Step("learn", "Equip " .. nameOf(l), function() putOn(l.item) end, ("%d more bag slots"):format(l.slots))
end

-- Used by the secure button. With a window open the game could sell or move the item instead.
local function use(l)
  local at, text = ns.at, "Learn " .. nameOf(l)
  if at.ah or at.mail or at.merchant or at.bank or at.trainer then
    return ns.Step("learn", "Close this window to learn " .. nameOf(l), function() C_PlayerInteractionManager.ClearInteraction() end)
  end
  local step = ns.Step("learn", text, nil, "Uses the recipe in your bags")
  step.item = l.item
  return step
end

local function train(l)
  if ns.Trainer.Waiting(l.recipe) then return ns.Waiting("learn", "Learning " .. nameOf(l)) end
  local i, cost = ns.Trainer.Offer(l)
  if i and cost <= limit(l) then
    return ns.Step("learn", ("Learn %s, %s"):format(nameOf(l), ns.Money(cost)), function() ns.Trainer.Buy(l) end,
      most(l))
  end
end

local function buyout(l)
  local A = ns.Auction
  local tiers, commodity = A.Lookup("ah", l.item)
  if not A.Settled(tiers) then return A.CheckingStep("learn", l.item, l.slots and "What does this bag cost now?" or "What does this recipe cost now?") end
  local best = tiers and not commodity and tiers[1]
  for _, t in ipairs(best and tiers or {}) do if t.qty == 1 then best = t break end end -- not our own
  if not best or best.qty ~= 1 or best.price > limit(l) then return ns.Worthwhile.Skip(l, "Gone from the Auction House, or dearer") end
  return ns.BuyStep("learn", ns.Name(l.item), ns.Money(best.price), function()
    bid = { item = l.item, auction = best.auction, at = ns.Asked() }
    C_AuctionHouse.PlaceBid(best.auction, best.price)
  end, most(l))
end

-- The skip button leaves this lesson out. Not while we wait for an answer about it.
local function skippable(step, l)
  if step.run or step.item or step.near then step.skip = { learn = l } end
  return step
end

-- What can be learned or bought right here.
function L.Here()
  if ns.at.ah and bid and ns.Recent(bid.at) then return ns.Buying("learn", ns.Name(bid.item)) end
  local later -- learning closes the window: first everything we came for
  for _, l in ipairs(open()) do
    local pending = l.item and ns.Merchant.Checkout("learn", l.item, { learn = l })
    if pending then return pending end
    local step, earned = nil, not l.chain or ns.Deliveries.Earned(l)
    if ns.Worthwhile.Owned(l) then
      step = inBags(l) and (l.slots and wear or use)(l)
      if step and (ns.at.merchant or ns.at.bank) then later, step = later or skippable(step, l), nil end
      step = step or not inBags(l) and ns.at.bank and ns.Bank(l.item) > 0 and ns.Banker.Take("learn", l.item, 1)
    elseif earned and ns.at.trainer then step = l.from == "trainer" and train(l)
    elseif earned and ns.at.merchant and l.from == "vendor" then
      if l.costs then
        if gold(l) <= limit(l) and not ns.Deliveries.Active() then
          step = ns.Merchant.Exchange("learn", l.item, gold(l), l.costs, l.place, { learn = l },
            function(why, listed) if not listed then ns.Worthwhile.Skip(l, why) end end, ns.Core.RefreshLessons)
        end
      else
        local listed, complete
        step, listed, complete = ns.Merchant.Lesson(l.item, limit(l))
        local seen, who = ns.db.vendor[l.item], UnitName("npc")
        if not (step or listed) and complete and l.stop
          and l.title == who and not (seen and seen.who == who) and ns.Room(l.item) >= 1 then
          ns.Worthwhile.Skip(l, "Not for sale there")
        end
      end
    elseif earned and ns.at.ah then step = l.from == "ah" and buyout(l) end
    if step then return skippable(step, l) end
  end
  return later
end

-- Whether going there can work, as far as we know by now. cost: what its seller asks, when he told since.
local function possible(l, cost)
  if l.item and ns.Room(l.item) < 1 then return false end
  -- Its chain pays first, and more at its worst moment than it costs in the end.
  if l.chain and not ns.Deliveries.Earned(l) and ns.Planner.WayGold(l) > ns.Core.Budget() then return false end
  if l.from == "trainer" then
    local t = ns.char.taught[nameOf(l)]
    if t == false then return false end
    if t and ns.Sources.Lacks(t, l.prof, (ns.Sources.ProfessionRanks()))[1] then return false end
    return (t and t.cost or gold(l)) <= limit(l) and limit(l) > 0
  end
  return (cost or gold(l)) <= limit(l)
end

-- Where to get one: its place, who stands there, and what he asks when he told since.
local function source(l)
  if l.from == "ah" then return l.place or ns.Nearest("Auctioneer"), "Auction House" end
  if l.stop then return l.place, l.title end
  local near, cost
  if l.from == "trainer" then near = ns.NearestVendor(l.who or l.item)
  elseif l.from == "vendor" and l.who then near, cost = ns.Sources.LessonVendor(l.item, l.who) end
  return near, near and near.name, cost
end

-- The way to one of them, nil when there is none now.
local function wayTo(l, first)
  local name = nameOf(l)
  if ns.Worthwhile.Owned(l) then
    local bank = ns.Bank(l.item) > 0
    if ns.Core.Passed(bank and "bank" or "mail") then return end
    return ns.Core.Go("learn", ("Get %s %s"):format(ns.Name(l.item), bank and "from your bank" or "at a mailbox"), ns.Nearest(bank and "Banker" or "Mailbox"))
  end
  if l.from == "bags" or l.from == "craft" then return end -- it just left them, and a new route follows, or the plan makes it
  if (l.chain or l.costs) and ns.Deliveries.Active() then return end
  -- The Auction House can wait, unless the recipe is wanted for itself.
  if l.from == "ah" and not l.goal and (first or ns.at.ah or ns.Core.Passed("ah")) then return end
  local near, seller, cost = source(l)
  if not (near or l.goal or l.from == "ah") or not possible(l, cost) then return end -- without a known place it would only be in the way
  return ns.Collector.Go(l, name, near, seller, not l.goal and (l.ask and most(l) or "It should repay its cost") or nil,
    l.from == "vendor" and ns.Merchant.Go or nil)
end

-- The way to the best one. first: before the plan is begun, so only what is worth a trip of its own and changes that plan.
function L.Away(first)
  local old = ns.Core.Outdated() -- what it is worth may have changed: the next plan tells. A goal stays one
  for _, l in ipairs(open()) do
    local step = (l.goal and not first or not l.goal and not old) and wayTo(l, first)
    if step then
      step.skip = { learn = l }
      if l.chain and not ns.Worthwhile.Owned(l) then step.learnWay = l end
      return step
    end
  end
end

ns.On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auction)
  if bid and bid.auction == auction then bid = nil ns.Refresh() end
end)
ns.On("AUCTION_HOUSE_SHOW_ERROR", function()
  if bid then bid = nil ns.Refresh() end
end)
ns.On("AUCTION_HOUSE_CLOSED", function() bid = nil end) -- Auction/Visit.lua refreshes after clearing ns.at.ah
-- A larger bag is worn. It is no longer for sale, and the next plan has its room.
ns.On("BAG_UPDATE_DELAYED", function()
  if moved and ns.Recent(moved.at) then putOn(moved.item) end
  local l = ns.Worthwhile.Take(function(l) return l.slots and ns.Sources.Learned(l) end)
  if not l then return end
  ns.Posted(l.item, math.max(0, ns.ToPost(l.item) - ns.AtHand(l.item)))
  if ns.Unworn(l.item) == 0 then ns.ForgetPaid(l.item) end
  ns.Core.Replan()
end)
-- The skill a recipe waited for is reached: it can be learned now, also while the plan stays.
-- A rank was learned: its recipes give skill again, which the game tells once the profession is opened. The plan follows that.
ns.On("SKILL_LINES_CHANGED", function()
  local ranks, caps = ns.Sources.ProfessionRanks()
  for _, l in ipairs(ns.Worthwhile.Found()) do
    if l.skill and (ranks[l.prof] or 0) >= l.skill then
      l.skill = nil
      if l.needs and l.needs.skill then
        table.remove(l.needs, 1) -- the skill comes first
        l.needs.skill = nil
      end
      if not (l.needs and l.needs[1]) then l.needs = nil end
      ns.Refresh()
    end
  end
  local function raised(l) return l.cap and (caps[l.prof] or 0) > l.cap end
  for l in ns.Worthwhile.Take, raised do
    ns.Log("learned", { name = l.name, copper = ns.Trainer.Paid(l.recipe) })
    ns.Core.ReadAgain(l.prof)
    ns.Refresh()
  end
end)
-- The game lists it as learned only once its profession is opened. What we know of it is enough to plan with.
ns.On("NEW_RECIPE_LEARNED", function(id)
  local r = ns.Sources.RecordLearned(id)
  if not r then return end
  local product = ns.Planner.Product(r)
  ns.Log("learned", { id = product, name = not product and ns.Sources.RecipeName(id) or nil, copper = ns.Trainer.Paid(id) })
  ns.Core.Replan("You learned " .. (product and ns.Name(product) or ns.Sources.RecipeName(id) or "a recipe"))
  ns.Refresh()
end)
