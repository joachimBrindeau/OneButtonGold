-- Tracks the goods available to the plan.
local _, ns = ...

function ns.Bags(id) return C_Item.GetItemCount(id) or 0 end

-- Counted as TradeSkillMaster does: other combinations of these arguments give wrong numbers.
local function withBank(id) return C_Item.GetItemCount(id, true, false, true, false) or 0 end
function ns.Bank(id) return withBank(id) - ns.Bags(id) end
-- Visit the native slot data: only it says whether each stack is bound.
local function eachPostable(visit)
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and not info.isBound then visit(info, bag, slot) end
    end
  end
end
-- How many in the bags can be posted, and where the first of them lies that is not in use. Not what is bound.
function ns.Postable(id)
  local n, place = 0, nil
  if ns.Bags(id) == 0 then return n end -- planning asks for many items
  eachPostable(function(info, bag, slot)
    if info.itemID ~= id then return end
    n = n + info.stackCount
    place = place or not info.isLocked and ItemLocation:CreateFromBagAndSlot(bag, slot) or nil
  end)
  return n, place
end
-- What can be posted without waiting for mail. The game does not tell what is bound in the bank.
function ns.AtHand(id) return ns.Postable(id) + ns.Bank(id) end
-- Those of them that do not wait to be posted: soulbound ones can be left over while the others are for sale.
function ns.Loose(id) return math.max(0, ns.AtHand(id) - ns.ToPost(id)) end
-- What crafting may use: goods waiting to be posted are not materials.
function ns.Free(id) return math.max(0, ns.Bags(id) - ns.ToPost(id)) end

-- Empty slots of the bags that take an item, counted by one of the game's functions.
local function slots(id)
  local n, kind = 0, C_Item.GetItemFamily(id) or 0
  for bag = 0, NUM_BAG_SLOTS do
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    if family == 0 or bit.band(family or 0, kind) > 0 then n = n + free end
  end
  return n
end
-- The smallest bag that takes everything, how many slots it has, 0 for an empty place, and the slots of all of these.
function ns.SmallestBag()
  local smallest, size, total = nil, math.huge, 0
  for bag = 1, NUM_BAG_SLOTS do
    local n, _, family = C_Container.GetContainerNumSlots(bag), C_Container.GetContainerNumFreeSlots(bag)
    if n == 0 or family == 0 then
      total = total + n
      if n < size then smallest, size = bag, n end
    end
  end
  return smallest, size, total
end
-- Endless while the item is not loaded: better than sending the player to clean up for nothing.
local function stackSize(id) return C_Item.GetItemMaxStackSizeByID(id) or math.huge end
-- How many more fit in the stacks we already have.
local function started(id)
  local stack = stackSize(id)
  return stack < math.huge and -ns.Bags(id) % stack or stack
end
-- How many more of an item fit in the bags. One slot stays empty, or a craft would have no place to go.
-- making: for that craft, which may use it.
function ns.Room(id, making)
  local free = slots(id) - (making and 0 or 1)
  return started(id) + (free > 0 and free * stackSize(id) or 0)
end
-- How many slots the player must free before this many fit.
function ns.SlotsShort(id, count) return math.max(1, math.ceil((count - ns.Room(id)) / stackSize(id))) end
-- True when all of these fit in the bags together. list: { id, qty } each.
function ns.FitAll(list)
  local used = 1 -- the slot that stays empty
  for _, g in ipairs(list) do
    used = used + math.max(0, math.ceil((g.qty - started(g.id)) / stackSize(g.id)))
    if used > math.max(1, slots(g.id)) then return false end
  end
  return true
