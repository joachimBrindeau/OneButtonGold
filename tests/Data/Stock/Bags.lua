-- Exercises bag capacity limits.
local G, S = ...
local eq, has = G.eq, G.has
local text, plan = S.text, S.plan
local C

-- Stock comes from the game, but no bag slots need reading unless banked goods could be reserved for posting.
do
  S.bought()
  local ns, id = G.ns, 5
  local counts, slots = 0, 0
  local itemCount, slotInfo = C_Item.GetItemCount, C_Container.GetContainerItemInfo
  C_Item.GetItemCount = function(...) counts = counts + 1 return itemCount(...) end
  C_Container.GetContainerItemInfo = function(...) slots = slots + 1 return slotInfo(...) end
  S.line().toPost = 0
  G.bag[id], G.bank[id], OneButtonGoldCharDB.mail[id] = 4, 6, 8
  eq(ns.Owned(id), 18, "all paid goods, no matter where they are")
  eq(counts, 1, "owned uses the inclusive game count once")
  eq(ns.Incoming(id), 18, "nothing reserved for posting")
  eq(slots, 0, "no slot read for an item without goods to post")
  S.line().toPost, G.bank[id], G.bound[id] = 5, 0, 2
  eq(ns.Incoming(id), 8, "the posted stock is not a crafting reagent")
  eq(slots, 0, "no slot read when there is no banked stock")
  G.bank[id] = 6
  eq(ns.Incoming(id), 11, "two postable in bags and three reserved in the bank")
  G.bound[id] = 0
  eq(ns.Incoming(id), 13, "binding and bank counts are read live, even before a bag event")
end

-- Bag space: what does not fit waits, and one slot stays empty for crafting.
do
  G.start() local R = G.ns.Room
  G.stack, G.slots = 20, 3 eq(R(1), 40, "two slots, one stays empty") eq(R(1, true), 60, "for a craft all three") G.bag[1] = 25 eq(R(1), 55, "and a started stack") G.slots = 0 eq(R(1), 15, "only that") G.bag[1] = 40 eq(R(1), 0, "full") G.family[1] = 32 eq(R(1), 700, "herb bags take herbs") G.family[1] = 8 eq(R(1), 0, "and nothing else")
  C_Item.GetItemMaxStackSizeByID = function() end eq(R(2), math.huge, "never loaded: no false alarm")
  G.start() G.stack, G.slots = 20, 3 local free, stack = G.ns.Space(1) eq(free, 2, "one slot stays empty") eq(stack, 20, "in each") G.slots = 0 eq(G.ns.Space(1), 1, "full bags: never nothing")
  C = G.start() G.goods = { { id = 5, price = 50, stock = -1 } } G.scan = { ["5"] = 1000 } G.market[5] = { { 1000, 50 } } plan() G.stack, G.slots = 20, 3
  local step = C.NextStep() has(step.text, "Buy 40 Item5") eq(step.about, "Your bags have room for 40 of 100", "says why") C.Run() G.slots = 1 eq(text(), "Go to the Auction House to post", "the vendor cannot help now")
end

do -- two started stacks each have room of their own
  G.start() G.stack, G.slots, G.bag[1] = 20, 0, 15
  C_Container.GetContainerItemInfo = function(bag, slot)
    local n = bag == 0 and ({ 6, 9 })[slot]
    return n and { itemID = 1, stackCount = n, isBound = slot == 2 } or nil
  end
  eq(G.ns.Room(1), 25, "14 more in one and 11 in the other") eq(G.ns.FitAll({ { id = 1, qty = 25 } }), true, "without an empty slot")
  eq(G.ns.Postable(1), 6, "what is bound still cannot be posted")
end

