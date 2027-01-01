-- Estimates how long things take, and the ways between places.
-- Nothing is timed or saved, so what the player does in between changes nothing.
local _, ns = ...
local T = {}
ns.Time = T

-- Seconds for one of each. ah: one purchase. trip: the least from one stop to the next. sea: to another continent, when no planner tells.
local PACE = { ah = 15, vendor = 5, collect = 3, bank = 10, post = 10, cancel = 5, delivery = 10, trip = 40, sea = 600 }
local RUN = 7 / 1.25 -- yards a second on foot, as roads are longer than the straight line

T.KILL = 30 -- for one creature, with the way to the next
function T.Pace(kind) return PACE[kind] end

-- Seconds between two places on foot in a straight line: what a way takes when no route planner tells.
local function onFoot(from, to)
  local far = ns.Far(from, to)
  return far < math.huge and math.max(PACE.trip, far / RUN) or PACE.sea
end
-- The least a way can take, without asking: nothing is faster than a flight, and a crossing takes minutes.
local FLIGHT = 32 -- yards a second
function T.Least(from, to)
  local far = ns.Far(from, to)
  return far < math.huge and far / FLIGHT or PACE.sea / 2
end
-- The seconds to walk between two places: no two ways to them differ by more, as we can always walk across.
function T.Walk(a, b) return ns.Far(a, b) / RUN end
-- True while a choice made at a place still holds here. margin: the seconds by which the choice won.
function T.Holds(at, here, margin) return ns.SamePlace(at, here) or T.Walk(at, here) * 2 < margin end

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

-- Seconds from one place to another: the one answer for every choice, order and time we tell. from: nil for where we
-- stand. By the planner: on foot, by the flights we know, by boat, and with the Hearthstone. Without one: on foot.
-- Without a known place: the least.
T.waits = 0 -- how many ways were told on foot while the planner still owed its answer: all is drawn again for them
local ways, born = {}, 0 -- the planner's answers, for five minutes: one can take 40 ms
local function cell(s) return ("%d:%d:%d"):format(s.continent, s.at.x / ns.SAME, s.at.y / ns.SAME) end
local function way(from, to)
  local start = from or from == nil and ns.Here()
  if not (start and to) then return PACE.trip end
  local walk = onFoot(start, to)
  local nav, here = ns.RoutePlanner()
  if not (nav and to.map and (not from or from.map)) then return walk end
  if time() - born > 300 then ways, born = {}, time() end
  local key = (from and "" or "me ") .. cell(start) .. ">" .. cell(to)
  if ways[key] == nil then
    local seconds, why = ask(nav, from or { map = here }, to)
    if why == "busy" then
      T.waits = T.waits + 1
      ns.Refresh()
      return walk
    end
    if why == "combat" or why == "loading" then return walk end -- no answer for now
    ways[key] = seconds or false
  end
  return ways[key] or walk
end

T.Way, T.Cell = way, cell
-- The way there and back.
function T.Return(from, to) return way(from, to) + way(to, from) end

-- How far a place is, for the player. from: as above. Nil when it is near or unknown.
function T.Away(to, from)
  local start = from or ns.Here()
  if not (start and to) or ns.SamePlace(start, to) then return end
  return ns.Duration(way(from, to), true) .. " away"
end

-- The vendor of an item: name, and place when known. from: as above.
function T.VendorOf(id, from, near)
  near = near or ns.NearestVendor(id, from)
  return ns.SellerName(id, near) or "vendor " .. tostring(id), near or false
end

-- What a vendor adds to a plan: the way there from the Auction House, and back. id: anything ns.Nearest takes.
function T.Trip(id)
  local town = ns.Nearest("Auctioneer") or false
  local name, spot = T.VendorOf(id, town)
  return { stop = "at " .. name, seconds = T.Return(town, spot) }
end
