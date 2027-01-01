-- Tracks the windows open at each stop.
local _, ns = ...

ns.at = {} -- which windows are open: ah, mail, merchant, trainer, craft, bank

local settling -- goods and counts change in separate events: between those, the lists would be wrong
function ns.Settling() return settling ~= nil end
local buttonDrawn -- the button already shows what the next redraw would
local pending -- a redraw was asked for
function ns.Redrawing() return pending end
local redraw = ns.Once(function() pending = nil if not settling then ns.UI.Refresh(buttonDrawn) end end)
-- Draws all on the next frame, once, however many events ask for it.
function ns.Refresh()
  buttonDrawn = false
  if not ns.UI or settling then return end
  pending = true
  redraw()
end
-- For something just asked of the game: the time, for ns.Recent. Once it is too late for an answer: late, or else all is
-- drawn again. late must look whether the answer came. delay: seconds until the game can begin, nil for none.
function ns.Asked(late, delay)
  C_Timer.After((delay or 0) + ns.ANSWER, late or ns.Refresh)
  return time()
end
-- Only the button, at once.
function ns.RefreshStep()
  if not ns.UI then return end
  buttonDrawn = true
  ns.UI.ShowStep()
end
function ns.Settle()
  if settling then return end
  local wait = {}
  settling = wait
  C_Timer.After(0.5, function() if settling == wait then ns.Settled() end end) -- the other event may never come
  if ns.UI and ns.UI.PauseCraftOffer then ns.UI.PauseCraftOffer() end
end
-- All is counted: no need to wait any longer.
function ns.Settled()
  if not settling then return end
  settling = nil
  ns.Refresh()
end
local STOPS = { ah = "Auctioneer", mail = "Mailbox", bank = "Banker" } -- named as in Questie. A vendor has its own name
-- The name of the stop whose window is open. Nil when none is.
function ns.StopHere()
  for where, name in pairs(STOPS) do if ns.at[where] then return name end end
  return (ns.at.merchant or ns.at.trainer) and UnitName("npc") or nil
end
function ns.Opened(where, host)
  if not ns.at[where] and where ~= "craft" then ns.Learn(STOPS[where] or UnitName("npc")) end
  ns.at[where] = true
  ns.Core.Unpass(where) -- he is there anyway
  if ns.UI then ns.UI.Dock(host) end
end
function ns.Closed(where)
  ns.at[where] = nil
  if ns.UI and ns.UI.frame and ns.UI.frame:IsShown() then ns.Core.Fresh() else ns.Refresh() end -- what was seen there may give work
end

ns.On("PLAYER_MONEY", ns.Refresh)
ns.On("BANKFRAME_OPENED", function() ns.Opened("bank") end)
ns.On("BANKFRAME_CLOSED", function() ns.Closed("bank") end)
