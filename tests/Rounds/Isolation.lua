-- A fresh scenario cannot see overrides or addon state from the previous one.
local G = ...
local eq = G.eq

G.start(true)
G.empty, G.unanswered, G.near, G.restored = true, true, "Anvil", true
G.bag[1], OneButtonGoldCharDB.limit = 5, 4000
TomTom, Polestar, ShortestPathForever, TSM_API = {}, {}, {}, {}
C_PlayerInteractionManager = { ClearInteraction = function() end }
CreateFrame("Frame", "OneButtonGoldFixtureFrame")
local tracker = TomTom

G.login()
eq(G.bag[1], 5, "a reload keeps the game world")
eq(OneButtonGoldCharDB.limit, 4000, "a reload keeps saved variables")
eq(TomTom, tracker, "a reload keeps connected addons")
eq(OneButtonGoldFixtureFrame, nil, "a reload removes the previous UI frames")
eq(OneButtonGold_Next, nil, "a reload without UI removes the old binding handler")

G.start()
eq(C_AuctionHouse.HasFullCommoditySearchResults(), true, "a new world has full search results by default")
for _, key in ipairs({ "unanswered", "near", "restored" }) do eq(G[key], nil, "a new world clears " .. key) end
for _, addon in ipairs({ "TomTom", "Polestar", "ShortestPathForever", "TSM_API" }) do
  eq(_G[addon], nil, "a new world clears " .. addon)
end
eq(G.bag[1], nil, "a new world has new bags")
eq(OneButtonGoldCharDB.limit, nil, "a new world has new saved variables")
eq(C_PlayerInteractionManager, nil, "a new world clears a mocked interaction manager")
