-- Presents the current plan as an expandable list.
local _, ns = ...

local current

-- prof: the profession, when it must be named.
function ns.UI.Skill(points, prof) return ("about +%d %s"):format(math.max(1, math.floor(points + 0.5)), prof or "skill") end

-- The colour that Blizzard's recipe list gives to the skill of one craft, see pointsOf() in Recipes/Known.lua.
local function difficulty(points)
  return points >= 1 and DIFFICULT_DIFFICULTY_COLOR or points > 0.5 and FAIR_DIFFICULTY_COLOR or EASY_DIFFICULTY_COLOR
end

-- The same for a recipe on the route of a collector: what it needs first, else how to get it.
local function routeNote(l, short)
  if type(short) == "string" then return short end
  if l.needs then
    local need = l.needs[1] .. (l.needs[2] and (" +%d more"):format(#l.needs - 1) or "")
    if l.farm and l.costs then need = need .. ", " .. ns.Sources.CostText(0, l.costs) end
    return need
  end
  if short then return "Not enough of its currency" end
  if l.from == "drop" then return ns.Collector.Chance(l) end
  if l.ask then
    local price = l.from == "trainer" and "Ask the trainer" or "Price unknown"
    return l.farm and l.costs and price .. ", " .. ns.Sources.CostText(0, l.costs) or price
  end
  if not l.cost then return "" end -- no known source
  if l.cost + #(l.costs or {}) == 0 then return l.from == "quest" and "Quest" or "Free" end
  return ns.Sources.CostText(l.cost, l.costs)
end

-- What an item says at the right. Then its amount, which goes after the name, unless the right side is about it.
local function noteOf(i)
  if i.note then return i.note, i.qty end
  if i.never or i.why then return i.advice or i.why, i.why and i.qty > 0 and i.qty or nil end
  if ns.UI.OnRoute(i.learn) then return routeNote(i.learn, i.short) end
  if i.learn and i.learn.cap then return ("+%d skill possible"):format(i.learn.room) end
  if i.learn and i.learn.points then return ns.UI.Skill(i.learn.points) end
  if i.learn then return ns.Signed(i.learn.gain, ns.Rounded) .. " a plan" end
  local progress = ns.ItemProgress(i)
  if i.points then return difficulty(i.points):WrapTextInColorCode(progress or "Gives skill"), not progress and i.qty or nil end
  if progress then return progress end
  return i.line and i.line.held and RED_FONT_COLOR:WrapTextInColorCode(ns.LOSS:format(ns.Money(i.line.held))) or nil, i.qty
end

ns.UI.EMPTY = "Nothing to do yet"
-- The optional addons that are missing, and what each would add. They never lock the plan.
function ns.UI.AddonLines()
  local lines = {}
  for i, a in ipairs(ns.MissingAddons()) do
    lines[i] = ns.UI.Line((a.off and "Turn on or update " or "Optional addon: ") .. a.name, a.about, "Interface\\RaidFrame\\ReadyCheck-Waiting")
  end
  return lines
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
  for prof, loss in pairs(plan and plan.needs and ns.Core.PaysForSkill() and plan.needs or {}) do
    if loss > (ns.char.loss or 0) then
      rows[#rows + 1] = ns.UI.Line(prof .. ": accept a higher loss in the gear", ns.Money(loss) .. " a point", ns.UI.NOTE_ICON)
    end
  end
  local totals = ns.Collector.Totals()
  local exchange = ns.Exchanges.Missing()
  if totals then
    table.insert(rows, 1, ns.UI.Line(totals.name .. " recipes", ("%d of %d"):format(totals.known, totals.all), ns.UI.NOTE_ICON, { active = true }))
  end
  if exchange then rows[#rows + 1] = ns.UI.Line("Deliveries need", exchange, ns.UI.NOTE_ICON) end
  for _, p in ipairs(phases) do
    local n, seconds = #p.items, p.seconds or 0
    local note = p.note or ns.Many(n, "item") .. (seconds >= 60 and ", " .. ns.Duration(seconds, true) or "")
    local lines = {}
    for at, i in ipairs(p.items) do
      local right, qty = noteOf(i)
      lines[at] = ns.UI.Item({ id = i.id, name = i.name, item = i, note = right, qty = qty })
    end
    ns.UI.Section(rows, p.key, p.label, note, lines, p.key == active)
  end
  local addons = ns.UI.AddonLines()
  if addons[1] then
    if #rows == 0 then rows[1] = ns.UI.Line(ns.UI.EMPTY, nil, ns.UI.NOTE_ICON, { active = true }) end
    ns.UI.Section(rows, "addons", "Set up more addons", #addons .. " missing", addons)
  end
  return rows
end
