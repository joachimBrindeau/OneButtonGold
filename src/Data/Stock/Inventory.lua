-- Counts the goods we have, and the room for more.
local _, ns = ...

function ns.Bags(id) return C_Item.GetItemCount(id) end

-- In the bags and the bank. Counted as TradeSkillMaster does: other combinations of these arguments give wrong numbers.
function ns.Stored(id) return C_Item.GetItemCount(id, true, false, true, false) end
function ns.Bank(id) return ns.Stored(id) - ns.Bags(id) end
local function eachIn(bag, visit)
  for slot = 1, C_Container.GetContainerNumSlots(bag) do
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if info then visit(info, bag, slot) end
  end
end
-- The native slot data of each stack in the bags.
function ns.EachStack(visit) for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS do eachIn(bag, visit) end end
-- Whether an item is worn or in the bags, not in the bank.
function ns.Carried(loc) return loc:IsEquipmentSlot() or loc:GetBagAndSlot() <= NUM_TOTAL_EQUIPPED_BAG_SLOTS end
-- The same for the bank, which the game tells only while it is open.
function ns.EachBankStack(visit)
  for _, bag in ipairs(C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)) do eachIn(bag, visit) end
end
-- Only those that are not bound, which nothing else tells.
function ns.EachPostable(visit)
  ns.EachStack(function(info, bag, slot) if not info.isBound then visit(info, bag, slot) end end)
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

-- Visits each bag that goods can go in: its number, its empty slots, what it takes, and all its slots, 0 for an empty place.
-- family: 0 when it takes everything, nil for an empty place.
local function eachBag(visit)
  for bag = 0, NUM_BAG_SLOTS do
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    visit(bag, free, family, C_Container.GetContainerNumSlots(bag))
  end
end
-- Whether a bag of this family takes an item of that kind.
local function takes(family, kind) return family == 0 or bit.band(family or 0, kind) > 0 end
local familyOf = ns.Fact(function(id) return C_Item.GetItemFamily(id) end)
-- Empty slots of the bags that take an item, counted by one of the game's functions.
local function slots(id)
  local n, kind = 0, familyOf(id) or 0
  eachBag(function(_, free, family) if takes(family, kind) then n = n + free end end)
  return n
end
-- The bag and slot of the first empty slot for any goods. outside: a bag to leave out, nil for none.
function ns.EmptySlot(outside)
  for bag = 0, NUM_BAG_SLOTS do
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    if bag ~= outside and family == 0 and free > 0 then
      local empty = C_Container.GetContainerFreeSlots(bag)
      if empty and empty[1] then return bag, math.min(unpack(empty)) end
    end
  end
