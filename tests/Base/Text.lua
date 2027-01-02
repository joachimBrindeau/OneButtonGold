-- Exercises item names while the game loads them.
local G, S = ...
local eq, has = G.eq, G.has
local text = S.text
local C

-- Item names the game has not loaded yet.
do
  C = G.start(true) S.planCraft()
  local missing, requests, name = { [1] = true, [2] = true }, {}, C_Item.GetItemNameByID
  C_Item.GetItemNameByID = function(id) return not missing[id] and name(id) or nil end
  C_Item.RequestLoadItemDataByID = function(id) requests[id] = (requests[id] or 0) + 1 end
  OneButtonGoldFrame:Show() G.fire("PLAYER_MONEY") has(OneButtonGoldFrame.go.text, "Loading...") eq(requests[2], 1, "asked for once")
  missing[2] = nil G.fire("ITEM_DATA_LOAD_RESULT", 999, true) G.frameEnds() has(OneButtonGoldFrame.go.text, "Loading...") -- not ours
  G.fire("ITEM_DATA_LOAD_RESULT", 2, true) G.frameEnds() has(OneButtonGoldFrame.go.text, "Item2")
  G.bag[2] = 100 G.fire("AUCTION_HOUSE_SHOW")
  G.ns.Name(1) G.fire("ITEM_DATA_LOAD_RESULT", 1, false) G.frameEnds() eq(G.ns.Name(1), "item 1", "the game does not know it") eq(requests[1], 1, "not asked for ever")
  missing[1] = nil
  G.fire("AUCTION_HOUSE_CLOSED") missing[5] = true G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_SHOW")
  eq(text() ~= "Collect 1 auction mail", true, "returned goods without a name wait")
  missing[5] = nil G.fire("ITEM_DATA_LOAD_RESULT", 5, true) G.frameEnds() eq(OneButtonGoldFrame.go.text, "Collect 1 auction mail", "until it is known")
  C.Run() G.deliver() eq(OneButtonGoldDB.sales["PvP Horde"].Item5.expired, 4, "recorded by its real name") eq(OneButtonGoldDB.sales["PvP Horde"]["Loading..."], nil, "never by the placeholder")
end
-- The name and the facts of an item share one answer of the game.
do
  G.start() local S, asked, name = G.ns.Sources, 0, C_Item.GetItemNameByID
  C_Item.GetItemNameByID = function(id) return id ~= 9 and name(id) or nil end
  C_Item.RequestLoadItemDataByID = function() asked = asked + 1 end
  S.RequestItem(9) eq(G.ns.Name(9), G.ns.LOADING, "waits for the same answer") eq(asked, 1, "asked once for both")
  G.clock = G.clock + G.ns.ANSWER S.RequestItem(9) eq(asked, 2, "asked again when no answer came")
  G.fire("ITEM_DATA_LOAD_RESULT", 9, false) eq(G.ns.Absent(9), true, "the game does not have it") eq(G.ns.Name(9), "item 9", "both know it")
  S.loading = false S.RequestItem(9) eq(asked, 2, "never asked again") eq(S.loading, false, "nor waited for")
end

do -- The game can drop an item again after it loaded: what we read then stays, and the rest is asked for again soon.
  G.start() local S, asked, info, there = G.ns.Sources, 0, C_Item.GetItemInfo, false
  C_Item.GetItemInfo = function(id) if id ~= 9 or there then return info(id) end end
  C_Item.RequestLoadItemDataByID = function() asked = asked + 1 end
  eq(S.Sellable(9), false, "not known yet") eq(asked, 1, "asked for")
  there = true G.fire("ITEM_DATA_LOAD_RESULT", 9, true) there = false
  S.loading = false eq(S.Sellable(9), true, "known although dropped since") eq(S.loading, false, "nothing to wait for") eq(asked, 1, "nor to ask")
  S.RequestItem(9) eq(asked, 1, "not at once: each answer draws again")
  G.clock = G.clock + 1 S.RequestItem(9) eq(asked, 2, "other facts are asked for again") S.RequestItem(9) eq(asked, 2, "once, until the answer")
  C_Item.GetItemInfo = info
end

do -- The same for all that never changes: a plan that waits for it again would ask for thousands of items each time.
  G.start() local ns, S, asked, there = G.ns, G.ns.Sources, 0, false
  for _, read in ipairs({ "GetItemInfo", "GetItemNameByID", "GetItemMaxStackSizeByID", "GetItemFamily", "GetItemQualityByID" }) do
    local now = C_Item[read]
    C_Item[read] = function(id) if id ~= 9 or there then return now(id) end end
  end
  local tip, instant = C_TooltipInfo.GetItemByID, C_Item.GetItemInfoInstant
  C_TooltipInfo.GetItemByID = function(id) if id ~= 9 or there then return tip(id) end end
  C_Item.GetItemInfoInstant = function(id) if id == 9 then return 9, nil, nil, nil, nil, Enum.ItemClass.Recipe end return instant(id) end
  C_Item.RequestLoadItemDataByID = function() asked = asked + 1 end
  G.requires, G.stack, G.slots, G.family[9], G.quality[9], G.bag[9] = "Requires Tailoring (200)", 20, 3, 32, 0, 1
  eq(ns.Name(9), ns.LOADING, "no name yet") eq(S.VendorPays(9), nil, "nor what a vendor pays") eq(ns.FullStack(9), math.huge, "nor its stacks") eq(asked, 1, "asked once")
  there = true G.fire("ITEM_DATA_LOAD_RESULT", 9, true) there = false
  S.loading = false
  eq(ns.Name(9), "Item9", "its name") eq(S.VendorPays(9), 25, "what a vendor pays") eq(ns.FullStack(9), 20, "its stacks") eq(ns.Room(9), 779, "the bags it fits in")
  eq(S.SkillFor(9, { Tailoring = 300 }), 200, "what its tooltip says")
  OneButtonGoldCharDB.mode, OneButtonGoldCharDB.banked = "cleaner", {} ns.LookAgain()
  eq(ns.PlanVendorable(9), 1, "and that it may go") eq(ns.LeftOver()[1].act, "vendor", "to a vendor, as it is poor")
  eq(S.loading, false, "nothing to wait for") eq(asked, 1, "nor to ask again")
end

do -- facts that come late are drawn too, also when the name was known all along
  G.start(true) G.frameEnds(3) local ns = G.ns
  local drawn, refresh = 0, ns.Refresh
  ns.Refresh = function() drawn = drawn + 1 refresh() end
  local function answer(id, ok) drawn = 0 G.fire("ITEM_DATA_LOAD_RESULT", id, ok) G.frameEnds() return drawn > 0 end
  eq(answer(8, true), false, "nothing of ours waits for it")
  ns.AskItem(8) eq(answer(8, true), true, "what we asked for is drawn again") eq(answer(8, true), false, "once")
  ns.AskItem(8) eq(answer(8, false), true, "also when the game does not have it")
end

do -- times: a minute at least, unless every second counts
  G.start() local time, asked = SecondsToTime, nil
  SecondsToTime = function(seconds, noSeconds, _, units) asked = { seconds, noSeconds, units } return "" end
  local function told(...) G.ns.Duration(...) return ("%d %s %d"):format(asked[1], tostring(asked[2]), asked[3]) end
  eq(told(20), "60 true 2", "never less than a minute") eq(told(20, "rough"), "90 true 1", "only the largest unit")
  eq(told(20, "exact"), "20 false 2", "seconds too") eq(told(60, "exact"), "60 true 2", "but not from a minute on") eq(told(4000), "4000 true 2", "as long as it is")
  SecondsToTime = time
end
