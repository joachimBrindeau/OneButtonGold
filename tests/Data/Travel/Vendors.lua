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
        Npc = { name = get(1), friendlyToFaction = get(2), spawns = get(3) }, Object = {},
        Support = { Get = function() return zones or { private = { areaIdToUiMapIdOverride = "return { [30] = 0 }", areaIdToUiMapId = "return { [10] = 11, [20] = 120, [30] = 11 }",
          dungeons = { [10] = { "Deep", {}, 10, { { 10, 55, 65 } } } } } } end } }
    end
  end
  local function away() C = materials() G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED") end
  away() questie() has(text(), "Buy 100 Item2 from Near Ann") eq(C.NextStep().run ~= nil, true, "can be clicked")
  C.Run() eq(G.pin.map, 11, "on the right map") eq(G.pin.x, 0.3, "x") eq(G.pin.y, 0.4, "y") eq(G.tracked, true, "with an arrow") eq(said("Near Ann is marked"), true, "says so")
  local door = G.ns.Nearest({ 5 }) eq(door and door.x, 0.55, "who serves inside a dungeon stands at its entrance") eq(door.inside, "Area10", "which is named")
  eq(G.ns.Nearest("c5"), nil, "a creature to kill there has no place")
  G.place = { 90, 90, 0, 1 } has(text(), "from Far Bob") -- the nearest from where we stand now
  G.place = { 0, 0, 0, 2 } has(text(), "from Overseas") eq(C.NextStep().run ~= nil, true, "another continent")
  G.place = {} has(text(), "from Trader Bob") eq(C.NextStep().run, nil, "inside a dungeon: the vendor we saw")
  G.place = { 0, 0, 0, 1 } OneButtonGoldDB.vendor[2].stock = 5 has(text(), "from Trader Bob") -- others may not have a limited item
  eq(G.ns.Time.Trip(2).stop, "at Trader Bob", "the trip uses the same limited-stock seller as the directions")
  OneButtonGoldDB.vendor[2].stock = nil C_Map.CanSetUserWaypointOnMap = function() return false end
  has(text(), "from Near Ann") eq(C.NextStep().run, nil, "named, when the map takes no pin")
  -- Long work waits for the route planner, a frame at a time, and never goes on with a guess.
  away() questie() local busy = true
  Polestar = { Nav = { API = { version = 1, Estimate = function() if busy then return nil, "busy" end return 10 end } } }
  local waited = coroutine.create(function() return G.ns.Time.Way(nil, G.ns.Nearest(2)) end)
  coroutine.resume(waited) eq(coroutine.status(waited), "suspended", "long work waits for the planner")
  busy = false local _, seconds = coroutine.resume(waited) eq(seconds, 10, "and goes on with its answer")
  Polestar = nil G.clock = G.clock + 301
  for what, broken in pairs({ ["its data changed shape"] = function() questie({}) end, ["a broken entry"] = function() questie() npcs[2][3] = 5 end }) do
    local errors = 0
    away() CallErrorHandler = function() errors = errors + 1 end
    broken() has(text(), "from Trader Bob") text()
    eq(errors, 1, what .. ": shown once") eq(G.ns.HasQuestie(), false, what .. ": counts as missing")
  end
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

-- A stop of a plan is chosen for the whole way: there, and on to the Auction House.
do
  G.start() local ns = G.ns
  local boxes = { [1] = { 0, 30 }, [2] = { 50, 5 } }
  GetLibQuestieDB = function() return { Support = G.zones(),
    Npc = { name = function() return "Auctioneer" end, friendlyToFaction = function() return "H" end, spawns = function() return { [10] = { { 50, 0 } } } end },
    Object = { name = function(id) return "Box " .. id end, spawns = function(id) return { [10] = { boxes[id] } } end } } end
  QuestieLoader = { ImportModule = function() return { townsfolk = { Auctioneer = { 5 } }, factionSpecificTownsfolk = { Horde = { Mailbox = { 1, 2 } } } } end }
  eq(ns.Nearest("Mailbox").name, "Box 1", "the nearest from here") eq(ns.Stop("Mailbox").name, "Box 2", "for the plan: the one beside the Auction House")
  G.place = { 0, 0, 0, 2 } eq(ns.Stop("Mailbox") ~= nil, true, "on another continent: still one of them")
