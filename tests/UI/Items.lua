-- Exercises item names while the game loads them.
local G, S = ...
local eq, has = G.eq, G.has
local text, said = S.text, S.said
local C

-- Item names the game has not loaded yet.
do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  local missing, requests, name = { [1] = true, [2] = true }, {}, C_Item.GetItemNameByID
  C_Item.GetItemNameByID = function(id) return not missing[id] and name(id) or nil end
  C_Item.RequestLoadItemDataByID = function(id) requests[id] = (requests[id] or 0) + 1 end
  OneButtonGoldFrame:Show() G.fire("PLAYER_MONEY") has(OneButtonGoldFrame.go.text, "Loading...") eq(requests[2], 1, "asked for once")
  missing[2] = nil G.fire("ITEM_DATA_LOAD_RESULT", 999, true) G.frameEnds() has(OneButtonGoldFrame.go.text, "Loading...") -- not ours
  G.fire("ITEM_DATA_LOAD_RESULT", 2, true) G.frameEnds() has(OneButtonGoldFrame.go.text, "Item2")
  G.bag[2] = 100 G.fire("AUCTION_HOUSE_SHOW") G.shopped = nil G.ns.Auction.Shop() eq(G.shopped, nil, "no search for a placeholder") eq(said("still loading"), true, "says why")
  G.ns.Name(1) G.fire("ITEM_DATA_LOAD_RESULT", 1, false) G.frameEnds() eq(G.ns.Name(1), "item 1", "the game does not know it") eq(requests[1], 1, "not asked for ever")
  missing[1] = nil G.ns.Auction.Shop() eq(G.shopped[1].searchString, "Item1", "searched by its real name")
  G.fire("AUCTION_HOUSE_CLOSED") missing[5] = true G.inbox = { { kind = "expired", id = 5, n = 4 } } G.fire("MAIL_SHOW")
  eq(text() ~= "Collect 1 auction mail", true, "returned goods without a name wait")
  missing[5] = nil G.fire("ITEM_DATA_LOAD_RESULT", 5, true) G.frameEnds() eq(OneButtonGoldFrame.go.text, "Collect 1 auction mail", "until it is known")
  C.Run() G.deliver() eq(OneButtonGoldDB.sales.PvP.Item5.expired, 4, "recorded by its real name") eq(OneButtonGoldDB.sales.PvP["Loading..."], nil, "never by the placeholder")
end
