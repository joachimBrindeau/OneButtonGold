-- Exercises larger bags: found, valued, bought or kept, then worn.
local G, S = ...
local eq, has, text, phase = G.eq, G.has, S.text, S.phase

-- Bag 9 has 16 slots. We wear one of 6 in place 2, and the plan needs several loads.
local function world(change)
  local C = S.two()
  G.bags[9], G.worn, G.scan["9"] = 16, { [1] = 10, [2] = 6 }, 300
  G.stack, G.slots = 5, 2
  if change then change() end
  OneButtonGoldDB.prices[G.ns.market][9] = G.scan["9"] and { now = 300, day = 0, listed = 50, lows = {} } or nil -- a scan found it. G.scan tells its price
  S.drop() S.plan() G.frameEnds(3) C.MakePlan() G.frameEnds(3)
  local learn = phase("learn")
  return learn and learn[1].learn, C
end

eq(world(function() G.scan["9"] = nil end), nil, "a bag that no known way leads to")
do -- one for a single kind of goods does not take ours
  local instant
  eq(world(function()
    instant = C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant = function(id) if id == 9 then return 9, nil, "Herb Bag", nil, nil, 1, 2 end return instant(id) end
  end), nil, "a herb bag")
end
local l = world()
eq(l.slots, 10, "more than the smallest") eq(l.cost, 300, "its price") eq(l.from, "ah", "where") eq(l.gain * 10 > l.cost, true, "repays its cost")
do -- Several can be worth it, also when we have one already. It is told right away, so that one visit is enough.
  local function offered() local n = 0 for _, i in ipairs(phase("learn") or {}) do if i.learn.item == 9 then n = n + 1 end end return n end
  world() eq(offered(), 2, "one for each smaller bag")
  world(function() G.bag[9] = 1 end)
  local learn, W = OneButtonGoldCharDB.learn, G.ns.Worthwhile
  eq(offered(), 2, "one to wear and one to buy") eq(learn[1].from .. learn[2].from, "bagsah", "in this order")
  eq(W.Owned(learn[1]), true, "we have the first") eq(W.Owned(learn[2]), false, "but not the second")
  G.bag[9] = 2 eq(W.Owned(learn[2]), true, "until it is bought too")
  W.Skip(learn[1]) eq(offered(), 0, "the next ones count on the first")
  -- Both are bought in the same visit, each at its price then.
  world(function() G.items[9] = true end)
  G.market[9] = { { 300, 1 }, { 310, 1 } }
  G.fire("MERCHANT_CLOSED") G.fire("AUCTION_HOUSE_SHOW") for _ = 1, 3 do G.second() G.frameEnds() end
  C_AuctionHouse.GetAuctionInfoByID = function() return { itemKey = { itemID = 9 } } end
  local function offer() for _ = 1, 3 do local step = G.ns.Lesson.Here() if step and step.text:find("^Buy ") then return step end G.results(9) end end
  local step = offer() eq(step and step.text, "Buy 1 Item9, 300c", "the first") step.run()
  table.remove(G.market[9], 1) G.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 901) eq(OneButtonGoldCharDB.mail[9], 1, "on its way")
  step = offer() eq(step and step.text, "Buy 1 Item9, 310c", "then the second, without leaving")
end
do -- It is found by the same ways as a recipe: each has its place and stop, and one that failed gives way to the next.
  local first = world()
  eq(first.stop, "ahAuction House", "its stop") eq(first.seconds > 0, true, "and its time")
  local Src = G.ns.Sources
  Src.Close(first, "Gone") eq(Src.Closed(first), "Gone", "remembered for the bag")
end
do -- A bag that the plan only makes as a part has no price: it is not one the plan sells.
  world()
  local part = { output = 9, part = true, recipe = 77, left = 1, yield = 1 }
  local from
  for _, o in ipairs(G.ns.Worthwhile.Options({ lines = { part } }, function(look) return look() end)) do if o.learn.item == 9 then from = o.learn.from end end
  eq(from, "ah", "bought, not taken from the plan")
