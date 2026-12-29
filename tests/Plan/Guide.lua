-- Exercises directions to the next stop.
local G, S = ...
local eq = G.eq
local said = S.said
local C

-- The arrow on the map follows the steps by itself, and never replaces a mark of the player.
do
  local function questie()
    local spots = { [1] = { 30, 40 }, [2] = { 50, 50 }, [3] = { 60, 60 }, [4] = { 70, 70 } }
    local from = { name = function(id) return "Place " .. id end, friendlyToFaction = function() return "H" end, spawns = function(id) return { [10] = { { 95, 95 }, spots[id] } } end }
    GetLibQuestieDB = function() return { Item = { vendors = function(id) return id == 2 and { 1 } or nil end }, Npc = from, Object = from,
      Support = { Get = function() return { private = { areaIdToUiMapIdOverride = "return {}", areaIdToUiMapId = "return { [10] = 11 }" } } end } } end
    local folk = {} QuestieLoader = { ImportModule = function(_, name) eq(name, "Townsfolk", "Questie's list") return folk end }
    return function() folk.townsfolk, folk.factionSpecificTownsfolk = { Auctioneer = { 3 }, Banker = { 4 } }, { Horde = { Mailbox = { 2 } }, Alliance = {} } end
  end
  local function at() G.fire("PLAYER_MONEY") return G.pin and G.pin.x end
  C = G.start(true) local started = questie() G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan()
  eq(at(), nil, "not before the window is open") OneButtonGoldFrame:Show() eq(at(), 0.3, "the vendor, at the nearest of his spots") eq(G.tracked, true, "with an arrow") eq(said("is marked"), false, "without a word")
  G.pin = nil eq(at(), nil, "removed by the player: stays away") C.Run() eq(at(), 0.3, "a click brings it back")
  G.bag[2] = 100 eq(at(), nil, "done there, and Questie is still starting") started() eq(at(), 0.6, "the auctioneer")
  G.bag[1], G.bank[1] = 0, 200 eq(at(), 0.7, "the bank") G.bank[1], OneButtonGoldCharDB.mail[1] = 0, 200 eq(at(), 0.5, "the mailbox")
  OneButtonGoldFrame:Hide() OneButtonGoldCharDB.mail[1] = nil eq(at(), 0.6, "goes on with the window closed")
  G.pin = { map = 11, x = 0.1, y = 0.1 } OneButtonGoldCharDB.mail[1] = 200 eq(at(), 0.1, "a mark of the player stays") C.Run() eq(at(), 0.5, "until a click")
  C = G.login(true) eq(at(), 0.5, "a reload knows its own mark") OneButtonGoldCharDB.mail[1], G.bag[1] = nil, 200 eq(at(), nil, "and removes it")

  -- In reach of the stop, the next step key is the game's interact key.
  local function reach(guid, event) G.reach = guid G.fire(event or "PLAYER_SOFT_INTERACT_CHANGED") return G.keys.F end
  local function creature(id) return "Creature-0-1-1-1-" .. id .. "-00AB" end
  OneButtonGoldFrame:Show() OneButtonGoldCharDB.mail[1], G.bag[1], G.bank[1], G.bag[2] = 200, 0, 0, 100
  eq(reach("GameObject-0-1-1-1-2-00AB"), "INTERACTTARGET", "the mailbox") eq(OneButtonGoldFrame.go.text, "Press <F> to interact with Place 2", "the button says so")
  eq(reach(creature(2)), nil, "not a creature with the same number") eq(reach("secret"), nil, "nor someone the game hides") eq(reach(nil), nil, "given back when walking away")
  OneButtonGoldCharDB.mail[1], G.bag[1] = nil, 200 G.fire("PLAYER_MONEY") eq(reach(creature(3)), "OneButtonGoldCastButton", "not when the step is a craft")
  G.bag[1] = 0 eq(reach(creature(3)), "INTERACTTARGET", "the auctioneer") eq(reach(creature(4)), nil, "not the banker beside him")
  reach(creature(3)) G.fire("PLAYER_REGEN_DISABLED") eq(G.keys.F, nil, "given back before a fight") G.combat = true reach(creature(3)) G.combat = false eq(reach(creature(3), "PLAYER_REGEN_ENABLED"), "INTERACTTARGET", "back after it")
  OneButtonGoldFrame:Hide() eq(G.keys.F, nil, "given back with the window closed") OneButtonGoldFrame:Show()
  G.bank[1] = 200 eq(reach(creature(4)), "INTERACTTARGET", "the banker") G.locked[1] = true G.fire("BANKFRAME_OPENED") eq(G.keys.F, nil, "not once the bank is open") G.fire("BANKFRAME_CLOSED") G.locked[1] = nil eq(G.keys.F, "INTERACTTARGET", "again after it")
  G.bank[1], G.bag[2] = 0, 0 eq(reach(creature(1)), "INTERACTTARGET", "the vendor") local goods = G.goods G.goods = {} G.fire("MERCHANT_SHOW") eq(G.keys.F, nil, "not once his window is open, even when he has nothing for us")
  G.fire("MERCHANT_CLOSED") eq(G.keys.F, "INTERACTTARGET", "again after it") G.goods, G.bank[1], G.bag[2] = goods, 200, 100
  G.key = nil reach(nil) reach(creature(4)) eq(next(G.keys), nil, "no key set: nothing is bound") eq(OneButtonGoldFrame.go.text:find("Press"), nil, "nor said") G.key = "F"
  reach(nil) G.bank[1], G.bag[1] = 0, 200

  -- TomTom gets the same point. As the real one, it returns the point that is already there.
  local points = {}
  local function key(p) return p[1] .. ":" .. p[2] .. ":" .. p[3] .. ":" .. p.title end
  local function tomtom()
    points = {}
    TomTom = { RemoveWaypoint = function(_, p) points[key(p)] = nil end, AddWaypoint = function(_, map, x, y, o)
      local p = { map, x, y, title = o.title, from = o.from }
      points[key(p)] = points[key(p)] or p
      return points[key(p)]
    end }
  end
  local function shown() at() local out = {} for _, p in pairs(points) do out[#out + 1] = p.from .. " " .. p.title .. " " .. p[2] end table.sort(out) return table.concat(out, ", ") end
  tomtom() OneButtonGoldFrame:Show() OneButtonGoldCharDB.mail[1], G.bag[1] = 200, 0 eq(shown(), "OneButtonGold Place 2 0.5", "named after the place")
  OneButtonGoldCharDB.mail[1], G.bank[1] = nil, 200 eq(shown(), "OneButtonGold Place 4 0.7", "one arrow, to the next step")
  points = {} eq(shown(), "", "removed in TomTom: stays away") C.Run() eq(shown(), "OneButtonGold Place 4 0.7", "a click brings it back")
  C = G.login(true) tomtom() OneButtonGoldFrame:Show() eq(shown(), "OneButtonGold Place 4 0.7", "back after a reload")
  local pin = G.pin G.pin = nil eq(shown(), "", "goes with the mark") G.pin = pin eq(shown(), "OneButtonGold Place 4 0.7", "comes back with it")
  G.pin = { map = 11, x = 0.1, y = 0.1 } eq(shown(), "", "not beside a mark of the player")
  points["11:0.7:0.7:Place 4"] = { 11, 0.7, 0.7, title = "Place 4", from = "Player" } C.Run() eq(shown(), "Player Place 4 0.7", "the same point of the player is used")
  G.bank[1], OneButtonGoldCharDB.mail[1] = 0, 200 eq(shown(), "OneButtonGold Place 2 0.5, Player Place 4 0.7", "and never removed")
  OneButtonGoldCharDB.mail[1], G.bag[1] = nil, 200 eq(shown(), "Player Place 4 0.7", "ours goes when we are there")
  TomTom = nil
end
