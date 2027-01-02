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
      Support = G.zones() } end
    local folk = {} QuestieLoader = { ImportModule = function(_, name) eq(name, "Townsfolk", "Questie's list") return folk end }
    return function() folk.townsfolk, folk.factionSpecificTownsfolk = { Auctioneer = { 3 }, Banker = { 4 } }, { Horde = { Mailbox = { 2 } }, Alliance = {} } end
  end
  local function at() G.fire("PLAYER_MONEY") return G.pin and G.pin.x end
  C = G.start(true) local started = questie() S.planCraft()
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

  -- Polestar leads there by its own route. Its guide's goal is under ours, and comes back when ours ends.
  local GUIDE, way, asked = { kind = "turnin", title = "Guide" }, nil, 0
  local function polestar()
    way = nil
    Polestar = { Nav = { API = { version = 1, minor = 1, Estimate = function() return 10 end,
      Navigate = function(owner, _, x, _, title) way, asked = { kind = "manual", title = title .. " " .. x, owner = owner }, asked + 1 return true end,
      Cancel = function(owner) if not way or way.owner ~= owner then return false end way = nil return true end,
      Active = function() return true, way and way.owner end, Target = function() return way or GUIDE end } } }
  end
  local function leads() at() return (way or GUIDE).title end
  polestar() OneButtonGoldCharDB.mail[1], G.bag[1] = 200, 0 eq(leads(), "Place 2 0.5", "Polestar leads to the mailbox")
  asked = 0 leads() eq(asked, 0, "asked once for each stop")
  OneButtonGoldCharDB.mail[1], G.bank[1] = nil, 200 eq(leads(), "Place 4 0.7", "then to the bank")
  way = nil eq(leads(), "Guide", "let go by the player: stays away") C.Run() eq(leads(), "Place 4 0.7", "a click brings it back")
  way, GUIDE.title = nil, "Next goal" eq(leads(), "Place 4 0.7", "its guide moved on and dropped ours: leads again") GUIDE.title = "Guide"
  C = G.login(true) polestar() OneButtonGoldFrame:Show() eq(leads(), "Place 4 0.7", "back after a reload")
  way = { kind = "manual", title = "Own" } G.bank[1], OneButtonGoldCharDB.mail[1] = 0, 200 eq(leads(), "Own", "a place the player picked stays")
  way = nil eq(leads(), "Place 2 0.5", "ours follows once his ended")
  way = { kind = "manual", title = "Own" } C.Run() eq(leads(), "Place 2 0.5", "or with a click")
  G.pin = nil eq(leads(), "Guide", "goes with the mark") C.Run() eq(leads(), "Place 2 0.5", "comes back with it")
  OneButtonGoldCharDB.mail[1], G.bag[1] = nil, 200 eq(leads(), "Guide", "its guide goes on when we are there")

  -- Shortest Path Forever leads instead when both are there. As the real one, it borrows the mark for each bend and puts it back.
  local trip, before, refuse
  local BEND = { map = 11, x = 0.2, y = 0.2 }
  local function finish(pin) trip, G.pin = nil, pin end
  local function lead(owner, x) if not trip then before = G.pin end trip, G.pin = { owner = owner, x = x, guided = true }, BEND end
  local function shortest()
    trip, refuse = nil, nil
    ShortestPathForever = { API = { version = 2, minor = 18, Estimate = function() return 10 end,
      Navigate = function(owner, _, x) asked = asked + 1 if refuse then return false end lead(owner, x) return true end,
      Cancel = function(owner) if not trip or trip.owner ~= owner then return false end finish(trip.guided and before or G.pin) return true end,
      CurrentStop = function(owner) if trip and trip.owner == owner then return 1 end return nil, "none" end,
      Active = function() return trip ~= nil and trip.guided end } }
  end
  local function goes() at() return trip and trip.owner .. " " .. trip.x end
  shortest() OneButtonGoldCharDB.mail[1], G.bag[1] = 200, 0 eq(goes(), "OneButtonGold 0.5", "leads to the mailbox") eq(way, nil, "and Polestar does not")
  asked = 0 goes() eq(asked, 0, "a mark at a bend is still ours")
  OneButtonGoldCharDB.mail[1], G.bank[1] = nil, 200 eq(goes(), "OneButtonGold 0.7", "then to the bank") eq(before.x, 0.7, "over our new mark")
  finish(before) eq(goes(), nil, "ended by the player: stays away") eq(G.pin.x, 0.7, "with our mark back") C.Run() eq(goes(), "OneButtonGold 0.7", "a click brings it back")
  lead("Player", 0.9) G.bank[1], OneButtonGoldCharDB.mail[1] = 0, 200 eq(goes(), "Player 0.9", "a way the player picked stays")
  G.pin = nil eq(goes(), "Player 0.9", "also while it has no mark") finish(before) eq(goes(), "OneButtonGold 0.5", "ours follows once his ended")
  trip.guided, G.pin = false, { map = 11, x = 0.1, y = 0.1 } eq(goes(), nil, "a mark of the player ends ours") eq(G.pin.x, 0.1, "and stays") C.Run() eq(goes(), "OneButtonGold 0.5", "until a click")
  finish(nil) eq(goes(), nil, "arrived: not sent there again")
  refuse = true C.Run() eq(goes(), nil, "refused in a fight") eq(G.pin.x, 0.5, "our mark leads meanwhile") refuse = nil eq(goes(), "OneButtonGold 0.5", "asked again after it")
  finish(before) G.login(true) shortest() OneButtonGoldFrame:Show() eq(goes(), "OneButtonGold 0.5", "back after a reload")
  local mine = before trip = nil G.login(true) shortest() OneButtonGoldFrame:Show() eq(goes(), nil, "a reload at a bend: waits for our mark") eq(G.pin.x, 0.2, "and leaves the bend alone")
  finish(mine) eq(goes(), "OneButtonGold 0.5", "leads again once it is back")
  OneButtonGoldCharDB.mail[1], G.bag[1] = nil, 200 eq(goes(), nil, "ends when we are there") eq(G.pin, nil, "and takes our mark away")
  Polestar, ShortestPathForever = nil, nil
end
