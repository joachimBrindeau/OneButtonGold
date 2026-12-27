-- How long things take: the game tells cast times, the map tells far trips, and the rest is learned from the player.
local _, ns = ...
local T = {}
ns.Time = T

-- Seconds for one of each, until the player has shown their own pace. ah: one purchase. trip: from one stop to the next.
local START = { ah = 15, vendor = 5, collect = 3, bank = 10, post = 10, trip = 40 }
local BREAK = 120 -- longer than this was a break, or something else than the plan
local RUN = 7 -- yards a second on foot
local WEIGHT = 0.2 -- of the newest time in the average
local PLACES = { ah = "Auctioneer", post = "Auctioneer", collect = "Mailbox", bank = "Banker" } -- all in town

local function pace(kind) return ns.db.pace[kind] or START[kind] end

local since, place -- when the last thing ended, and the window opened last
function T.Mark() since = time() end
-- Something was just done: learn how long it took since the thing before it.
function T.Did(kind)
  local took = since and time() - since
  T.Mark()
  if took and took <= BREAK and #ns.Lines() > 0 then ns.db.pace[kind] = pace(kind) + WEIGHT * (took - pace(kind)) end
end
-- A window opened. The same one again was no trip.
function T.Arrived(where)
  if where == place then return T.Mark() end
  place = where
  T.Did("trip")
end

-- todo: { [what] = seconds }, so that nothing counts twice.
function T.Add(todo, kind, id)
  todo[kind .. id] = pace(kind)
  if kind == "ah" then T.Add(todo, "collect", id) end -- it comes by mail
end

-- The way to where an item is bought, or to a service. A long way into town counts once for all stops there. A vendor
-- may be far from everything else, so that way counts back too.
function T.Trip(kind, id)
  local near, far = ns.Nearest(PLACES[kind] or id), 0
  if near then
    local x, y = UnitPosition("player")
    far = ((near.at.x - x) ^ 2 + (near.at.y - y) ^ 2) ^ 0.5 / RUN
  end
  local seen = ns.db.vendor[id]
  local vendor = kind == "vendor" and "at " .. (near and near.name or seen and seen.who or id)
  return { stop = vendor or kind, way = "way " .. (vendor or "to town"), far = math.max(0, far * (vendor and 2 or 1) - pace("trip")) }
end
function T.AddTrip(todo, trip)
  todo[trip.stop] = pace("trip")
  todo[trip.way] = math.max(todo[trip.way] or 0, trip.far)
end

-- Seconds until everything of the plan is posted. Not the wait for buyers, nor a scan.
function T.Left()
  local todo, total, at = {}, 0, ns.at
  local function stop(kind, id, here)
    T.Add(todo, kind, id)
    if not here then T.AddTrip(todo, T.Trip(kind, id)) end
  end
  local function buy(source, id)
    local seen = ns.db.vendor[id]
    stop(source, id, source == "ah" and at.ah or source == "vendor" and at.merchant and seen and seen.who == UnitName("npc"))
    if source == "ah" and not at.mail then T.AddTrip(todo, T.Trip("collect")) end
  end
  for _, s in ipairs(ns.Shortages()) do buy(s.source, s.id) end
  for id in pairs(ns.char.mail) do stop("collect", id, at.mail) end
  for _, s in ipairs(ns.Shortages(function(id) return ns.Incoming(id) - ns.Bank(id) end)) do
    if ns.Bank(s.id) > 0 then stop("bank", s.id) end
  end
  for _, l in ipairs(ns.Lines()) do
    if l.kind == "vendor" and l.left > 0 then buy("vendor", l.output) end
    if l.recipe then total = total + l.left * ns.Sources.CastTime(l.recipe) end
  end
  local ready = at.ah and total == 0 and not next(todo) -- else we come back to post
  for _, l in ipairs(ns.Lines()) do
    if not l.part and (l.left > 0 or ns.ReadyToPost(l)) then stop("post", l.output, ready) end
  end
  for _, seconds in pairs(todo) do total = total + seconds end
  return total
end