end
do -- A dearer copy also raises what the one we own cost: both count under the limit on gold at work.
  world(function() G.bag[9], OneButtonGoldCharDB.paid[9] = 1, 300 end)
  G.goods = { { id = 9, price = 310, stock = -1 } } G.fire("MERCHANT_SHOW")
  local work = G.ns.AtWork()
  OneButtonGoldCharDB.limit = work + 315 eq(G.ns.Merchant.Lesson(9, 1000), nil, "320c would pass the limit")
  OneButtonGoldCharDB.limit = work + 320 eq(G.ns.Merchant.Lesson(9, 1000) ~= nil, true, "offered when it fits")
  G.fire("MERCHANT_CLOSED")
end
eq(world(function() G.worn = { 16, 16, 16, 16 } end), nil, "no larger than ours")
eq(world(function() G.slots = 1000 end), nil, "all fits already")
eq(world(function() G.scan["9"] = 1e8 end), nil, "too dear")
eq(world(function() OneButtonGoldDB.never.b9 = true end), nil, "never suggest")
eq(world(function() C_TooltipInfo.GetItemByID = function() end end), nil, "still loading")
eq(world(function() G.worn[3] = 0 end).slots, 16, "an empty place counts in full")

-- One in the bags is worn by a click, in place of the smallest, and is no longer for sale.
local C
l, C = world(function() G.bag[9] = 1 end)
eq(l.from, "bags", "ours already") eq(l.cost, 285, "what selling it would bring")
G.fire("MERCHANT_CLOSED") eq(text(), "Equip Item9") has(C.NextStep().about, "10 more bag slots")
G.combat = true C.Run() eq(G.worn[2], 6, "not in combat") G.combat = nil
C.Run() eq(G.worn[2], 16, "in place of the smallest") eq(G.worn[1], 10, "no other") eq(G.bag[9], 0, "worn")
G.frameEnds() eq(text():find("Equip"), nil, "done") eq(phase("learn")[1].learn.slots, 6, "the next one would replace the bag of 10")

do -- A bag we bought, skipped before it is worn.
  _, C = world(function() G.bag[9], OneButtonGoldCharDB.paid[9], OneButtonGoldDB.vendor[9] = 1, 100, { price = 100, who = "Trader Bob" } end)
  G.fire("MERCHANT_CLOSED") eq(text(), "Equip Item9") C.SkipItem(C.NextStep().skip) eq(text():find("Equip"), nil, "skipped this time")
  eq(G.ns.Worthwhile.Teaches(9), true, "but still no goods to sell") C.MakePlan() G.frameEnds(3)
  eq(G.ns.Line(9), nil, "so the next plan does not post it") eq(text(), "Equip Item9", "and offers it again")
end

do -- One in the mail, when the player skipped the trip to the mailbox.
  _, C = world(function() OneButtonGoldCharDB.mail[9], OneButtonGoldCharDB.coming = 1, true end) G.fire("MERCHANT_CLOSED")
  local function away() local step = G.ns.Lesson.Away() return step and step.text or "" end
  has(away(), "at a mailbox") C.Pass("mail") eq(away():find("mailbox"), nil, "no trip there for the bag either")
end

do -- One that lies in the bag it replaces is first moved out of it, with the same click.
  _, C = world(function() G.bag[9], G.lies[9], G.worn[2], NUM_TOTAL_EQUIPPED_BAG_SLOTS = 1, 2, 9, 4 end)
  G.fire("MERCHANT_CLOSED") eq(text(), "Equip Item9", "found in the bag it replaces")
  G.slots = 0 C.Run() eq(G.worn[2], 9, "no room to move it") eq(G.lies[9], 2, "so it stays")
  G.slots = 2 C.Run() eq(G.lies[9], 0, "moved to the backpack") eq(G.worn[2], 16, "then worn")
end

-- One the plan makes costs what selling it would bring. It is worn once made, and no longer waits to be posted.
l, C = world(function() G.bags[3], G.stack, G.slots, G.scan["9"] = 16, 20, 20, nil end)
eq(l.item, 3, "made by the plan") eq(l.from, "craft", "nothing to buy") eq(l.cost, G.ns.Planner.Net(S.find(3).price), "what selling it would bring")
G.fire("MERCHANT_CLOSED") eq(text():find("Equip"), nil, "not made yet")
S.find(3).toPost = 1 G.add(3, 1) eq(text(), "Equip Item3")
C.Run() eq(G.worn[2], 16, "worn") eq(G.ns.ToPost(3), 0, "not for sale")