-- Cancelled goods wait in the mail while the bags are nearly full of goods to post.
do
  S.bought() G.stack, G.slots, G.bag[5], S.line().toPost = 20, 0, 95, 95 OneButtonGoldCharDB.returning = { [5] = 60 }
  eq(text(), "Go to the Auction House to post", "room for 5 of 60: posting makes room first")
  G.slots = 4 eq(text(), "Go to the Auction House to post", "also with room for all of them")
  G.slots, S.line().toPost = 0, 0 has(text(), "Collect your returned goods", "nothing to post: a mail may still fit")
  S.bought() G.stack, G.slots = 20, 2 OneButtonGoldCharDB.returning = { [6] = 20, [7] = 20 }
  eq(text(), "Go to the Auction House to post", "each of them fits, but not both")
  G.slots = 3 eq(text(), "Go to the Auction House to post", "nor when both fit")
  S.two() G.fire("MERCHANT_CLOSED") G.stack, G.slots, G.bag[5], G.bank[1], G.bank[2] = 20, 2, 20, 20, 20
  S.find(5).left, S.find(5).toPost, S.find(3).left = 0, 20, 10
  eq(text(), "Go to the Auction House to post", "the same for the bank") G.slots = 3 has(text(), "from your bank", "both materials fit")
end

do
  G.start() G.stack, G.slots = 20, 2 G.inbox = { { kind = "expired", id = 5, n = 4 }, { kind = "expired", id = 6, n = 60 } } G.openMail() G.deliver()
  eq(G.bag[5], 4, "takes what fits") eq(#G.inbox, 1, "leaves what does not") eq(text(), "Free 2 bag slots", "and says so")
  G.closeMail() S.planCraft() G.bag[2], OneButtonGoldCharDB.mail[1] = 100, 200
  eq(text(), "Free 2 bag slots", "not back to the mailbox before there is room") G.slots = 4 has(text(), "Collect your purchases") G.fire("MAIL_SHOW") has(text(), "Collect 1 auction mail")
end

do -- vendor goods that do not all fit: fill the bags, then go to the Auction House once
  G.start() local short = G.ns.Shortages
  local function buys(unit) G.ns.Shortages = function() return { { id = 1, qty = 1, unit = unit, limit = 50, source = "ah" } } end return #select(2, G.ns.ToBuy()) end
  eq(buys(50), 1, "bought at our limit") eq(buys(51), 0, "not above it") G.ns.Shortages = short
  S.two() G.fire("MERCHANT_CLOSED") S.find(5).toPost, G.bag[5], G.bag[1] = 20, 20, 1000
  G.stack, G.slots = 100, 2 has(text(), "from Trader Bob", "room for one of two: fills the bags first")
  G.slots = 1 eq(text(), "Go to the Auction House to post", "no trip to top up a started stack")
  G.slots = 20 has(text(), "from Trader Bob", "room for both")
  G.slots, S.find(5).toPost = 2, 0 has(text(), "from Trader Bob", "nothing to post: buys what fits")
end

do -- herb bags have 36 free slots here, the backpack 2
  G.start() G.stack, G.slots, G.family[1] = 20, 2, 32
  local herb, other = { id = 1, qty = 40 }, { id = 2, qty = 20 }
  eq(G.ns.FitAll({ herb, other }), true, "herbs leave the backpack alone") eq(G.ns.FitAll({ other, herb }), true, "in any order")
  eq(G.ns.FitAll({ other, { id = 3, qty = 20 } }), false, "one slot stays empty")
end

do -- a bank withdrawal or mail run can contain two groups of the same item
  G.start() G.stack, G.slots, G.bag[2] = 20, 1, 15
  local list = { { id = 2, qty = 4 }, { id = 2, qty = 4 } }
  eq(G.ns.FitAll(list), false, "two deliveries cannot both use the same five stack spaces")
  G.slots = 2 eq(G.ns.FitAll(list), true, "one slot for the rest and one kept free")
end

do -- the first empty slot that takes any goods
  G.start() G.bag[1], G.worn[1] = 5, 16
  C_Container.GetContainerNumFreeSlots = function(b) return b == 2 and 9 or b < 2 and 4 or 0, b == 2 and 32 or 0 end
  local function at(outside) local bag, slot = G.ns.EmptySlot(outside) return bag and bag .. ":" .. slot end
  eq(at(), "0:2", "after the goods in the backpack") eq(at(0), "1:1", "in another bag")
  C_Container.GetContainerFreeSlots = function() return { 5, 2, 4 } end
  eq(at(), "0:2", "the lowest free slot, independent of the order the game lists them")
  C_Container.GetContainerNumFreeSlots = function(b) return b == 2 and 9 or 0, b == 2 and 32 or 0 end
  eq(at(), nil, "a herb bag does not take all goods")
end
