-- Counts the goods we have, and the room for more.
local _, ns = ...

function ns.Bags(id) return C_Item.GetItemCount(id) or 0 end

-- In the bags and the bank. Counted as TradeSkillMaster does: other combinations of these arguments give wrong numbers.
function ns.Stored(id) return C_Item.GetItemCount(id, true, false, true, false) or 0 end
function ns.Bank(id) return ns.Stored(id) - ns.Bags(id) end
-- Visit the native slot data: only it says whether each stack is bound.
function ns.EachPostable(visit)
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
  ns.EachPostable(function(info, bag, slot)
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
function ns.InStacks(id)
  local stack = stackSize(id)
  return stack < math.huge and -ns.Bags(id) % stack or stack
end
-- How many more of an item fit in the bags. One slot stays empty, or a craft would have no place to go.
-- making: for that craft, which may use it.
function ns.Room(id, making)
  local free = slots(id) - (making and 0 or 1)
  return ns.InStacks(id) + (free > 0 and free * stackSize(id) or 0)
end
-- How many slots the player must free before this many fit.
function ns.SlotsShort(id, count) return math.max(1, math.ceil((count - ns.Room(id)) / stackSize(id))) end
-- True when all of these fit in the bags together. list: { id, qty } each.
function ns.FitAll(list)
  local used = 1 -- the slot that stays empty
  for _, g in ipairs(list) do
    used = used + math.max(0, math.ceil((g.qty - ns.InStacks(g.id)) / stackSize(g.id)))
    if used > math.max(1, slots(g.id)) then return false end
  end
  return true
end
-- What a plan can fill with an item: the empty slots, one kept free as above, and how many fit in each.
function ns.Space(id) return math.max(1, slots(id) - 1), stackSize(id) end

-- Materials that need not be bought: in the bags, on their way by mail, or in the bank.
function ns.Mailed(id) return ns.char.mail[id] or 0 end
function ns.Arriving(id) return ns.Free(id) + ns.Mailed(id) end
-- Goods to post that the player put in the bank, and what else is there: only that is material.
function ns.BankedGoods(id, toPost)
  if toPost <= 0 then return 0 end
  local bank = ns.Bank(id)
  if bank <= 0 then return 0 end
  return math.max(0, math.min(toPost - ns.Postable(id), bank))
end
function ns.BankedMaterials(id) return ns.Bank(id) - ns.BankedGoods(id, ns.ToPost(id)) end
-- All we have of a bag that is not worn: the game may count worn ones too.
function ns.Unworn(id) return ns.AtHand(id) + ns.Mailed(id) end
function ns.Incoming(id) return ns.Arriving(id) + ns.BankedMaterials(id) end
-- All we have of an item, goods to post too. Not what is on sale, nor auctions returning in the mail.
function ns.Owned(id) return ns.Stored(id) + ns.Mailed(id) end
function ns.Returning(id) return (ns.char.returning[id] or 0) + (ns.char.expired[id] or 0) end

-- Goods that are not in the bags or the bank. where: "mail" for purchases on their way, "listed" for our auctions,
-- "returning" and "expired" for cancelled and expired goods in the mail. Never below zero.
function ns.Count(where, id, change)
  local n = (ns.char[where][id] or 0) + change
  ns.char[where][id] = n > 0 and n or nil
end
-- No more than this many are left there.
function ns.CountAtMost(where, id, most) ns.Count(where, id, math.min(0, most - (ns.char[where][id] or 0))) end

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
