-- How long the plan takes: cast times from the game, ways from a route planner, and usual times for the rest.
-- Nothing is timed or saved, so what the player does in between changes nothing.
local _, ns = ...
local T = {}
ns.Time = T

-- Seconds for one of each. ah: one purchase. trip: the least from one stop to the next.
local PACE = { ah = 15, vendor = 5, collect = 3, bank = 10, post = 10, trip = 40 }
local RUN = 7 / 1.25 -- yards a second on foot, as roads are longer than the straight line

-- todo: { [what] = seconds }, so that nothing counts twice.
function T.Add(todo, kind, id)
  todo[kind .. id] = PACE[kind]
  if kind == "ah" then T.Add(todo, "collect", id) end -- it comes by mail
end

-- The route planner the player has: its public API, and how it names where we stand. Both take the same arguments.
local function planner()
  local nav = Polestar and Polestar.Nav and Polestar.Nav.API
  if nav and nav.version == 1 then return nav end
  nav = ShortestPathForever and ShortestPathForever.API
  if nav and nav.version == 2 and nav.minor >= 13 then return nav, "player" end
end

-- Seconds from one place to another. from: nil for where we stand. By the planner: on foot, by the flights we know, by boat,
-- and with the Hearthstone. Without one: on foot. Without a known place: the least.
local ways, born = {}, 0 -- the planner's answers, for five minutes: one can take 40 ms
T.busy = false -- true once the planner had no time left in this frame: ask again
local function cell(s) return ("%d:%d:%d"):format(s.continent, s.at.x / ns.SAME, s.at.y / ns.SAME) end
local function way(from, to)
  local start = from or from == nil and ns.Here()
  if not (start and to) then return PACE.trip end
  local far = ns.Far(start, to)
  local walk = far < math.huge and math.max(PACE.trip, far / RUN) or PACE.trip
  local nav, here = planner()
  if not (nav and to.map and (not from or from.map)) then return walk end
  if time() - born > 300 then ways, born = {}, time() end
  local key = (from and "" or "me ") .. cell(start) .. ">" .. cell(to)
  if ways[key] == nil then
    local at = from or { map = here }
    local seconds, why = nav.Estimate(at.map, at.x, at.y, to.map, to.x, to.y)
    if why == "busy" or why == "combat" or why == "loading" then -- no answer yet
      T.busy = T.busy or why == "busy"
      return walk
    end
    ways[key] = seconds or false
  end
  return ways[key] or walk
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
    if s.source == "ah" then buys = true else vendors[#vendors + 1] = s end
  end
  for _, l in ipairs(ns.Lines()) do
    if l.kind == "vendor" and l.left > 0 then
      T.Add(todo, "vendor", l.output)
      vendors[#vendors + 1] = { id = l.output }
    end
    if l.recipe then total = total + l.left * ns.Sources.CastTime(l.recipe) end
  end
  if buys and at.ah then go("Auctioneer") end
  local mail = ns.ToCollect()
  for _, m in ipairs(mail) do T.Add(todo, "collect", m.id) end
  if mail[1] and not (buys and at.ah) then go("Mailbox") end
  for _, s in ipairs(ns.ToWithdraw()) do
    T.Add(todo, "bank", s.id)
    go("Banker")
  end
  for _ = 1, #vendors do go(vendorOf(ns.TakeNearest(vendors, spot).id, spot)) end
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
  local plan = ns.char.plan or {} -- plan.time: for all of it, from the first full answer
  if T.busy then C_Timer.After(0, ns.Refresh) else last, plan.time = total, plan.time or total end
  return last
end
