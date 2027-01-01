-- Asks the game for items it has not loaded yet, and remembers which ones it does not have.
local _, ns = ...

local asked = {} -- when we last asked for an item, false once the game answered that it has no such item
local waiting = {} -- items that something still waits for: all is drawn again once the game answers
-- Answers come one by one, and for other addons too: show ours together, on the next frame.
local show = ns.Once(function() ns.Refresh() end)
ns.On("ITEM_DATA_LOAD_RESULT", function(id, ok)
  if not ok then asked[id] = false elseif asked[id] == false then asked[id] = nil end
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
  if not ns.Recent(asked[id]) then
    asked[id] = time()
    C_Item.RequestLoadItemDataByID(id)
  end
  return true
end
