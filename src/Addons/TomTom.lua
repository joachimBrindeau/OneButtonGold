-- Adapts TomTom: its arrow. It does not follow the game's mark, so it gets the same point.
local _, ns = ...

function ns.HasTomTom() return TomTom ~= nil end

local arrow -- our point in TomTom, which does not save it
-- Leads the arrow there. Without a place: removes our point.
function ns.PointArrow(near)
  if arrow then TomTom:RemoveWaypoint(arrow) end
  local uid = near and TomTom and TomTom:AddWaypoint(near.map, near.x, near.y,
    { title = near.name, from = "OneButtonGold", persistent = false, silent = true })
  arrow = uid and uid.from == "OneButtonGold" and uid or nil -- TomTom returns the point of another when it is the same
end
-- Where our point is, nil without one.
function ns.ArrowAt() return arrow and { map = arrow[1], x = arrow[2], y = arrow[3] } end
