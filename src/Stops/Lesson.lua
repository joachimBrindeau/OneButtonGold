-- Leads to the recipes and bags worth getting, and learns or wears them: one click for each, never by itself.
local _, ns = ...
local L = {}
ns.Lesson = L

local bid -- a recipe we asked the Auction House for, until it answers: { item, at }

local function nameOf(l) return l.name or ns.Sources.RecipeName(l.recipe) end
-- The most to pay: what it brings, less the trip.
local function limit(l) return math.min(l.cost + l.worth, ns.Core.Budget()) end
local function most(l) return l.stop and "At most " .. ns.Rounded(limit(l)) or "Worth paying up to " .. ns.Rounded(l.cost + l.worth) end
local function owned(l) return l.item and (l.slots and ns.Unworn(l.item) or ns.Owned(l.item)) > 0 end
local function inBags(l) return (l.slots and ns.Postable(l.item) or ns.Bags(l.item)) > 0 end

-- What the player can learn: the route of a collector, or what is worth it besides a plan.
function L.All() return ns.Collector.List() or ns.char.learn or {} end

-- Not for now: the next plan may find it again. why: when this way does not work, so that a collector takes another.
function L.Skip(learn, why)
  if learn.stop then return ns.Collector.Skip(learn, why) end
  for i, l in ipairs(ns.char.learn or {}) do if l == learn then table.remove(ns.char.learn, i) break end end
end

