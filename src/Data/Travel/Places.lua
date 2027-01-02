-- Locates the nearest place to do each task.
local _, ns = ...

-- What a unit is, as in the lists of QuestieDB: "Creature" or "GameObject", and its ID.
local function whois(unit)
  local guid = UnitGUID(unit)
  if not guid or issecretvalue(guid) then return end
  local kind, _, _, _, _, id = strsplit("-", guid)
  return kind .. (id or "")
end

-- True when the game's interact key would now pick one of those who serve at this place, whichever is closest.
function ns.InReach(near)
  local who = near and whois("softinteract")
  return who and near.folk[who] or false
end

-- Gossip must match the specific NPC, not the group that can serve the same purpose.
function ns.AtStopNPC(near)
  local who = near and whois("npc")
  if not who then return false end
  if near.unit then return near.unit == who end
  local known = next(near.folk)
  return known == who and next(near.folk, known) == nil -- a learned spot must identify one seller
end

-- Where we stand, as a place. Nil inside a dungeon. map is missing when the game has none.
function ns.Here()
  local x, y, _, continent = UnitPosition("player")
  local map = x and C_Map.GetBestMapForUnit("player")
  local on = map and C_Map.GetPlayerMapPosition(map, "player")
  return x and { map = on and map, x = on and on.x, y = on and on.y, continent = continent, at = { x = x, y = y } } or nil
end
-- Yards between two places, in a straight line. Endless between continents.
function ns.Far(a, b)
  return a.continent == b.continent and CalculateDistance(a.at.x, a.at.y, b.at.x, b.at.y) or math.huge
end
ns.SAME = 20 -- yards within which two places are the same
function ns.SamePlace(a, b) return a and b and ns.Far(a, b) <= ns.SAME or false end

-- Who is not always there: known to come only for an event, or not found where he should stand.
local function awayFrom(unit, place)
  if ns.VisitorAway(unit) then return true end
  for _, missed in ipairs(ns.char.absent[unit] or {}) do
    if ns.Recent(missed.seen, ns.DAY) and ns.SamePlace(missed, place) then return true end
  end
  return false
end
-- True when nobody serves at this place now. The one answer for every seller, trainer and quest giver we send the player to.
function ns.Away(place)
  if place.unit then return awayFrom(place.unit, place) end
  for unit in pairs(place.folk) do if not awayFrom(unit, place) then return false end end
  return next(place.folk) ~= nil
end
-- Whether the player can tell that nobody is at this place: he stands there, we know who should, and the game's interact key would pick none of them.
function ns.SeesNobody(place)
  local here = place and (place.unit or next(place.folk)) and ns.Here()
  return here and ns.SamePlace(here, place) and not ns.InReach(place) or false
end
-- He says so: the place stays closed for a day, or until someone there opens his window.
function ns.NobodyThere(place)
  for unit in pairs(place.unit and { [place.unit] = true } or place.folk) do
    table.insert(GetOrCreateTableEntry(ns.char.absent, unit), { continent = place.continent, at = { x = place.at.x, y = place.at.y }, seen = time() })
  end
end
local function found(unit, here)
  local left = tFilter(ns.char.absent[unit] or {}, function(missed) return ns.Recent(missed.seen, ns.DAY) and not ns.SamePlace(missed, here) end, true)
  ns.char.absent[unit] = left[1] and left or nil
end

-- Remembers where a vendor or a service is, by name: the player just opened its window.
function ns.Learn(name)
  local here, who = ns.Here(), whois("npc")
  if not (name and here and here.map) then return end
  local spots, spot = ns.char.spots[name] or {}, nil
  for _, s in ipairs(spots) do if ns.SamePlace(s, here) then spot = s end end
  if not spot then
    spot, here.name, here.folk = here, name, {}
    table.insert(spots, spot)
  end
  if who then spot.folk[who] = true found(who, here) end -- several can serve side by side
  ns.char.spots[name] = spots
end

-- The nearest vendor of an item, "Mailbox", "Auctioneer", "Banker", or a place to craft at or an NPC by its name. Nil when unknown.
-- On another continent only when there is none on this one.
-- From QuestieDB and from where the player has been. from: another such place to start at, instead of where we stand.
-- to: where we go on to, so the least way there and on. By the straight line: one source can have hundreds of places,
-- and the route planner takes up to 40 ms to tell of one. The times we tell and charge are its own (ns.Time.Way).
-- last: the place we were sent to before. It stays unless another saves a part of the way, or we stand at that one.
-- Only who is there now, see ns.Away. away: only who is not, to name him.
local SAVES = 0.25
-- Calls look with each list of places that can serve this, and the yards to add. look: returns whether one was found so far.
local function eachList(id, look)
  local seen = ns.db.vendor[id]
  look(ns.Vendors(id), 0)
  local any = look(ns.char.spots[seen and seen.who or id] or {}, ns.SAME) -- the same place in QuestieDB comes first: it knows all who serve there
  if not any and seen and seen.who then look(ns.Vendors(seen.who), 0) end -- seen by another character. By name, which takes QuestieDB long
