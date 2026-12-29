-- Estimates how long things take, and the ways between places.
-- Nothing is timed or saved, so what the player does in between changes nothing.
local _, ns = ...
local T = {}
ns.Time = T

-- Seconds for one of each. ah: one purchase. trip: the least from one stop to the next. sea: to another continent, when no planner tells.
local PACE = { ah = 15, vendor = 5, collect = 3, bank = 10, post = 10, cancel = 5, trip = 40, sea = 600 }
local RUN = 7 / 1.25 -- yards a second on foot, as roads are longer than the straight line

T.KILL = 30 -- for one creature, with the way to the next
function T.Pace(kind) return PACE[kind] end

-- Seconds between two places in a straight line, for comparing many at once. Without a known place: the least.
function T.Rough(from, to)
  if not (from and to) then return PACE.trip end
  local far = ns.Far(from, to)
  return far < math.huge and math.max(PACE.trip, far / RUN) or PACE.sea
end

-- todo: { [what] = seconds }, so that nothing counts twice.
function T.Add(todo, kind, id)
  todo[kind .. id] = PACE[kind]
  if kind == "ah" then T.Add(todo, "collect", id) end -- it comes by mail
end

-- Seconds from one place to another. from: nil for where we stand. By the planner: on foot, by the flights we know, by boat,
-- and with the Hearthstone. Without one: on foot. Without a known place: the least.
local ways, born = {}, 0 -- the planner's answers, for five minutes: one can take 40 ms
local function cell(s) return ("%d:%d:%d"):format(s.continent, s.at.x / ns.SAME, s.at.y / ns.SAME) end
local function way(from, to)
  local start = from or from == nil and ns.Here()
  if not (start and to) then return PACE.trip end
  local walk = T.Rough(start, to)
  local nav, here = ns.RoutePlanner()
  if not (nav and to.map and (not from or from.map)) then return walk end
  if time() - born > 300 then ways, born = {}, time() end
  local key = (from and "" or "me ") .. cell(start) .. ">" .. cell(to)
  if ways[key] == nil then
    local at = from or { map = here }
    local seconds, why = nav.Estimate(at.map, at.x, at.y, to.map, to.x, to.y)
    if why == "busy" or why == "combat" or why == "loading" then -- no answer yet
      T.busy = T.busy or why == "busy" -- true once the planner had no time left in this frame: ask again
      return walk
    end
    ways[key] = seconds or false
  end
  return ways[key] or walk
end

T.Way = way
-- The way there and back.
function T.Return(from, to) return way(from, to) + way(to, from) end

-- How far a place is, for the player. from: as above. Nil when it is near or unknown.
function T.Away(to, from)
  local start = from or ns.Here()
  if not (start and to) or ns.SamePlace(start, to) then return end
  return ns.Duration(way(from, to), true) .. " away"
end

-- The vendor of an item: name, and place when known. from: as above.
function T.VendorOf(id, from)
  local near, seen = ns.NearestVendor(id, from), ns.db.vendor[id]
  return near and near.name or seen and seen.who or "vendor " .. tostring(id), near or false
end

-- What a vendor adds to a plan: the way there from the Auction House, and back. id: anything ns.Nearest takes.
function T.Trip(id)
  local town = ns.Nearest("Auctioneer") or false
  local name, spot = T.VendorOf(id, town)
  return { stop = "at " .. name, seconds = T.Return(town, spot) }
end
