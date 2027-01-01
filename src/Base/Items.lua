-- Asks the game for items it has not loaded yet, and remembers which ones it does not have.
local _, ns = ...

local AGAIN = 1 -- seconds after an answer until we may ask again, as the game can drop an item it has loaded. Each answer draws all again
local asked = {} -- until when an item needs no asking, false once the game answered that it has no such item
local waiting = {} -- items that something still waits for: all is drawn again once the game answers
-- Answers come one by one, and for other addons too: show ours together, on the next frame.
local show = ns.Once(function() ns.Refresh() end)
ns.On("ITEM_DATA_LOAD_RESULT", function(id, ok)
  asked[id] = ok and time() + AGAIN
  if not waiting[id] then return end
  waiting[id] = nil
  ns.logged = ns.logged + 1 -- the log may name it
  show()
end)

-- True once the game said that it has no such item: other addons and old recipes still name them. Waiting would never end.
function ns.Absent(id) return asked[id] == false end
-- Asks for an item, again when no answer came. Returns whether it may still load.
function ns.AskItem(id)
  if ns.Absent(id) then return false end
  waiting[id] = true
  if time() >= (asked[id] or 0) then
    asked[id] = time() + ns.ANSWER
    C_Item.RequestLoadItemDataByID(id)
  end
  return true
end