end
-- What a plan can fill with an item: the empty slots, one kept free as above, and how many fit in each.
function ns.Space(id) return math.max(1, slots(id) - 1), stackSize(id) end
-- What to take first when not everything fits, lowest first: what needs no empty slot, then materials of the best
-- craft, the one we have least of before the others, so that it can be made and gives its room back. Then goods to
-- sell, in the order of the plan.
function ns.Rank(id, count)
  if count <= started(id) then return 0 end
  local lines = ns.Lines()
  for n, l in ipairs(lines) do
    for _, i in ipairs(ns.Planner.Inputs(l)) do
      local covered = ns.Free(id) / (i.qty * l.left)
      if i.id == id and covered < 1 then return n + covered end
    end
  end
  local _, index = ns.Line(id)
  return index and #lines + index or math.huge
end

-- Materials that need not be bought: in the bags, on their way by mail, or in the bank.
local function mailed(id) return ns.char.mail[id] or 0 end
local function beforeBank(id) return ns.Free(id) + mailed(id) end
-- Goods to post that the player put in the bank, and what else is there: only that is material.
local function bankedGoods(id, toPost)
  if toPost <= 0 then return 0 end
  local bank = ns.Bank(id)
  if bank <= 0 then return 0 end
  return math.max(0, math.min(toPost - ns.Postable(id), bank))
