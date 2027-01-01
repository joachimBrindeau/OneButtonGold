-- Exercises choosing nearby vendors.
local G, S = ...
local eq, has = G.eq, G.has
local text, said, materials = S.text, S.said, S.materials
local C

---------------------------------------------------------------- where the vendor stands, from QuestieDB
do
  local npcs = { [1] = { "Far Bob", "H", { [10] = { { 80, 80 } } } }, [2] = { "Near Ann", "AH", { [10] = { { 30, 40 } } } },
    [3] = { "Enemy", "A", { [10] = { { 1, 1 } } } }, [4] = { "Overseas", "H", { [20] = { { 1, 1 } } } },
    [5] = { "In a dungeon", "H", { [10] = { { -1, -1 } } } }, [6] = { "No map", "H", { [30] = { { 1, 1 } }, [40] = { { 1, 1 } } } }, [7] = { "Nobody's" } }
  local function questie(zones)
    local function get(field) return function(id) return npcs[id][field] end end
    GetLibQuestieDB = function(_, who) eq(who, "OneButtonGold", "says who asks")
      return { Item = { vendors = function(id) return id == 2 and { 1, 2, 3, 4, 5, 6, 7 } or nil end },
        Npc = { name = get(1), friendlyToFaction = get(2), spawns = get(3) },
        Support = { Get = function() return zones or { private = { areaIdToUiMapIdOverride = "return { [30] = 0 }", areaIdToUiMapId = "return { [10] = 11, [20] = 120, [30] = 11 }" } } end } }
    end
  end
  local function away() C = materials() G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED") end
  away() questie() has(text(), "Buy 100 Item2 from Near Ann") eq(C.NextStep().run ~= nil, true, "can be clicked")
  C.Run() eq(G.pin.map, 11, "on the right map") eq(G.pin.x, 0.3, "x") eq(G.pin.y, 0.4, "y") eq(G.tracked, true, "with an arrow") eq(said("Near Ann is marked"), true, "says so")
  G.place = { 90, 90, 0, 1 } has(text(), "from Far Bob") -- the nearest from where we stand now
  G.place = { 0, 0, 0, 2 } has(text(), "from Overseas") eq(C.NextStep().run ~= nil, true, "another continent")
  G.place = {} has(text(), "from Trader Bob") eq(C.NextStep().run, nil, "inside a dungeon: the vendor we saw")
  G.place = { 0, 0, 0, 1 } OneButtonGoldDB.vendor[2].stock = 5 has(text(), "from Trader Bob") -- others may not have a limited item
  eq(G.ns.Time.Trip(2).stop, "at Trader Bob", "the trip uses the same limited-stock seller as the directions")
  OneButtonGoldDB.vendor[2].stock = nil C_Map.CanSetUserWaypointOnMap = function() return false end
  has(text(), "from Near Ann") eq(C.NextStep().run, nil, "named, when the map takes no pin")
  -- The nearest is the one we reach soonest, as the route planner tells: a flight beats a shorter walk.
  away() questie() local busy, asked = false, 0
  Polestar = { Nav = { API = { version = 1, Estimate = function(_, _, _, _, x)
    asked = asked + 1
    if busy then return nil, "busy" end
    return x == 0.8 and 10 or 500
  end } } }
  has(text(), "from Far Bob") eq(G.ns.Time.Trip(2).stop, "at Far Bob", "and the plan pays for the same trip")
  G.clock, busy = G.clock + 301, true has(text(), "from Far Bob") -- the planner owes its answers: the last full one stays
  local waited = coroutine.create(function() return G.ns.Time.Way(nil, G.ns.Nearest(2)) end)
  coroutine.resume(waited) eq(coroutine.status(waited), "suspended", "long work waits for the planner")
  busy = false local _, seconds = coroutine.resume(waited) eq(seconds, 10, "and goes on with its answer, never with a guess")
  Polestar = nil G.clock = G.clock + 301 has(text(), "from Near Ann") -- without a planner: on foot
  away() questie({}) has(text(), "from Trader Bob") -- its data changed shape
  away() questie() npcs[2][3] = 5 has(text(), "from Trader Bob") -- a broken entry
  away() GetLibQuestieDB = function() end has(text(), "from Trader Bob") -- it refused our version
end

-- The arrow never leads to a neutral auctioneer, but may lead to a neutral vendor.
do
  G.start() local sides = { [3] = "AH", [5] = "H" }
  local npc = { name = function(id) return "Npc " .. id end, friendlyToFaction = function(id) return sides[id] end, spawns = function(id) return { [10] = { { id * 10, 10 } } } end }
  GetLibQuestieDB = function() return { Item = { vendors = function() return { 3, 5 } end }, Npc = npc,
    Support = G.zones() } end
  QuestieLoader = { ImportModule = function() return { townsfolk = { Auctioneer = { 3, 5 } } } end }
  eq(G.ns.Nearest("Auctioneer").name, "Npc 5", "of our side, though farther") eq(G.ns.Nearest(2).name, "Npc 3", "the nearest vendor")
end

