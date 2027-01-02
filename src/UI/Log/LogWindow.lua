-- Manages the log window beside the main window.
local _, ns = ...

function ns.UI.DrawLog(rate, left)
  if not ns.UI.log:IsShown() then return end
  local stats = ns.UI.LogPlanStats(ns.char.plan, rate, left)
  local tied = ns.AtWork()
  ns.UI.ShowEarned(ns.UI.log.gold, tied > 0 and "Gold at work " .. ns.Rounded(tied) or "")
  local state = ns.Day(time()) .. " " .. ns.logged .. " " .. tied
  for _, s in ipairs(stats) do state = state .. (" %q %q"):format(s.text, s.note) end
  if ns.UI.log.drawn == state then return end
  ns.UI.log.drawn = state
  ns.UI.ShowRows(ns.UI.log, ns.UI.LogRows(stats))
end

function ns.UI.CreateLog(main)
  ns.UI.log = ns.UI.NewWindow("OneButtonGoldLogFrame", "Log", "logSize", { main = main, list = true, insetTop = 28, insetBottom = 30 })
  ns.UI.CreateGoldBar(ns.UI.log) -- what was earned in all, as under the main window
  ns.UI.log:HookScript("OnShow", function()
    ns.UI.log.drawn = nil -- the day may have changed
    ns.UI.DrawLog(ns.Time.PerHour(ns.char.plan))
  end)
end