end
-- The smallest bag that takes everything, how many slots it has, 0 for an empty place, the slots of all of these, and
-- how many each has, smallest first.
function ns.SmallestBag()
  local smallest, size, total, sizes = nil, math.huge, 0, {}
  eachBag(function(bag, _, family, n)
    if bag == 0 or n > 0 and family ~= 0 then return end -- nothing replaces the backpack
    total, sizes[#sizes + 1] = total + n, n
    if n < size then smallest, size = bag, n end
  end)
  table.sort(sizes)
  return smallest, size, total, sizes
end
-- The most that one stack holds. Endless while the item is not loaded: better than sending the player to clean up for nothing.
local stackOf = ns.Fact(function(id) return C_Item.GetItemMaxStackSizeByID(id) end)
function ns.FullStack(id) return stackOf(id) or math.huge end
-- How many more fit in the stacks we already have.
function ns.InStacks(id)
  local n, stack = 0, ns.FullStack(id)
  if stack == math.huge then return stack end
  if ns.Bags(id) == 0 then return n end -- planning asks for many items
  ns.EachStack(function(info) if info.itemID == id then n = n + -info.stackCount % stack end end)
  return n
end
-- How many more of an item fit in the bags. One slot stays empty, or a craft would have no place to go.
-- making: for that craft, which may use it.
function ns.Room(id, making)
  local free = slots(id) - (making and 0 or 1)
  return ns.InStacks(id) + (free > 0 and free * ns.FullStack(id) or 0)
end
-- How many slots the player must free before this many fit.
function ns.SlotsShort(id, count) return math.max(1, math.ceil((count - ns.Room(id)) / ns.FullStack(id))) end
-- True when all of these fit in the bags together. list: { id, qty } each.
function ns.FitAll(list)
  local general, special = 0, {} -- free slots for everything, and of the bags that take only some goods
  eachBag(function(_, free, family)
    if family == 0 then general = general + free else special[#special + 1] = { free = free, family = family } end
  end)
  local qty = {}
  for _, g in ipairs(list) do qty[g.id] = (qty[g.id] or 0) + g.qty end
  for _, g in ipairs(list) do
    local id = g.id
    if qty[id] then
      local stack, kind = ns.FullStack(id), familyOf(id) or 0
      local need = stack < math.huge and math.max(0, math.ceil((qty[id] - ns.InStacks(id)) / stack)) or 0
      qty[id] = nil
      for _, bag in ipairs(special) do
        local n = takes(bag.family, kind) and math.min(need, bag.free) or 0
        need, bag.free = need - n, bag.free - n
      end
      general = general - need
      if need > 0 and general < 1 then return false end -- one slot stays empty
    end
  end
  return true
end
-- What a plan can fill with an item: the empty slots, one kept free as above, and how many fit in each.
function ns.Space(id) return math.max(1, slots(id) - 1), ns.FullStack(id) end

-- Purchases on their way by mail.
function ns.Mailed(id) return ns.char.mail[id] or 0 end
-- In our auctions.
function ns.Listed(id) return ns.char.listed[id] or 0 end
-- All we have of a bag that is not worn: the game may count worn ones too.
function ns.Unworn(id) return ns.AtHand(id) + ns.Mailed(id) end
-- All we have of an item, goods to post too. Not what is on sale, nor auctions returning in the mail.
function ns.Owned(id) return ns.Stored(id) + ns.Mailed(id) end
function ns.Returning(id) return (ns.char.returning[id] or 0) + (ns.char.expired[id] or 0) end
-- What we posted that has not sold: in our auctions, or returning.
function ns.Unsold(id) return ns.Listed(id) + ns.Returning(id) end

-- Goods that are not in the bags or the bank. where: "mail" for purchases on their way, "listed" for our auctions,
-- "returning" and "expired" for cancelled and expired goods in the mail. Never below zero.
function ns.Count(where, id, change)
  local n = (ns.char[where][id] or 0) + change
  ns.char[where][id] = n > 0 and n or nil
end
-- No more than this many are left there.
function ns.CountAtMost(where, id, most) ns.Count(where, id, math.min(0, most - (ns.char[where][id] or 0))) end

local watches = {} -- bag counts we expect to change, by item: { count, post, sell, back, buy }, a function for each kind that waits
local KINDS = { "post", "sell", "back", "buy" } -- who is told first: a purchase takes what the others do not know

-- One of each kind for an item: a new one replaces it. Without an item, all are forgotten. Without fn, only that one.
-- kind: "buy" when not given. fn: returns how much of the change was its own, so that the next kind is told only the rest.
function ns.Watch(id, fn, kind)
  if not id then watches = {} return end
  local w = watches[id] or { count = ns.Bags(id) }
  w[kind or "buy"] = fn
  watches[id] = (w.post or w.sell or w.back or w.buy) and w or nil
end

-- What really entered or left the bags is what counts, not what we asked for.
ns.On("BAG_UPDATE_DELAYED", function()
  local changed = {} -- first, as each fn may start or stop a watch
  for id, w in pairs(watches) do
    local count = ns.Bags(id)
    if count ~= w.count then changed[#changed + 1] = { id = id, watch = w, change = count - w.count } end
    w.count = count
  end
  for _, c in ipairs(changed) do
    for _, kind in ipairs(KINDS) do
      local fn = watches[c.id] == c.watch and c.change ~= 0 and c.watch[kind]
      if fn then c.change = c.change - (securecallfunction(fn, c.change) or 0) end
    end
  end
  if ns.at.craft or ns.at.mail then ns.Settle() end
  ns.Refresh()
end)
