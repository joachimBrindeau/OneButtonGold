-- Adapts the route planners, Polestar and Shortest Path Forever: they share one form of API.
local _, ns = ...

-- The route planner the player has: its public API, and how it names where we stand. Both take the same arguments.
-- With both, Shortest Path Forever: Polestar steps aside while that one leads.
function ns.RoutePlanner()
  local nav = ShortestPathForever and ShortestPathForever.API
  if nav and nav.version == 2 and nav.minor >= 13 then return nav, "player" end
  nav = Polestar and Polestar.Nav and Polestar.Nav.API
  if nav and nav.version == 1 then return nav end
end

-- It also leads the way: its arrow and its line on the map, by flight, boat and Hearthstone.
local OWNER = "OneButtonGold"
local led, under -- where we last asked it to lead, also when the player let go of it since. under: its guide's goal then
local function leader()
  local nav = ns.RoutePlanner()
  return nav and (nav.minor or 0) >= 1 and nav or nil
end
-- Whether Polestar leads to a place that the player or another addon picked. What its own guide leads to comes back after ours.
local function picked(nav)
  if not nav.Target then return false end -- Shortest Path Forever: ns.MarkLed tells
  local target, _, owner = nav.Target(), nav.Active()
  return target ~= nil and target.kind == "manual" and owner ~= OWNER
end
-- What the guide of Polestar leads to, nil while it leads to a picked place. Not where: the spot of one goal can move.
local function goal(nav)
  local target = nav.Target and nav.Target()
  return target and target.kind ~= "manual" and tostring(target.quest) .. tostring(target.title) or nil
end
-- Leads there. Without a place: ends our way. click: the player asked for it, so it may replace a place he picked.
function ns.LeadTo(near, click)
  local nav = leader()
  if near then
    under = nav and goal(nav) or under
    led = nav and (click or not picked(nav)) and nav.Navigate(OWNER, near.map, near.x, near.y, near.name) and near or nil
  else
    if nav and led then nav.Cancel(OWNER) end
    led, under = nil, nil
  end
end
-- Where it leads for us. Its guide drops our way at each new goal: then nil, to lead again. The player letting go keeps the goal.
function ns.LedTo()
  local nav = led and leader()
  local now = nav and goal(nav)
  if now and now ~= under then led = nil end
  return led
end
-- Shortest Path Forever moves the game's mark to each bend while it leads, and puts back the one that was there. So
-- what the mark then stands for: our place, or nothing of ours when it leads elsewhere. Nil when the mark tells itself.
function ns.MarkLed()
  local nav = leader()
  if not (nav and nav.CurrentStop and nav.Active()) then return end
  return nav.CurrentStop(OWNER) and led or {}
end
