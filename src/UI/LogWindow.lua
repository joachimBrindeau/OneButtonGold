-- Manages the log window beside the main window.
local _, ns = ...

function ns.UI.DrawLog()
  local stats = ns.UI.LogPlanStats(ns.char.plan) -- also while closed: the time of the whole plan is known only at its start
  local state = ns.logged
  for _, s in ipairs(stats) do state = state .. " " .. s.note end
  if not ns.UI.log:IsShown() or ns.UI.log.drawn == state then return end
  ns.UI.log.drawn = state
  local rows = ns.UI.LogRows(stats)
  ns.UI.log.empty:SetShown(#rows == 0)
  ns.UI.ShowRows(ns.UI.log, rows)
end

-- At the right of the main window, or at its left when the screen ends there. As high, until the player gives it a size.
function ns.UI.PlaceLog()
  if not ns.UI.log:IsShown() then return end
  local fits = (ns.UI.frame:GetRight() or 0) + ns.UI.log:GetWidth() <= UIParent:GetRight()
  local side, other, gap = fits and "LEFT" or "RIGHT", fits and "RIGHT" or "LEFT", fits and 4 or -4
  ns.UI.log:ClearAllPoints()
  ns.UI.log:SetPoint("TOP" .. side, ns.UI.frame, "TOP" .. other, gap, 0)
  if not ns.db.logSize then ns.UI.log:SetPoint("BOTTOM" .. side, ns.UI.frame, "BOTTOM" .. other, gap, 0) end
end

-- Looks like Blizzard's Transfer Log, in the currency tab.
function ns.UI.CreateLog(main)
  ns.UI.log = ns.UI.NewWindow("NextGoldLogFrame", "Log", main, "ButtonFrameTemplate", "logSize")
  ns.UI.log:SetDontSavePosition(true) -- resizing would make the game put it back by itself. Its place is beside the main window
  ns.UI.log.TopTileStreaks:Hide()
  ns.UI.log.Inset:ClearAllPoints()
  ns.UI.log.Inset:SetPoint("TOPLEFT", 11, -28)
  ns.UI.log.Inset:SetPoint("BOTTOMRIGHT", -6, 22) -- leaves room for the grip
  local background = ns.UI.log:CreateTexture(nil, "BACKGROUND")
  background:SetAtlas("transfer-log-background")
  background:SetAllPoints(ns.UI.log.Inset)
  ns.UI.log.empty = ns.UI.Text(ns.UI.log, "GameFontNormalMed2", "CENTER")
  ns.UI.log.empty:SetText("Nothing happened yet")
  ns.UI.log:SetScript("OnShow", function()
    ns.UI.log.drawn = nil -- the day may have changed
    ns.UI.PlaceLog()
    ns.UI.DrawLog()
  end)
  main:HookScript("OnDragStop", ns.UI.PlaceLog)
end