end

-- On the way to a stop the next one stays the same, unless another is clearly nearer or we stand at it.
do
  G.start() local ns = G.ns
  local boxes = { [1] = { 0, 30 }, [2] = { 30, 0 } }
  GetLibQuestieDB = function() return { Support = G.zones(),
    Object = { name = function(id) return "Box " .. id end, spawns = function(id) return { [10] = { boxes[id] } } end } } end
  QuestieLoader = { ImportModule = function() return { factionSpecificTownsfolk = { Horde = { Mailbox = { 1, 2 } } } } end }
  local one, two = unpack(ns.Vendors("Mailbox"))
  local function at(part) -- this part of the way from the first to the second
    G.place = { one.at.x + (two.at.x - one.at.x) * part, one.at.y + (two.at.y - one.at.y) * part, 0, one.continent }
    return ns.Stop("Mailbox").name
  end
  eq(at(0.48), "Box 1", "the nearest") eq(at(0.52), "Box 1", "a few steps do not change it") eq(ns.Nearest("Mailbox").name, "Box 2", "though another is a little nearer")
  eq(at(0.7), "Box 2", "one that is clearly nearer does") eq(at(0.48), "Box 2", "and then stays too")
  eq(at(0), "Box 1", "the one we stand at counts")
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

-- The places of a service come from Questie alone: a creature that is called like it is not one.
do
  G.start() local named = function(name) return name == "Auctioneer" and { 5 } or nil end
  GetLibQuestieDB = function() return { Support = G.zones(), Object = { IdsByName = function() end, BuildNameIndexAsync = function() end },
    Npc = { IdsByName = named, BuildNameIndexAsync = function() end, name = function() return "Auctioneer" end, friendlyToFaction = function() return "H" end,
      spawns = function() return { [10] = { { 30, 40 } } } end } } end
  G.ns.Nearest("Auctioneer") G.frameEnds() eq(G.ns.Nearest("Auctioneer"), nil, "waits for Questie")
  QuestieLoader = { ImportModule = function() return { townsfolk = { Auctioneer = { 5 } } } end }
  eq((G.ns.Nearest("Auctioneer") or {}).map, 11, "which tells it later")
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

do -- QuestieDB sorts its names in many small batches: they fill our share of a frame, instead of taking a frame each
  local G = ...
  local batches, asked = 0, nil
  local function sort() for _ = 1, 60 do batches = batches + 1 coroutine.yield() end end
  G.start()
  GetLibQuestieDB = function() return { Support = G.zones(), Object = { IdsByName = function() end, BuildNameIndexAsync = sort },
    Npc = { IdsByName = function(name) asked = name end, BuildNameIndexAsync = function() end } } end
  G.lag = 1
  G.ns.Vendors("Nobody Known")
  local frames = 0
  while batches < 60 do frames = frames + 1 assert(frames < 200, "never ends") G.frameEnds() end
  G.eq(frames < 30, true, "60 batches take far fewer frames, not " .. frames)
  G.lag = 0 G.frameEnds(5) G.ns.Vendors("Nobody Known") G.frameEnds(5) G.ns.Vendors("Nobody Known")
  G.eq(G.ns.QuestieBusy(), false, "done") G.eq(asked, "Nobody Known", "and the names can be asked")
end