end
function ns.Nearest(id, from, to, last, away)
  from = from or ns.Here()
  if not from then return end
  local best, least, before = nil, math.huge, nil
  eachList(id, function(spots, more)
    for _, v in ipairs(spots) do
      if ns.Away(v) == (away or false) then
        local far = ns.Far(from, v) + (to and ns.Far(v, to) or 0) + more
        if far < least or not best then best, least = v, far end
        if v == last then before = far end
      end
    end
    return best
  end)
  if before and least >= before * (1 - SAVES) and not ns.SamePlace(from, best) then return last end
  return best
end
-- True when we know who serves this, and none of them is there now. id: as ns.Nearest takes it.
function ns.AllAway(id)
  local known, there = false, false
  eachList(id, function(spots)
    for _, v in ipairs(spots) do known, there = true, there or not ns.Away(v) end
    return there
  end)
  return known and not there
end

local sent = {} -- by what we look for, the place the steps lead to from where we stand: a few steps must not change it
-- The place for a stop of a plan, which goes on to the Auction House: the least way there and on to it.
function ns.Stop(id, from)
  local start, town = from or ns.Here(), id ~= "Auctioneer" and ns.Nearest("Auctioneer", from)
  local near = ns.Nearest(id, from, start and town and town.continent == start.continent and town or nil, not from and sent[id] or nil)
  if not from then sent[id] = near end
  return near
end

-- For limited stock only the seller who was seen is known to have it.
local function sellerOf(id)
  local seen = ns.db.vendor[id]
  return seen and seen.stock and seen.who or id
end
function ns.NearestVendor(id, from) return ns.Stop(sellerOf(id), from) end

-- True when none of the known sellers of an item is there now.
function ns.SellersAway(id) return ns.AllAway(sellerOf(id)) end

-- Who sells it: the one at this place, else the last one seen with it. Nil when unknown.
function ns.SellerName(id, near) return near and near.name or (ns.db.vendor[id] or {}).who end

-- True when we know that an item is only sold on another continent.
function ns.Overseas(id)
  local here, near = ns.Here(), ns.NearestVendor(id)
  return here and near and here.continent ~= near.continent or false, near or false
end

-- Yards between places, for an order.
local function straight(a, b)
  local from = a or ns.Here()
  return from and math.min(ns.Far(from, b), 1e5) or 0
end
-- Seconds between places, for an order: ways that take as long are told apart by the straight line.
local function far(a, b) return ns.Time.Way(a, b) + straight(a, b) / 1e6 end
local orders = {} -- the last order from where we stand with all ways known, by the stops in the list: { [id] = its turn }
-- The stops of a plan that can come in any order: eligible mail, bank goods and vendor purchases.
-- As { id, place, item }, in the order that takes the least time on the way to the Auction House. Those with no known place
-- come last, in their order. While the planner still owes a way, its times are not compared with ways on foot, or the next
-- stop would jump back and forth: the last order stays, and without one the straight line tells.
function ns.StopRun(mail, bank, vendors, from)
  if not (mail or bank or vendors[1]) then return {} end
  from = from or nil
  local stops, rest, ids = {}, {}, {}
  local function add(id, item, near)
    ids[#ids + 1] = id
    if near == nil then near = ns.NearestVendor(id, from) end
    table.insert(near and stops or rest, { id = id, place = near or false, item = item })
  end
  if mail then add("Mailbox", mail) end
  if bank then add("Banker", bank) end
  for _, item in ipairs(vendors) do add(item.id, item, item.place) end
  local T = ns.Time
  local waits, provisional, town, key = T.waits, T.provisional, ns.Nearest("Auctioneer", from), table.concat(ids, " ")
  stops = ns.Planner.Order(stops, from, { far = far, pause = ns.Pause }, town)
  local turns = not from and orders[key]
  if T.waits == waits and T.provisional == provisional then
    if not from then
      orders[key] = {}
      for i, s in ipairs(stops) do orders[key][s.id] = i end
    end
  elseif turns then table.sort(stops, function(a, b) return (turns[a.id] or 0) < (turns[b.id] or 0) end)
  else stops = ns.Planner.Order(stops, from, { far = straight, pause = ns.Pause }, town) end
  tAppendAll(stops, rest)
  return stops
end