end
local function bankedMaterials(id) return ns.Bank(id) - bankedGoods(id, ns.ToPost(id)) end
-- All we have of a bag that is not worn: the game may count worn ones too.
function ns.Unworn(id) return ns.AtHand(id) + mailed(id) end
function ns.Incoming(id) return beforeBank(id) + bankedMaterials(id) end
-- All we have of an item, goods to post too. Not what is on sale, nor auctions returning in the mail.
function ns.Owned(id) return withBank(id) + mailed(id) end
-- Materials still to get. have: what counts as ours, all of the above unless told otherwise.
function ns.Shortages(have)
  ns.Planner.Parts(ns.Lines(), ns.Incoming)
  have = have or ns.Incoming
  local out, seen = ns.Planner.Shortages(ns.Lines(), have), {}
  for _, l in ipairs(ns.Lines()) do -- tools too: one of each, from a vendor, for less than the plan earns
    for _, t in ipairs(l.recipe and l.left > 0 and ns.Sources.MissingTools(l.recipe) or {}) do
      if t.id and not seen[t.id] and have(t.id) <= 0 then
        seen[t.id] = true
        out[#out + 1] = { id = t.id, qty = 1, unit = ns.Sources.VendorPrice(t.id) or 0, limit = ns.char.plan.profit, source = "vendor", tool = true }
      end
    end
  end
  return out
end
-- The most we pay for one of a material, in whole copper as the Auction House asks.
function ns.BuyLimit(s) return math.floor(s.limit) end
-- The added gold at work: buying dearer also raises the recorded cost of goods we already own.
function ns.PurchaseCost(id, qty, total)
  local paid = ns.char.paid[id] or 0
  local unit = total / qty
  return math.max(total, qty * paid) + math.max(0, unit - paid) * ns.Owned(id), math.max(unit, paid)
end
-- What the plan can buy now, from vendors and at the Auction House: { id, qty } each. Not what costs more than it may.
-- Then the first item we cannot pay even one of, and whether the ceiling is what prevents it.
function ns.ToBuy()
  local shops, ah, poor, capped = {}, {}
  local money, room = ns.Core.Spendable()
  local function want(from, id, qty, unit)
    if qty <= 0 then return end
    unit = from == shops and ns.Sources.VendorPrice(id) or unit
    if unit > money then poor = poor or id return end
    if room and ns.PurchaseCost(id, 1, unit) > room then capped = capped or id return end
    from[#from + 1] = { id = id, qty = qty }
  end
  for _, s in ipairs(ns.Shortages()) do
    if s.unit <= s.limit then want(s.source == "vendor" and shops or ah, s.id, s.qty, s.unit) end
  end
  for _, l in ipairs(ns.Lines()) do if ns.Planner.Resells(l) then want(shops, l.output, l.left, l.unitCost) end end
  return shops, ah, poor or capped, not poor and capped ~= nil
end
-- What the plan needs from one place. have: what counts as ours before going there. stock(id): how many are there.
local function toFetch(have, stock)
  local out = {}
  for _, s in ipairs(ns.Shortages(have)) do
    local qty = math.min(s.qty, stock(s.id))
    if qty > 0 then out[#out + 1] = { id = s.id, qty = qty, source = s.source } end
  end
  return out
end
function ns.Returning(id) return (ns.char.returning[id] or 0) + (ns.char.expired[id] or 0) end

-- Materials in the bank, and goods to post that the player put there.
function ns.ToWithdraw()
  local out = toFetch(beforeBank, bankedMaterials)
  for _, l in ipairs(ns.Lines()) do
    local qty = ns.ReadyToPost(l) and bankedGoods(l.output, l.toPost) or 0
    if qty > 0 then out[#out + 1] = { id = l.output, qty = qty, source = "post" } end
  end
  return out
end

-- Goods that are not in the bags or the bank. where: "mail" for purchases on their way, "listed" for our auctions,
-- "returning" and "expired" for cancelled and expired goods in the mail. Never below zero.
function ns.Count(where, id, change)
  local n = (ns.char[where][id] or 0) + change
  ns.char[where][id] = n > 0 and n or nil
end
-- No more than this many are left there.
function ns.CountAtMost(where, id, most) ns.Count(where, id, math.min(0, most - (ns.char[where][id] or 0))) end

-- The most we paid for one of an item, while we have any: old and new ones look the same in the bags.
function ns.Pay(id, unit) ns.char.paid[id] = math.max(ns.char.paid[id] or 0, unit) end
-- That purchase failed: back to what we paid before it, unless something dearer came since.
function ns.Unpay(id, unit, before) if ns.char.paid[id] == unit then ns.char.paid[id] = before end end

-- Gold at work: what we paid for all we can still find, in the bags, the bank, the mail and our auctions.
-- The records of unsold goods know what auctions cost, also cancelled and expired ones: a new plan may forget what we paid.
-- They are found by name: old ones have no item ID.
function ns.AtWork()
  local total = 0
  for id, unit in pairs(ns.char.paid) do total = total + unit * ns.Owned(id) end
  local unsold = {}
  for _, where in ipairs({ "listed", "returning", "expired" }) do
    for id, qty in pairs(ns.char[where]) do unsold[id] = (unsold[id] or 0) + qty end
  end
  for id, qty in pairs(unsold) do
    local name = ns.Name(id)
    local p = ns.char.posted[name]
    if p then total = total + math.min(qty, p.qty) * p.cost / p.qty
    elseif name == ns.LOADING then total = total + qty * (ns.char.paid[id] or 0) end
  end
  return total
end

-- What our recipes need and make: { tools = { [name] = true }, goods = { [id] = true } }.
local function crafting()
  local tools, goods = {}, {}
  for _, r in pairs(ns.char.recipes) do
    goods[r.output] = true
    for _, i in ipairs(r.inputs) do goods[i[1]] = true end
    for _, name in ipairs(r.tools or {}) do tools[name] = true end
  end
  return { tools = tools, goods = goods }
end
-- What to do with something we paid for and the plan does not use, and which step does it: "post", "vendor" or "collect".
-- No step for what the player may have bought for himself: what we neither craft with nor saw at a vendor, or is soulbound.
local WAITS = "Keep it for a better price"
local function advice(id, why, known, unbound)
  if known.tools[ns.Name(id)] then return "Keep it, a tool to craft with" end
  local ours = (known.goods[id] or ns.db.vendor[id]) and not ns.db.never["v" .. id] or nil
  local owned = withBank(id)
  if owned == 0 then return "Collect it at a mailbox", ours and "collect" end
  local vendor, bags = select(11, C_Item.GetItemInfo(id)) or 0, ns.Bags(id)
  if (bags > 0 and unbound(id) or 0) + owned - bags <= ns.ToPost(id) then
    return vendor > 0 and "Soulbound, use it or sell it to a vendor" or "Soulbound, use it or drop it"
  end
  local sale = ns.Sources.Bound(id) == false and ns.Sources.Price(id)
  if not sale then return "Keep it, no price known now" end
  local net = ns.Planner.Net(sale.now)
  local gain = net - ns.char.paid[id]
  if net > vendor and gain > 0 then return "Auction it, " .. ns.Signed(gain, ns.Rounded) .. " each", ours and "post" end
  -- One cheap listing today is no reason to give it away: its usual price must bring less too, and no craft may wait for it.
  if why == ns.Planner.WAITS or math.max(net, ns.Planner.Net(sale.median)) > vendor then return WAITS end
  return "Sell it to a vendor", ours and "vendor"
end

-- Paid materials that these lines do not use, by default those of the plan: { id, qty, why, advice, act } each.
-- Goods to post are not materials. act: the step that deals with it, nil when it stays.
local function leftOver(lines, inMail)
  local out, need = {}, ns.Planner.Needs(lines or ns.Lines())
  local unused = ns.char.plan and ns.char.plan.unused or {}
  for id in pairs(inMail and ns.char.mail or ns.char.paid) do
    local owned = ns.char.paid[id] and withBank(id)
    if owned and (not inMail or owned == 0) then
      local qty = owned + mailed(id) - ns.ToPost(id) - (need[id] and need[id].qty or 0)
      if qty > 0 and not ns.Lesson.Teaches(id) then out[#out + 1] = { id = id, qty = qty, why = unused[id] or "Not in this plan" } end
    end
  end
  local known = out[1] and crafting()
  -- Share one live bag walk within this list only. Callers that act on a single item still read it live.
  local counts
  local function unbound(id)
    if not counts then
      counts = {}
      eachPostable(function(info) counts[info.itemID] = (counts[info.itemID] or 0) + info.stackCount end)
    end
    return counts[id] or 0
  end
  for _, i in ipairs(out) do i.advice, i.act = advice(i.id, i.why, known, unbound) end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

function ns.LeftOver(lines) return leftOver(lines) end

-- Purchases in the mail, before what is in the bank. The player may have bought others for himself.
-- Then returned auctions (back). At the mailbox, only the visible inbox is used.
function ns.ToCollect()
  local out = toFetch(ns.Free, mailed)
  if ns.at.mail then return out end
  -- Only goods that are entirely in the mail can get the collect advice.
  if next(ns.char.mail) then
    for _, i in ipairs(leftOver(nil, true)) do
      if i.act == "collect" then out[#out + 1] = { id = i.id, qty = math.min(i.qty, mailed(i.id)) } end
    end
  end
  for id in pairs(ns.char.returning) do out[#out + 1] = { id = id, qty = ns.Returning(id), back = true } end
  for id, qty in pairs(ns.char.expired) do
    if not ns.char.returning[id] then out[#out + 1] = { id = id, qty = qty, back = true } end
  end
  return out
end
local watches = {} -- bag counts we expect to change, by item: { count, fn }. Several can be on their way

-- One for each item: a new one replaces it. Without an item, all are forgotten. Without fn, only that of this item.
function ns.Watch(id, fn)
  if not id then watches = {} return end
  watches[id] = fn and { count = ns.Bags(id), fn = fn } or nil
end

-- What really entered or left the bags is what counts, not what we asked for.
ns.On("BAG_UPDATE_DELAYED", function()
  local changed = {} -- first, as each fn may start or stop a watch
  for id, w in pairs(watches) do
    local count = ns.Bags(id)
    if count ~= w.count then changed[#changed + 1] = { id = id, watch = w, change = count - w.count } end
    w.count = count
  end
  for _, c in ipairs(changed) do if watches[c.id] == c.watch then securecallfunction(c.watch.fn, c.change) end end
  if ns.at.craft or ns.at.mail then ns.Settle() end
  ns.Refresh()
end)
