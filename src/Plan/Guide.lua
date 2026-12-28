-- The way to the next step: the mark on the map, and the arrow of TomTom.
local _, ns = ...
local C = ns.Core

-- TomTom does not follow the game's mark, so it gets the same point. Other navigation addons can follow the mark.
local arrow -- our point in TomTom, which does not save it
local function point(near)
  if arrow then TomTom:RemoveWaypoint(arrow) end
  local uid = near and TomTom and TomTom:AddWaypoint(near.map, near.x, near.y,
    { title = near.name, from = "OneButtonGold", persistent = false, silent = true })
  arrow = uid and uid.from == "OneButtonGold" and uid or nil -- TomTom returns the point of another when it is the same
end

-- ours: a mark that follows the steps. Saved, to tell it from one of the player.
local function mark(near, ours)
  ns.char.marked = ours and { map = near.map, x = near.x, y = near.y } or nil
  C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(near.map, near.x, near.y))
  C_SuperTrack.SetSuperTrackedUserWaypoint(true)
  point(near)
end
local function markByClick(near, ours)
  mark(near, ours)
  ns.Say(near.name .. " is marked on your map." .. (ours and "" or " The mark stays until you remove it, or click the main button when it leads elsewhere."))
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
  local near, ours, now = step.near, ns.char.marked, current()
  if arrow and not same(now, { map = arrow[1], x = arrow[2], y = arrow[3] }) then point() end -- its mark is gone
  if same(near, ours) then
    if near and not arrow and same(now, ours) then point(near) end -- after a /reload
    return
  end
  if now and not same(now, ours) then return end
  if near then return mark(near, true) end
  ns.char.marked = nil
  point()
  if now then C_Map.ClearUserWaypoint() end
end

-- A step elsewhere, with the place to go to when it is known. A click marks it again.
function C.Go(phase, text, near, about)
  local step = ns.Step(phase, text, nil, about)
  if canMark(near) then
    step.near = near
    step.run = function() markByClick(near, true) end
  end
  return step
end

function C.PinLesson(learn)
  local near = learn.place or learn.from == "trainer" and ns.NearestVendor(learn.who)
  if learn.from == "vendor" and learn.who then near = ns.Merchant.LessonVendor(learn.item, learn.who) end
  if canMark(near) then markByClick(near) end -- chosen by the player, so it stays
end
