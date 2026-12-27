-- How long things take: the game tells cast times, and the rest is learned from the player.
-- A route planner tells the ways the player has not gone yet.
local _, ns = ...
local T = {}
ns.Time = T

-- Seconds for one of each, until the player has shown their own pace. ah: one purchase. trip: from one stop to the next.
local START = { ah = 15, vendor = 5, collect = 3, bank = 10, post = 10, trip = 40 }
local BREAK = 120 -- longer than this was a break, or something else than the plan
local WEIGHT = 0.2 -- of the newest time in the average
local RUN, FLIGHT = 7, 40 -- yards a second: on foot, and more than any flight path

local function pace(kind) return ns.db.pace[kind] or START[kind] end

local since, left, opened -- when the last thing ended, the stop we left, and the one whose window opened last
-- Something ended. stop: a window closed, so a trip may start here. It still does after crafting on the spot.
function T.Mark(stop)
  local here = ns.Here()
  since = time()
  if stop or not (left and here and ns.Far(left, here) <= ns.SAME) then left = stop and here or nil end
end
-- Something was just done: learn how long it took since the thing before it.
function T.Did(kind)
  local took = since and time() - since
  T.Mark()
  if took and took <= BREAK and #ns.Lines() > 0 then ns.db.pace[kind] = pace(kind) + WEIGHT * (took - pace(kind)) end
end

-- The player's own trip between two places.
local function tripOf(from, to)
  for _, t in ipairs(ns.char.trips) do if ns.Far(t.from, from) <= ns.SAME and ns.Far(t.to, to) <= ns.SAME then return t end end
end
-- The window of a stop opened: learn where it is, and how long the way took. The same stop again was no trip.
function T.Arrived(name)
  ns.Learn(name)
  if name == opened then return T.Mark() end
  opened = name
  local from, to, took = left, ns.Here(), since and time() - since or 0
  local far = from and to and ns.Far(from, to) or math.huge
  -- Faster was a teleport, which is not always ready. Slower was a break.
  if #ns.Lines() > 0 and far < took * FLIGHT and took <= math.max(BREAK, 2 * far / RUN) then
    local own = tripOf(from, to)
    if own then own.seconds = own.seconds + WEIGHT * (took - own.seconds)
    else table.insert(ns.char.trips, { from = from, to = to, seconds = took }) end
  end
  T.Did("trip")
end

-- todo: { [what] = seconds }, so that nothing counts twice.
function T.Add(todo, kind, id)
  todo[kind .. id] = pace(kind)
  if kind == "ah" then T.Add(todo, "collect", id) end -- it comes by mail
end

-- The route planner the player has: its public API, and how it names where we stand. Both take the same arguments.
local function planner()
  local nav = Polestar and Polestar.Nav and Polestar.Nav.API
  if nav and nav.version == 1 then return nav end
  nav = ShortestPathForever and ShortestPathForever.API
  if nav and nav.version == 2 and nav.minor >= 13 then return nav, "player" end
end

-- Seconds from one place to another. from: nil for where we stand. The player's own trip comes first, or the same way back.
-- Else the planner's: on foot, by the flights we know, by boat, and with the Hearthstone. Else what a trip usually takes.
local ways, born = {}, 0 -- the planner's answers, for five minutes: one can take 40 ms
T.busy = false -- true once the planner had no time left in this frame: ask again
local function cell(s) return ("%d:%d:%d"):format(s.continent, s.at.x / ns.SAME, s.at.y / ns.SAME) end
local function way(from, to)
  local start = from or from == nil and ns.Here()
  if not (start and to) then return pace("trip") end
  local own = tripOf(start, to) or tripOf(to, start)
  if own then return own.seconds end
  local nav, here = planner()
  if not (nav and to.map and (not from or from.map)) then return pace("trip") end
  if time() - born > 300 then ways, born = {}, time() end
  local key = (from and "" or "me ") .. cell(start) .. ">" .. cell(to)
  if ways[key] == nil then
    local at = from or { map = here }
    local seconds, why = nav.Estimate(at.map, at.x, at.y, to.map, to.x, to.y)
    if why == "busy" or why == "combat" or why == "loading" then -- no answer yet
      T.busy = T.busy or why == "busy"
      return pace("trip")
    end
    ways[key] = seconds or false
  end
  return ways[key] or pace("trip")
end

-- The vendor of an item: name, and place when known. from: as above.
local function vendorOf(id, from)
  local near, seen = ns.Nearest(id, from), ns.db.vendor[id]
  return near and near.name or seen and seen.who or "vendor " .. id, near or false
end

-- What a vendor adds to a plan: the way there from the Auction House, and back.
function T.Trip(id)
  local town = ns.Nearest("Auctioneer") or false
  local name, spot = vendorOf(id, town)
  return { stop = "at " .. name, seconds = way(town, spot) + way(spot, town) }
end

-- Seconds until everything of the plan is posted, stop by stop, in the order of the steps. Not the wait for buyers, nor a scan.
local last = 0 -- the last full answer, shown while the planner is busy
function T.Left()
  local todo, total, at = {}, 0, ns.at
  local place, spot = at.ah and "Auctioneer" or at.mail and "Mailbox" or at.bank and "Banker" or at.merchant and UnitName("npc") or nil, nil
  local function go(name, to)
    if name == place then return end
    if to == nil then to = ns.Nearest(name, spot) or false end
    total, place, spot = total + way(spot, to), name, to
  end
  T.busy = false
  local vendors, buys = {}, false
  for _, s in ipairs(ns.Shortages()) do
    T.Add(todo, s.source, s.id)
    if s.source == "ah" then buys = true else vendors[#vendors + 1] = s.id end
  end
  for _, l in ipairs(ns.Lines()) do
    if l.kind == "vendor" and l.left > 0 then
      T.Add(todo, "vendor", l.output)
      vendors[#vendors + 1] = l.output
    end
    if l.recipe then total = total + l.left * ns.Sources.CastTime(l.recipe) end
  end
  if buys and at.ah then go("Auctioneer") end
  for id in pairs(ns.char.mail) do T.Add(todo, "collect", id) end
  if next(ns.char.mail) and not (buys and at.ah) then go("Mailbox") end
  for _, s in ipairs(ns.Shortages(function(id) return ns.Incoming(id) - ns.Bank(id) end)) do
    if ns.Bank(s.id) > 0 then
      T.Add(todo, "bank", s.id)
      go("Banker")
    end
  end
  for _, id in ipairs(vendors) do go(vendorOf(id, spot)) end
  if buys then
    if not at.ah then go("Auctioneer") end
    go("Mailbox")
  end
  for _, l in ipairs(ns.Lines()) do
    if not l.part and (l.left > 0 or ns.ReadyToPost(l)) then
      T.Add(todo, "post", l.output)
      go("Auctioneer")
    end
  end
  for _, seconds in pairs(todo) do total = total + seconds end
  if T.busy then C_Timer.After(0, ns.Refresh) else last = total end
  return last
end