-- A stop of a plan is chosen for the whole way, and the route planner is asked no more than the choice needs.
do
  local ns, asked
  local boxes = { [1] = { 0, 30 }, [2] = { 50, 5 }, [3] = { 99, 99 } }
  local function world(mailboxes)
    G.start() ns, asked = G.ns, 0
    GetLibQuestieDB = function() return { Support = G.zones(),
      Npc = { name = function() return "Auctioneer" end, friendlyToFaction = function() return "H" end, spawns = function() return { [10] = { { 50, 0 } } } end },
      Object = { name = function(id) return "Box " .. id end, spawns = function(id) return { [10] = { boxes[id] } } end } } end
    QuestieLoader = { ImportModule = function() return { townsfolk = { Auctioneer = { 5 } }, factionSpecificTownsfolk = { Horde = { Mailbox = mailboxes } } } end }
    Polestar = { Nav = { API = { version = 1, Estimate = function(map, x, y, _, tx, ty) -- 7 yards a second, as the crow flies
      asked = asked + 1
      if not map then x, y = G.place[1] / 100, G.place[2] / 100 end
      return math.sqrt((tx - x) ^ 2 + (ty - y) ^ 2) * 100 / 7
    end } } }
  end
  world({ 1, 2, 3 })
  eq(ns.Nearest("Mailbox").name, "Box 1", "the nearest from here") eq(asked, 2, "the farthest cannot win, so nobody asks about it")
  G.place = { 5, 0, 0, 1 } eq(ns.Nearest("Mailbox").name, "Box 1", "a few steps on") eq(asked, 2, "the choice still holds: not asked again")
  G.place = { 0, 0, 0, 1 } eq(ns.Stop("Mailbox").name, "Box 2", "for the plan: the one beside the Auction House, less time in all")
  G.place = { 45, 0, 0, 1 } eq(ns.Nearest("Mailbox").name, "Box 2", "from elsewhere, another is nearest")
  -- A town far away: one question tells about all who serve there.
  local town = { 2 }
  for i = 4, 20 do boxes[i], town[#town + 1] = { 90 + i / 10, 90 }, i end
  world(town)
  eq(ns.Nearest("Mailbox").name, "Box 2", "the near one") eq(asked <= 3, true, "17 mailboxes in one far town take one question, not 17")
end

-- Long work compares hundreds of places: it chooses by distance, and asks the route planner only for the way to the chosen one.
do
  G.start() local ns, asked = G.ns, 0
  GetLibQuestieDB = function() return { Support = G.zones(),
    Object = { name = function(id) return "Box " .. id end, spawns = function(id) return { [10] = { { id * 30, 0 } } } end } } end
  QuestieLoader = { ImportModule = function() return { townsfolk = {}, factionSpecificTownsfolk = { Horde = { Mailbox = { 1, 2, 3 } } } } end }
  Polestar = { Nav = { API = { version = 1, Estimate = function(_, _, _, _, x) asked = asked + 1 return x > 0.75 and 1 or 500 end } } }
  local near
  local work = coroutine.create(function() near = ns.Nearest("Mailbox") end)
  assert(coroutine.resume(work)) eq(coroutine.status(work), "dead", "no waiting for routes")
  eq(near.name, "Box 1", "the nearest by distance") eq(asked, 0, "no route asked to choose")
  eq(ns.Nearest("Mailbox").name, "Box 3", "a step still leads to the one reached soonest")
  Polestar = nil
end

-- Questie publishes the faction tables only after its boot coroutine finishes.
do
  G.start()
  local town = { factionSpecificTownsfolk = {} }
  QuestieLoader = { ImportModule = function() return town end }
  GetLibQuestieDB = function() return {
    Object = { name = function() return "Mailbox" end, spawns = function() return { [10] = { { 30, 40 } } } end },
    Support = G.zones(),
  } end
  eq(G.ns.Nearest("Mailbox"), nil, "no Questie mailbox during boot")
  town.factionSpecificTownsfolk = { Horde = { Mailbox = { 5 } } }
  eq((G.ns.Nearest("Mailbox") or {}).map, 11, "Questie mailbox appears after boot")
end

-- A vendor on another continent that only another character has met: found by his name, and visited after posting.
do
  C = S.bought() G.scanner(false) G.stack = 20
  local spawns = { [20] = { { 58, 33 } } }
  GetLibQuestieDB = function() return { Item = { vendors = function() end },
    Object = { IdsByName = function() end, BuildNameIndexAsync = function() end },
    Npc = { IdsByName = function(name) return name == "Trader Bob" and { 7 } or nil end, BuildNameIndexAsync = function() end,
      name = function() return "Trader Bob" end, friendlyToFaction = function() return "H" end, spawns = function() return spawns end },
    Support = G.zones("{ [10] = 11, [20] = 120 }") } end
  S.line().left = 1 text() G.frameEnds()
  eq((G.ns.Nearest(5) or {}).map, 120, "found by name") eq(G.ns.Overseas(5), true, "on another continent")
  eq(text(), "Go to the Auction House to post", "what is in the bags goes first") eq(C.GoesOn(), false, "and a new plan may drop the journey")
  S.line().toPost, G.bag[5] = 0, 0 has(text(), "Buy 1 Item5 from Trader Bob") eq(C.NextStep().run ~= nil, true, "with a way to him")
  C.Run() eq(G.pin.map, 120, "marked on his map")
end
