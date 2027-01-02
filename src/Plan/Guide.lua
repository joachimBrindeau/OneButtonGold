-- The way to the next step: the mark on the map, which other navigation addons can follow.
local _, ns = ...
local C = ns.Core

-- ours: a mark that follows the steps. Saved, to tell it from one of the player.
local function mark(near, ours, click)
  ns.LeadTo() -- gives back the mark it borrowed
  ns.char.marked = ours and { map = near.map, x = near.x, y = near.y } or nil
  C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(near.map, near.x, near.y))
  C_SuperTrack.SetSuperTrackedUserWaypoint(true)
  ns.PointArrow(near)
  ns.LeadTo(near, click)
end
local function markByClick(near, ours)
  mark(near, ours, true)
  ns.Say(near.name .. " is marked on your map." .. (ours and "" or " It stays until you remove it."))
end
local function canMark(near) return near and C_Map.CanSetUserWaypointOnMap(near.map) end

local function same(a, b)
  if not a or not b then return a == b end
  return a.map == b.map and math.abs(a.x - b.x) < 0.001 and math.abs(a.y - b.y) < 0.001
end
local function current()
  local p = C_Map.GetUserWaypoint()
  return p and { map = p.uiMapID, x = p.position.x, y = p.position.y }
end

-- Points the way to the next step by itself, and removes our mark when we are there.
-- A mark of the player is only replaced by a click.
function C.Guide(step)
  local near, ours, now, arrow, way = step.near, ns.char.marked, ns.MarkLed() or current(), ns.ArrowAt(), ns.LedTo()
  if arrow and not same(now, arrow) then ns.PointArrow() arrow = nil end -- its mark is gone
  if way and not same(now, way) then ns.LeadTo() way = nil end
  if same(near, ours) then
    if near and same(now, ours) then -- after a /reload, or once the player's own way ended
      if not arrow then ns.PointArrow(near) end
      if not way then ns.LeadTo(near) end
    end
    return
  end
  if now and not same(now, ours) then return end
  if near then return mark(near, true) end
  ns.char.marked = nil
  ns.PointArrow()
  ns.LeadTo()
  if now then C_Map.ClearUserWaypoint() end
end

-- A step elsewhere, with the place to go to when it is known. A click marks it again.
function C.Go(phase, text, near, about, skip)
  local step = ns.Step(phase, text, nil, about, skip)
  step.to = near -- also when its map does not allow waypoints
  if canMark(near) then
    step.near = near
    step.run = function() markByClick(near, true) end
  else step.about = about or "Its place is not on your map" end
  return step
end

function C.PinLesson(learn)
  if learn.from == "vendor" and ns.Sources.VendorBlocked(learn.item) then return end -- he sold out since
  local near = ns.Sources.WhereToGet(learn)
  if canMark(near) then markByClick(near) end -- chosen by the player, so it stays
end
