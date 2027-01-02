-- Estimates how long things take, and the ways between places.
-- Nothing is timed or saved, so what the player does in between changes nothing.
local _, ns = ...
local T = {}
ns.Time = T

-- Seconds for one of each. ah: one purchase. trip: the least from one stop to the next. sea: to another continent, when no planner tells.
local PACE = { ah = 15, vendor = 5, collect = 3, bank = 10, post = 10, cancel = 5, delivery = 10, trip = 40, sea = 600 }
local RUN = BASE_MOVEMENT_SPEED / 1.25 -- yards a second on foot, as roads are longer than the straight line

T.KILL = 30 -- for one creature, with the way to the next
function T.Pace(kind) return PACE[kind] end

-- Seconds between two places on foot in a straight line: to compare many at once, and when no route planner tells.
-- Without a known place: the least.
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

-- Asks the planner, which answers "busy" once it has no time left in a frame. Long work waits for the answer, a frame
-- at a time, and shares its part of each frame. Elsewhere the planner gets LIMIT ms of a frame.
local LIMIT = 5
local frame, spent
local function ask(nav, at, to)
  if coroutine.running() then
    while true do
      local seconds, why = nav.Estimate(at.map, at.x, at.y, to.map, to.x, to.y)
      if why ~= "busy" then ns.Pause() return seconds, why end
      coroutine.yield()
    end
  end
  if frame ~= GetTime() then frame, spent = GetTime(), 0 end
  if spent > LIMIT then return nil, "busy" end
  local began = debugprofilestop()
  local seconds, why = nav.Estimate(at.map, at.x, at.y, to.map, to.x, to.y)
  spent = spent + debugprofilestop() - began
  return seconds, why
end

-- Seconds from one place to another: every time we tell or charge. from: nil for where we stand. By the planner: on foot,
-- by the flights we know, by boat, and with the Hearthstone. Without one: on foot.
-- Without a known place: the least.
T.waits = 0 -- how many ways were told on foot while the planner still owed its answer: all is drawn again for them
T.provisional = 0 -- temporary estimates without a scheduled retry; display them but do not save them as a full answer
local TEMPORARY = { combat = true, loading = true, unavailable = true, floor = true }
-- The planner's answers, as one can take 40 ms. From where we stand for five minutes, as the Hearthstone counts there. Between
-- two places for an hour, or until we know a new flight path.
local mine, fixed = { keep = 300 }, { keep = 3600 }
ns.On("UI_INFO_MESSAGE", function(_, text) if text == ERR_NEWTAXIPATH then mine.born, fixed.born = nil, nil end end)
local function cell(s) return ("%d:%d:%d"):format(s.continent, s.at.x / ns.SAME, s.at.y / ns.SAME) end
function T.Way(from, to)
  local start = from or from == nil and ns.Here()
  if not (start and to) then return PACE.trip end
  local walk = T.Rough(start, to)
  local nav, here = ns.RoutePlanner()
  if not (nav and to.map and (not from or from.map)) then return walk end
  local kept = from and fixed or mine
  if not ns.Recent(kept.born, kept.keep) then kept.ways, kept.born = {}, time() end
  local ways, key = kept.ways, cell(start) .. ">" .. cell(to)
  if ways[key] == nil then
    local seconds, why = ask(nav, from or { map = here }, to)
    if why == "busy" then
      T.waits = T.waits + 1
      ns.Refresh()
      return walk
    end
    if not seconds and TEMPORARY[why] then
      T.provisional = T.provisional + 1
      return walk
    end
    ways[key] = seconds or false
  end
  return ways[key] or walk
end

-- The way there and back.
function T.Return(from, to) return T.Way(from, to) + T.Way(to, from) end

-- How far a place is, for the player. from: as above. Nil when it is near or unknown.
function T.Away(to, from)
  local start = from or ns.Here()
  if not (start and to) or ns.SamePlace(start, to) then return end
  return ns.Duration(T.Way(from, to), "rough") .. " away"
end

-- The vendor of an item: name, and place when known. from: as above.
function T.VendorOf(id, from, near)
  if near == nil then near = ns.NearestVendor(id, from) end
  return ns.SellerName(id, near) or "vendor " .. tostring(id), near or false
end

-- The ways every plan takes, from where we stand: to the Auction House, the mailbox and back.
function T.Base()
  local town = ns.Nearest("Auctioneer") or false
  return T.Way(nil, town) + T.Return(town, ns.Stop("Mailbox", town or nil) or false)
end

-- What a stop adds to a plan, which goes to the Auction House anyway: the way there from where we stand and on to it,
-- less the way straight to it. Without a known place: the least, there and on. Then a name for the place, the same for all who stand there.
function T.Detour(spot)
  local here, town = ns.Here(), ns.Nearest("Auctioneer") or false
  local straight = spot and here and town and not ns.SamePlace(here, town) and T.Way(nil, town) or 0
  return math.max(0, T.Way(nil, spot) + T.Way(spot, town) - straight), spot and cell(spot)
end
-- The same for the vendor of an item, the one the steps lead to. id: anything ns.Nearest takes. stop: its place, as two vendors can share a name.
function T.Trip(id)
  local name, spot = T.VendorOf(id)
  local seconds, stop = T.Detour(spot)
  return { stop = stop or "at " .. name, place = spot, seconds = seconds }
end
-- What visiting the vendors of these trips on one way saves, against a trip for each. By the straight line, as the route planner is
-- too slow to ask for every pair. Never more than all but the longest trip.
function T.Saved(trips)
  local here, town = ns.Here(), ns.Nearest("Auctioneer")
  if not (here and town) then return 0 end
  local stops, apart, sum, most = {}, 0, 0, 0
  local straight = ns.SamePlace(here, town) and 0 or T.Rough(here, town)
  for _, t in ipairs(trips) do
    if t.place then
      stops[#stops + 1] = { place = t.place }
      apart = apart + T.Rough(here, t.place) + T.Rough(t.place, town) - straight
      sum, most = sum + t.seconds, math.max(most, t.seconds)
    end
  end
  if #stops < 2 then return 0 end
  local together, from = -straight, here
  for _, s in ipairs(ns.Planner.Order(stops, here, { far = T.Rough, pause = ns.Pause }, town)) do
    together, from = together + T.Rough(from, s.place), s.place
  end
  return math.max(0, math.min(apart - together - T.Rough(from, town), sum - most))
end
