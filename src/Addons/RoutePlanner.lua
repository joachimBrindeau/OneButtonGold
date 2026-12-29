-- Adapts the route planners, Polestar and Shortest Path Forever: they share one form of API.
local _, ns = ...

-- The route planner the player has: its public API, and how it names where we stand. Both take the same arguments.
function ns.RoutePlanner()
  local nav = Polestar and Polestar.Nav and Polestar.Nav.API
  if nav and nav.version == 1 then return nav end
  nav = ShortestPathForever and ShortestPathForever.API
  if nav and nav.version == 2 and nav.minor >= 13 then return nav, "player" end
end
