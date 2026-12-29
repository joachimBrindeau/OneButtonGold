local G = ...
local eq = G.eq

local C = G.start()
local ns = G.ns
local function quest(id, qty)
  ns.Exchanges.Add({ id = "q" .. id, by = { quest = id }, takes = { { { key = "i1", qty = qty } } } })
end

quest(10, 3)
quest(11, 5)
G.questLog[10], G.questLog[11] = true, true
G.bag[1] = 8
eq(ns.KeptAside(1), 8, "two accepted quests keep their own copies even when the objectives are ready")
G.questLog[10] = nil
G.fire("QUEST_LOG_UPDATE")
eq(ns.KeptAside(1), 5, "abandoning a quest releases only its own copies")
ns.Deliveries.Set({ steps = { { id = "q11", alt = 1, runs = 2 } }, buys = {} })
eq(ns.KeptAside(1), 10, "the accepted run is not counted twice")

G.bag[1], G.bank[1], ns.char.mail[1] = 2, 4, 3
ns.char.paid[1] = 10
eq(ns.Free(1), 0, "no bags are free")
eq(ns.Loose(1), 0, "no stock is loose")
eq(ns.Arriving(1), 0, "mail does not cover craft materials")
eq(ns.BankedMaterials(1), 0, "bank stock does not cover craft materials")
eq(ns.Incoming(1), 0, "reserving ten protects all nine held across locations")
eq(#ns.LeftOver(), 0, "nothing paid for is a surplus to sell")
G.bank[1] = 6
eq(ns.Incoming(1), 1, "only the eleventh copy is free")

local before = ns.char.plan
C.Replan()
eq(ns.char.plan, before, "an automatic replan keeps a plan with active deliveries")
C.MakePlan()
eq(ns.Deliveries.List()[1].runs, 2, "an explicit new plan carries the delivery over")
G.login()
ns = G.ns
eq(ns.KeptAside(1), 10, "the reloaded plan reserves its commitments before the exchange store loads")
quest(11, 5)
eq(ns.Deliveries.List()[1].done, 0, "delivery progress is saved per character")
eq(ns.KeptAside(1), 10, "the reloaded plan reserves the same goods")

ns.Deliveries.Set({ steps = { { id = "q11", alt = 1, runs = 1 } }, buys = {} })
G.bag[1], G.bank[1], ns.char.mail[1] = 5, nil, nil
eq(ns.Time.Left(), 50, "a turn-in takes ten seconds plus a forty-second trip")

G.start()
ns = G.ns
quest(10, 3)
G.bag[1] = 1
ns.Deliveries.Set({ steps = { { id = "q10", alt = 1, runs = 1 } }, buys = { [1] = { qty = 2, unit = 100 } } })
local _, ah = ns.ToBuy()
eq(ah[1] and ah[1].qty, 2, "the delivery buys just the missing copies")
eq(ns.BuyLimit(ns.Shortages()[1]), 110, "delivery goods use the same ten-percent minimum margin")
ns.Sources.Price = function() return { now = 111 } end
eq(#select(2, ns.ToBuy()), 0, "a newer higher price does not raise the approved limit")

C = G.start()
ns = G.ns
quest(10, 3)
G.bag[1], G.questLog[10] = 4, true
ns.Deliveries.Set({ steps = { { id = "q10", alt = 1, runs = 1 } }, buys = {} })
G.questWindow(10, "progress", 2)
eq(C.NextStep().phase, "delivery", "the main button can continue the open quest")
C.Run()
eq(G.turns, 0, "continuing and taking a reward are separate clicks")
eq(C.NextStep().run, nil, "the player must choose a reward")
G.questWindow(10, "progress", 0)
G.onTurn = function()
  eq(ns.Deliveries.List()[1].done, 0, "only the turn-in event counts the run")
  G.bag[1] = G.bag[1] - 3
end
C.Run()
eq(G.turns, 1, "one turn-in click takes a reward with no choice")
eq(ns.Deliveries.List()[1].done, 1, "the game event counts the run")
eq(ns.KeptAside(1), 0, "turning in releases the reserve")
C.Run()
eq(G.turns, 1, "the same reward is not taken again")

G.start(true)
ns = G.ns
ns.Exchanges.Add({ id = "u1", by = { use = 1 }, takes = { { { key = "i1", qty = 1 }, { key = "i2", qty = 3 } } },
  gives = { { key = "i3", qty = 1 } } })
G.bag[1], G.bag[2] = 2, 6
ns.Deliveries.Set({ steps = { { id = "u1", alt = 1, runs = 1 } }, buys = {} })
OneButtonGoldFrame:Show()
local cast = OneButtonGoldCastButton
eq(cast:GetAttribute("item"), "item:1", "the main button offers secure item use by ID")
cast:GetScript("PreClick")(cast, "LeftButton", false)
cast:GetScript("PostClick")(cast, "LeftButton", false)
eq(cast:IsShown(), false, "the same use cannot be clicked while waiting")
eq(ns.Deliveries.List()[1].done, 0, "a click by itself does not prove a use succeeded")
G.bag[1], G.bag[2], G.bag[3] = 1, 3, 1
G.fire("BAG_UPDATE_DELAYED")
G.tick()
eq(ns.Deliveries.List()[1].done, 1, "consumption confirms the use")

C = G.start()
ns = G.ns
quest(10, 3)
G.bag[1], G.questLog[10] = 3, true
ns.Deliveries.Set({ steps = { { id = "q10", alt = 1, runs = 1 } }, buys = {} })
G.questWindow(10, "reward", 0)
G.refusal = "No hay espacio"
C.Run()
eq(C.NextStep().text, G.refusal, "the game's refusal is shown verbatim")
C = G.login()
ns = G.ns
quest(10, 3)
G.refusal = nil
C.Run()
eq(G.turns, 0, "reloading does not retry a refused turn-in")
eq(ns.KeptAside(1), 3, "a refusal does not release the reserved goods")

C = G.start()
ns = G.ns
quest(10, 3)
G.bag[1], G.market[1] = 1, { { 100, 50 } }
ns.Deliveries.Set({ steps = { { id = "q10", alt = 1, runs = 1 } }, buys = { [1] = { qty = 2, unit = 100 } } })
G.fire("AUCTION_HOUSE_SHOW")
for _ = 1, 3 do C.NextStep() G.results(1) end
G.has(C.NextStep().text, "Buy 2 Item1")
C.Run()
eq(G.confirmed, 0, "the first click only requests the final price")
G.fire("COMMODITY_PRICE_UPDATED", 110, 220)
C.Run()
eq(G.confirmed, 1, "the second click confirms at the approved limit")
G.fire("COMMODITY_PURCHASE_SUCCEEDED")
G.fire("AUCTION_HOUSE_CLOSED")
G.login()
ns = G.ns
quest(10, 3)
eq(#ns.Shortages(), 0, "the same goods still in transit are not bought after reload")
eq(ns.ToCollect()[1].qty, 2, "the next destination is the mailbox for those goods")

C = G.start()
ns = G.ns
ns.Exchanges.Add({ id = "q12", by = { quest = 12, starter = 1 }, limits = { once = true },
  takes = { { { key = "i1", qty = 1 } } } })
G.bag[1] = 1
local chain = { steps = { { id = "q12", alt = 1, runs = 1 } }, buys = { [1] = { qty = 1, unit = 100 } } }
ns.Deliveries.Set(chain)
eq(C.NextStep().item, 1, "the starter item is a separate secure offer")
G.questWindow(12, "detail")
C.Run()
eq(G.questLog[12], true, "accepting is separate from using the starter")
G.bag[1] = nil
eq(#ns.Shortages(), 0, "an accepted starter is not bought again")
G.questLog[12], G.questDone[12] = nil, true
ns.Deliveries.Set(chain)
eq(#ns.Shortages(), 0, "a finished once-only quest never buys a second starter")

local S = assert(loadfile("tests/Game/Scenarios.lua"))(G)
C = S.bought()
ns = G.ns
ns.Exchanges.Add({ id = "q20", by = { quest = 20 }, takes = { { { key = "i5", qty = 98 } } } })
G.questLog[20] = true
S.arrive(5)
G.has(S.text(), "Post 2 of 100 Item5")
C.Run()
eq(G.bag[5], 98, "the Auction House keeps every reserved copy in the bags")
