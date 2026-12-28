-- Presents the current plan as an expandable list.
local _, ns = ...

local current

-- What an item says at the right. Then its amount, which goes after the name, unless the right side is about it.
local function noteOf(i)
  if i.never or i.why then return i.advice or i.why, i.why and i.qty > 0 and i.qty or nil end
  if i.learn and i.learn.stop then -- on the route of a collector
    local l = i.learn
    return l.needs and l.needs[1] or i.short and "Not enough of its currency" or l.from == "drop" and ns.Collector.Chance(l) or l.ask and "Ask the trainer"
      or l.cost and (l.about and "about " or "") .. (l.cost + #(l.costs or {}) > 0 and ns.Sources.CostText(l.cost, l.costs) or "Free") or ""
  end
  if i.learn and i.learn.cap then return ("+%d skill possible"):format(i.learn.room) end
  if i.learn and i.learn.points then return ("about +%d skill"):format(math.max(1, math.floor(i.learn.points + 0.5))) end
  if i.learn then return ns.Signed(i.learn.gain, ns.Rounded) .. " a plan" end
  local done = i.done or i.bags and i.bags + i.mail
  if done then return ("%d of %d"):format(done, done + i.qty) end
  return i.line and i.line.held and RED_FONT_COLOR:WrapTextInColorCode(ns.LOSS:format(ns.Money(i.line.held))) or nil, i.qty
end

-- One row per phase, and one per item under the phases that are open. An empty plan says why.
function ns.UI.PlanRows(active)
  -- During a scan the list stays as it is: the main button tells how far.
  active = ns.Core.Scanning() and current or active
  if active ~= current then
    if ns.UI.open[current] == "auto" then ns.UI.open[current] = nil end
    current = active
    if active and not ns.UI.open[active] then ns.UI.open[active] = "auto" end
  end
  local rows, phases, plan = {}, ns.Core.Phases(), ns.char.plan
  local why = #ns.Lines() == 0 and (ns.Core.Planning() and { { "Loading your items..." } } or plan and plan.why) or {}
  for i, w in ipairs(why) do rows[i] = ns.UI.Line(w[1], w[2], ns.UI.NOTE_ICON, { active = i == 1 }) end
  local totals = ns.Collector.Totals()
  if totals then
    table.insert(rows, 1, ns.UI.Line(totals.name .. " recipes", ("%d of %d"):format(totals.known, totals.all), ns.UI.NOTE_ICON, { active = true }))
    for _, addon in ipairs({ { ns.HasDrops(), "Add ForeverDB to see drop chances" }, { GetLibQuestieDB, "Add Questie to find recipes and places" },
      { ATTC, "Add AllTheThings to find trainers and costs" } }) do
      if not addon[1] then rows[#rows + 1] = ns.UI.Line(addon[2], nil, ns.UI.NOTE_ICON) end
    end
  end
  for _, p in ipairs(phases) do
    local n, seconds = #p.items, p.seconds or 0
    local note = p.note or (n == 1 and "1 item" or n .. " items") .. (seconds >= 60 and ", " .. SecondsToTime(math.max(90, seconds), true, false, 1) or "")
    local lines = {}
    for at, i in ipairs(p.items) do
      local right, qty = noteOf(i)
      lines[at] = ns.UI.Item({ id = i.id, name = i.name, item = i, note = right, qty = qty })
    end
    ns.UI.Section(rows, p.key, p.label, note, lines, p.key == active)
  end
  return rows
end
