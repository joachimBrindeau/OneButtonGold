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

local ranked = {} -- the last full answer of ns.Nearest to each question: { best, at, margin, till }

-- Remembers where a vendor or a service is, by name: the player just opened its window.
function ns.Learn(name)
  local here, who = ns.Here(), whois("npc")
  if not (name and here and here.map) then return end
  local spots, spot = ns.char.spots[name] or {}, nil
  for _, s in ipairs(spots) do if ns.SamePlace(s, here) then spot = s end end
  if not spot then
    spot, here.name, here.folk = here, name, {}
    table.insert(spots, spot)
    ranked = {} -- a new place may be the nearest
  end
  if who then spot.folk[who] = true end -- several can serve side by side
  ns.char.spots[name] = spots
end

-- The vendor of an item, "Mailbox", "Auctioneer", "Banker", a place to craft at or an NPC by its name, that takes the least
-- time (ns.Time.Way): by flight, by boat or with the Hearthstone when that is faster. Nil when unknown.
-- From QuestieDB and from where the player has been. from: another such place to start at, instead of where we stand.
-- to: where we go next, so the least time there and on. Places are asked about from the most promising on. One that
-- cannot win is not asked about: nothing is faster than a flight (ns.Time.Least), and a place beside one that takes
-- long takes about as long (ns.Time.Walk), so a town far away costs one question, not one for each who serves there.
-- The answer stays while it holds, and while the route planner owes a way.
-- Long work compares the places of hundreds of goods, so it takes the last answer or the nearest by distance, without asking.
function ns.Nearest(id, from, to)
  from = from or nil
  local start = from or ns.Here()
  if not start then return end
  local T = ns.Time
  local key = ("%s %s %s"):format(tostring(id), from and T.Cell(from) or "", to and T.Cell(to) or "")
  local last = ranked[key]
  local quick = coroutine.running()
  if last and (quick or time() < last.till) and (from or T.Holds(last.at, start, last.margin)) then return last.best end
  local seen, spots = ns.db.vendor[id], {}
  local function look(list, known)
    for _, v in ipairs(list or {}) do
      local twice = false -- the same place in QuestieDB counts: it knows all who serve there
      for _, k in ipairs(known or {}) do twice = twice or ns.SamePlace(k, v) end
      if not twice then spots[#spots + 1] = { place = v, least = T.Least(start, v) + (to and T.Least(v, to) or 0) } end
    end
  end
  local listed = ns.Vendors(id)
  look(listed)
  look(ns.char.spots[seen and seen.who or id], listed)
  if not spots[1] and seen and seen.who then look(ns.Vendors(seen.who)) end -- seen by another character
  table.sort(spots, function(a, b) return a.least < b.least end)
  if quick then return spots[1] and spots[1].place end
  local best, least, second, waits, asked = nil, math.huge, math.huge, T.waits, {}
  for _, s in ipairs(spots) do
    local bound = s.least
    for _, a in ipairs(asked) do bound = math.max(bound, a.seconds - T.Walk(a.place, s.place) * (to and 2 or 1)) end
    if bound >= least then second = math.min(second, bound)
    else
      local seconds = T.Way(from, s.place) + (to and T.Way(s.place, to) or 0)
      asked[#asked + 1] = { place = s.place, seconds = seconds }
      if seconds < least then best, least, second = s.place, seconds, least else second = math.min(second, seconds) end
    end
  end
  if T.waits ~= waits and last then return last.best end
  if best and T.waits == waits then ranked[key] = { best = best, at = start, margin = second - least, till = time() + 300 } end
  return best
end

-- The place for a stop of a plan, which always goes back to the Auction House: the least time there and on to it.
function ns.Stop(id, from)
  return ns.Nearest(id, from, id ~= "Auctioneer" and ns.Nearest("Auctioneer", from) or nil)
end

-- For limited stock only the seller who was seen is known to have it.
function ns.NearestVendor(id, from)
  local seen = ns.db.vendor[id]
  return ns.Stop(seen and seen.stock and seen.who or id, from)
end

-- Who sells it: the one at this place, else the last one seen with it. Nil when unknown.
function ns.SellerName(id, near) return near and near.name or (ns.db.vendor[id] or {}).who end

-- True when we know that an item is only sold on another continent.
function ns.Overseas(id)
  local here, near = ns.Here(), ns.NearestVendor(id)
  return here and near and here.continent ~= near.continent or false
end

-- Seconds between places, for an order: ways that take as long are told apart by the straight line.
local function far(a, b)
  local from = a or ns.Here()
  return ns.Time.Way(a, b) + (from and math.min(ns.Far(from, b), 1e5) or 0) / 1e6
end
-- The vendors of a list of { id } as stops, { place, item }, in the order that takes the least time on the way to the
-- Auction House. Those with no known place come last, in their order.
function ns.VendorRun(list, from)
  from = from or nil
  local stops, rest = {}, {}
  for _, item in ipairs(list) do
    local near = ns.NearestVendor(item.id, from)
    table.insert(near and stops or rest, { place = near or false, item = item })
  end
  stops = ns.Planner.Order(stops, from, { far = far, pause = ns.Pause }, ns.Nearest("Auctioneer", from))
  tAppendAll(stops, rest)
  return stops
end
