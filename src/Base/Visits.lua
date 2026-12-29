-- Tracks the windows open at each stop.
local _, ns = ...

ns.at = {} -- which windows are open: ah, mail, merchant, trainer, craft, bank

local settling -- goods and counts change in separate events: between those, the lists would be wrong
function ns.Settling() return settling end
function ns.Refresh() if ns.UI and not settling then ns.UI.Refresh() end end
-- Only the button: the list stays the same.
function ns.RefreshStep() if ns.UI then ns.UI.ShowStep() end end
function ns.Settle()
  if settling then return end
  settling = true
  C_Timer.After(0.5, function() settling = nil ns.Refresh() end)
  if ns.UI and ns.UI.PauseCraftOffer then ns.UI.PauseCraftOffer() end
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