-- Who is not there now is no destination, whatever else is known of the goods: by the schedule of his event, or as the player found nobody.
do
  local day, entries, when = 24 * 3600, {}, nil
  local function world(...)
    C = materials() G.bag[1], G.bag[2] = 200, 0 G.fire("AUCTION_HOUSE_CLOSED")
    OneButtonGoldDB.vendor[2].who = nil
    local sellers = { ... }
    GetLibQuestieDB = function() return { Support = G.zones(), Object = {}, Item = { vendors = function(id) return id == 2 and sellers or nil end },
      Npc = { name = function(id) return "Npc " .. id end, friendlyToFaction = function() return "H" end,
        spawns = function(id) return { [10] = { { id * 10, 10 } } } end } } end
    G.place, G.reach, G.clock = { 0, 0, 0, 1 }, nil, 1000000 * 60
    time = function(t) return t and os.time(t) or G.clock end
    when = { start = G.clock - 2 * day, ["end"] = G.clock - day }
    entries = { itemID = { [2] = { { itemID = 2 }, { itemID = 2, parent = { npcID = 1, e = 77 } } } }, npcID = { [1] = { { npcID = 1, e = 77 } } } }
    ATTC = { GetRawFieldContainer = function() return {} end, GetRawField = function(field, id) return entries[field] and entries[field][id] end,
      Modules = { Events = { GetEventNextSchedule = function(e) return e == 77 and when or nil end } } }
  end
  local function buys() return #(C.NextStep() and G.ns.ToBuy()) end

  world(1, 3) has(text(), "Item2 from Npc 3", "the nearer one only comes for an event, though the goods are also known elsewhere")
  when["end"] = G.clock + day has(text(), "Item2 from Npc 1", "while it runs he is the nearest")
  world(1) eq(G.ns.Sources.VendorBlocked(2), G.ns.NOT_THERE, "the only seller is away") eq(buys(), 0, "so the plan lets go of his goods")
  world(1) table.insert(entries.npcID[1], { npcID = 1 }) has(text(), "from Npc 1", "one also known outside the event is always there")
  world(1) table.insert(entries.npcID[1], { questID = 9, qg = 1 }) eq(G.ns.Sources.VendorBlocked(2), G.ns.NOT_THERE, "a quest he gives tells nothing")
  world(1) entries.npcID = {} has(text(), "from Npc 1", "nothing known of him: he counts as there")
  world(1) ATTC = nil has(text(), "from Npc 1", "also without AllTheThings")

  -- No data tells that this one is away: the player does.
  local function skip() C.SkipStep(C.NextStep()) end
  world(3, 5) ATTC = nil
  G.place = { 30, 10, 0, 1 } G.reach = "Creature-0-1-1-1-3-00AB" text() eq(C.FindsNobody(C.NextStep()), false, "he stands there")
  G.reach = nil eq(C.FindsNobody(C.NextStep()), true, "nobody does") skip()
  has(text(), "Item2 from Npc 5", "on to the next seller of the same goods")
  eq(G.ns.Nearest({ 3 }), nil, "no goods lead back to him")
  G.place = { 50, 10, 0, 1 } text() skip() eq(buys(), 0, "nobody is left") eq(G.ns.Sources.VendorBlocked(2), G.ns.NOT_THERE, "and it says why")
  G.clock = G.clock + day + 1 eq(G.ns.Nearest(2) ~= nil, true, "a day later he may be back")
  world(3, 5) ATTC = nil
  eq(C.FindsNobody(C.NextStep()), false, "from afar a skip tells nothing of him") skip() eq(G.ns.Nearest({ 3 }) ~= nil, true, "so he stays")
  world(3, 5) ATTC = nil G.place = { 30, 10, 0, 1 } text() skip() eq(G.ns.Nearest({ 3 }), nil, "gone")
  G.map, G.npc = 11, "Creature-0-1-1-1-3-00AB" G.ns.Learn("Npc 3") eq(G.ns.Nearest({ 3 }) ~= nil, true, "his window opened: he is there")
  world() ATTC = nil OneButtonGoldDB.vendor[2].who = "Bob" G.map, G.npc = 11, nil G.ns.Learn("Bob") has(text(), "Item2 from Bob")
  eq(C.FindsNobody(C.NextStep()), false, "nobody knows who should stand there") skip() eq(buys(), 0, "so a skip leaves out the goods, as elsewhere")
  G.map, G.npc, G.reach, ATTC, GetLibQuestieDB = nil, nil, nil, nil, nil
end
