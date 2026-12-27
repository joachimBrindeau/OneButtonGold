-- Presents the current plan as an expandable list.
local _, ns = ...

local current

local function noteOf(phase, i)
  if i.never then return "" end
  if i.why then return i.why end
  if i.learn then return "+" .. ns.Money(i.learn.gain) .. " a plan" end
  if phase == "post" and i.line and i.line.held then return RED_FONT_COLOR:WrapTextInColorCode(ns.LOSS:format(ns.Money(i.line.held))) end
  local done = i.done or i.bags and i.bags + i.mail
  return done and ("%d of %d"):format(done, done + i.qty) or "x" .. i.qty
end

-- One row per phase, and one per item under the phases that are open. An empty plan says why.
function ns.UI.PlanRows(active)
  active = ns.Core.Scanning() and current or active -- the main button tells how far
  if active ~= current then
    if ns.UI.open[current] == "auto" then ns.UI.open[current] = nil end
    current = active
    if active and not ns.UI.open[active] then ns.UI.open[active] = "auto" end
  end
  local rows, phases, plan = {}, ns.Core.Phases(), ns.char.plan
  local why = #ns.Lines() == 0 and (ns.Core.Planning() and { { "Loading your items..." } } or plan and plan.why) or #phases == 0 and { { "Nothing to do yet" } } or {}
  for i, w in ipairs(why) do
    rows[i] = { text = w[1], note = w[2], active = i == 1, icon = ns.UI.NOTE_ICON }
  end
  for _, p in ipairs(phases) do
    local n, seconds = #p.items, p.seconds or 0
    local note = p.note or (n == 1 and "1 item" or n .. " items") .. (seconds >= 60 and ", " .. SecondsToTime(math.max(90, seconds), true, false, 1) or "")
    local lines = {}
    for at, i in ipairs(p.items) do lines[at] = ns.UI.Item({ id = i.id, item = i, note = noteOf(p.key, i) }) end
    ns.UI.Section(rows, p.key, p.label, note, lines, p.key == active)
  end
  return rows
end