-- The profile changed: what was worth learning for the old one may not be now. The next plan tells. Not what we already paid.
function L.Forget()
  local kept = {}
  for _, l in ipairs(ns.char.learn or {}) do if owned(l) then kept[#kept + 1] = l end end
  ns.char.learn = kept
end

-- What can be learned at our skill, best first. Those we already have the item of come before the others.
local function open()
  local have, out = {}, {}
  for _, l in ipairs(L.All()) do
    if not l.skill and not ns.Sources.Learned(l) and not ns.db.never[ns.LessonKey(l)] then
      table.insert(owned(l) and have or out, l)
    end
  end
  for _, l in ipairs(out) do have[#have + 1] = l end
  return have
end

-- True for the item of a recipe worth learning: neither a material nor left over.
function L.Teaches(id)
  for _, l in ipairs(L.All()) do if l.item == id and not ns.Sources.Learned(l) then return true end end
  return false
end

-- In place of the smallest bag. The game moves what is in it.
local function wear(l)
  return ns.Step("learn", "Equip " .. nameOf(l), function()
    if InCombatLockdown() then return end
    C_Item.EquipItemByName(l.item, C_Container.ContainerIDToInventoryID((ns.SmallestBag())))
  end, ("%d more bag slots"):format(l.slots))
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
  local i, cost = ns.Trainer.Offer(l)
  if i and cost <= limit(l) then
    return ns.Step("learn", ("Learn %s, %s"):format(nameOf(l), ns.Money(cost)), function() ns.Trainer.Buy(l) end,
      most(l))
  end
end

local function buyout(l)
  local A = ns.Auction
  local ready = A.Lookup("ah", l.item)
  if not A.Settled(ready) then return A.CheckingStep("learn", l.item, l.slots and "What does this bag cost now?" or "What does this recipe cost now?") end
  local best = ready and not A.live.commodity and A.live.tiers[1]
  for _, t in ipairs(best and A.live.tiers or {}) do if t.qty == 1 then best = t break end end -- not our own
  if not best or best.qty ~= 1 or best.price > limit(l) then return L.Skip(l, "Gone from the Auction House, or dearer") end
  return ns.Step("learn", ("Buy %s, %s"):format(ns.Name(l.item), ns.Money(best.price)), function()
    bid = { item = l.item, at = time() }
    C_AuctionHouse.PlaceBid(best.auction, best.price)
  end, most(l))
end

-- What can be learned or bought right here.
function L.Here()
  if ns.at.ah and bid and time() - bid.at < ns.ANSWER then return ns.Step("learn", "Buying " .. ns.Name(bid.item) .. "...") end
  for _, l in ipairs(open()) do
    local step
    if owned(l) then step = inBags(l) and (l.slots and wear or use)(l)
    elseif ns.at.trainer then step = l.from == "trainer" and train(l)
    elseif ns.at.merchant then step = l.from == "vendor" and ns.Merchant.Lesson(l.item, limit(l))
      -- We were led here for it: another way counts now.
      if not step and l.stop and l.from == "vendor" and l.title == UnitName("npc") and GetMerchantNumItems() > 0 and ns.Room(l.item) >= 1 then
        local special = l.ask and ns.db.special[l.item]
        if special and special.stock ~= 0 then ns.Collector.Refresh() -- now we know what it takes
        else L.Skip(l, "Not for sale there, or dearer") end
      end
    elseif ns.at.ah then step = l.from == "ah" and buyout(l) end
    if step then return step end
  end
end

-- Whether going there can work, as far as we know by now.
local function possible(l)
  if l.item and ns.Room(l.item) < 1 then return false end
  if l.from == "trainer" then
    local t = ns.char.taught[nameOf(l)]
    if t == false then return false end
    if t and (t.skill > (ns.Sources.ProfessionRanks()[l.prof] or 0) or t.level > UnitLevel("player")) then return false end
    return (t and t.cost or l.cost) <= limit(l) and limit(l) > 0
  end
  return l.cost <= limit(l)
end

-- The way to the best one. first: before the plan is begun, so only what is worth a trip of its own. The Auction House can wait.
function L.Away(first)
  if not ns.Core.Collects() and ns.Core.Outdated() then return end -- what it is worth may have changed: the next plan tells
  for _, l in ipairs(open()) do
    local name = nameOf(l)
    if owned(l) then
      local bank = ns.Bank(l.item) > 0
      return ns.Core.Go("learn", ("Get %s %s"):format(ns.Name(l.item), bank and "from your bank" or "at a mailbox"), ns.Nearest(bank and "Banker" or "Mailbox"))
    elseif l.stop then
      if possible(l) then return ns.Collector.Go(l, name) end
    elseif l.from == "ah" then
      if not (first or ns.at.ah) and possible(l) then
        return ns.Core.Go("learn", "Go to the Auction House to buy " .. ns.Name(l.item), ns.Nearest("Auctioneer"))
      end
    elseif l.from == "vendor" and l.who then
      local near, cost = ns.Merchant.LessonVendor(l.item, l.who)
      if near and cost <= limit(l) and ns.Room(l.item) >= 1 then
        local text = l.slots and "Buy %s from %s" or "Buy the recipe for %s from %s"
        return ns.Merchant.Go("learn", text:format(name, near.name), near, "It should repay its cost and the trip")
      end
    elseif l.from == "trainer" then
      local near = ns.NearestVendor(l.who or l.item)
      if near and possible(l) then -- without a known place it would only be in the way
        return ns.Core.Go("learn", ("Learn %s from %s"):format(name, near.name), near,
          l.ask and "Only the trainer tells his price. It is worth up to " .. ns.Rounded(l.worth) or "It should repay its cost and the trip")
      end
    end
  end
end

ns.On("AUCTION_HOUSE_PURCHASE_COMPLETED AUCTION_HOUSE_SHOW_ERROR", function()
  if bid then bid = nil ns.Refresh() end
end)
ns.On("AUCTION_HOUSE_CLOSED", function() bid = nil end) -- Auction/Visit.lua refreshes after clearing ns.at.ah
-- A larger bag is worn. It is no longer for sale, and the next plan has its room.
ns.On("BAG_UPDATE_DELAYED", function()
  for i, l in ipairs(ns.char.learn or {}) do
    if l.slots and ns.Sources.Learned(l) then
      table.remove(ns.char.learn, i)
      ns.Posted(l.item, math.max(0, ns.ToPost(l.item) - ns.AtHand(l.item)))
      if ns.Unworn(l.item) == 0 then ns.char.paid[l.item] = nil end
      ns.Core.Replan()
      return
    end
  end
end)
-- A rank was learned: its recipes give skill again, which the game tells once the profession is opened. The plan follows that.
ns.On("SKILL_LINES_CHANGED", function()
  local _, caps = ns.Sources.ProfessionRanks()
  for i = #(ns.char.learn or {}), 1, -1 do
    local l = ns.char.learn[i]
    if l.cap and (caps[l.prof] or 0) > l.cap then
      table.remove(ns.char.learn, i)
      ns.Log("learned", { name = l.name, copper = ns.Trainer.Paid(l.recipe) })
      ns.char.read[l.prof], ns.char.reading = nil, true
      ns.Refresh()
    end
  end
end)
-- The game lists it as learned only once its profession is opened. What we know of it is enough to plan with.
ns.On("NEW_RECIPE_LEARNED", function(id)
  local r = ns.char.lessons[id]
  if not r then return end
  ns.char.known[r.prof] = (ns.char.known[r.prof] or 0) + 1
  ns.char.recipes[id], ns.char.lessons[id], r.items, r.itemsLocale = r.inputs and r or nil, nil, nil, nil
  ns.Log("learned", { id = r.output, name = not r.output and ns.Sources.RecipeName(id) or nil, copper = ns.Trainer.Paid(id) })
  ns.Core.Replan()
  ns.Refresh()
end)
