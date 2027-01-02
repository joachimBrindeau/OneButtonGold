-- Presents the current plan as an expandable list.
local _, ns = ...

local current

-- prof: the profession, when it must be named.
function ns.UI.Skill(points, prof) return ("about +%d %s"):format(math.max(1, Round(points)), prof or "skill") end

-- The colour that Blizzard's recipe list gives to the skill of one craft, see pointsOf() in Recipes/Known.lua.
local function difficulty(points)
  return points >= 1 and DIFFICULT_DIFFICULTY_COLOR or points > 0.5 and FAIR_DIFFICULTY_COLOR or EASY_DIFFICULTY_COLOR
end

-- A recipe on the route of a collector, or one to farm: what it needs first, else how to get it.
-- named: its section already says where it comes from.
local function routeNote(l, short, named)
  if type(short) == "string" then return short end
  if l.needs then
    return l.needs[1] .. (l.needs[2] and (" +%d more"):format(#l.needs - 1) or "") .. (l.farm and l.costs and ", " .. ns.UI.CostOf(l) or "")
  end
  if short then return "Not enough of its currency" end
  if l.from == "drop" then return ns.Collector.Chance(l) end
  if not l.from then return "" end -- no known source
  if l.from == "quest" then return ns.UI.CostOf(l) or not named and "Quest" or nil end
  return ns.UI.CostOf(l) or "Free"
end

-- What an item says at the right. Then its amount, which goes after the name, unless the right side is about it.
local function noteOf(i, named)
  if i.note then return i.note, i.qty end
  if i.never or i.why then return i.advice or i.why, i.why and i.qty > 0 and i.qty or nil end
  if ns.UI.OnRoute(i.learn) then return routeNote(i.learn, i.short, named) end
  if i.learn and i.learn.cap then return ("+%d skill possible"):format(i.learn.room) end
  -- A recipe for later says the skill it waits for, whatever it is worth.
  local needs = i.learn and i.learn.skill and ", needs skill " .. i.learn.skill or ""
  if i.learn and i.learn.points then return ns.UI.Skill(i.learn.points) .. needs end
  if i.learn then return ns.Signed(i.learn.gain, ns.Rounded) .. " a plan" .. needs end
  local progress = ns.ItemProgress(i)
  if i.points then return difficulty(i.points):WrapTextInColorCode(progress or "Gives skill"), not progress and i.qty or nil end
  if progress then return progress end
  return i.line and i.line.held and RED_FONT_COLOR:WrapTextInColorCode(ns.LOSS:format(ns.Money(i.line.held))) or nil, i.qty
end

-- The first column of a section, the same as what happened has in the log, by the lead of its phase: what a kept item is kept for,
-- who sells one to buy, what one to fetch is for, where a recipe comes from, or what was refused. Empty while nobody knows, so that the names line up.
local KEPT = { sale = "Future sale", craft = "Future craft", tool = "Tool", own = "Own use" }
local USE = { craft = "For a craft", tool = "Tool", delivery = "For delivery", post = "To post", vendor = "To vendor", back = "Returned", left = "Left over" }
local FROM = { vendor = "Vendor", trainer = "Trainer", ah = "AH", quest = "Quest", drop = "Drop", bags = "In your bags", craft = "Your plan" }
local REFUSED = { craft = "Craft", recipe = "Recipe", sale = "Sale", delivery = "Delivery", bag = "Bag" }
local LEAD = {
  kept = function(i) return KEPT[i.kept] or "" end,
  seller = function(i) return i.source == "ah" and FROM.ah or i.seller or FROM.vendor end,
  use = function(i) return USE[i.use] or "" end,
  from = function(i) return FROM[i.learn.from] or "" end,
  refused = function(i) return REFUSED[i.refused] or "" end,
}
local BUYING = { vendor = "buy", ah = "buy" } -- the steps whose goods share one section

-- The optional addons that are missing, and what each would add. They never lock the plan.
function ns.UI.AddonLines()
  local lines = {}
  for i, a in ipairs(ns.MissingAddons()) do
    lines[i] = ns.UI.Line((a.off and "Turn on or update " or "Optional addon: ") .. a.name, a.about, ns.UI.TO_DO_ICON)
  end
  return lines
end

-- One row per phase, and one per item under the phases that are open. An empty plan says why.
function ns.UI.PlanRows(active)
  -- During a scan the list stays as it is: the main button tells how far.
  active = ns.Core.Scanning() and current or BUYING[active] or active
  if active ~= current then
    if ns.UI.open[current] == "auto" then ns.UI.open[current] = nil end
    current = active
    if active and not ns.UI.open[active] then ns.UI.open[active] = "auto" end
  end
  local rows, plan, totals, exchange = {}, ns.char.plan, ns.Collector.Totals(), ns.Exchanges.Missing()
  local function tell(text, note, stands) rows[#rows + 1] = ns.UI.Line(text, note, ns.UI.NOTE_ICON, { active = stands }) end
  local suggestion = ns.Core.Suggestion()
  if suggestion then rows[1] = ns.UI.Line("Click to refresh your plan", suggestion, ns.UI.TO_DO_ICON, { item = { refresh = true } }) end
  if totals then tell(totals.name .. " recipes", ns.Of(totals.known, totals.all), true) end
  local why = #ns.Lines() == 0 and not ns.Core.Planning() and plan and plan.why or {}
  for i, w in ipairs(why) do tell(w[1], w[2], i == 1) end
  for _, n in ipairs(ns.Core.LossNeeded()) do tell(n.prof .. ": accept a higher loss in the gear", ns.Money(n.loss) .. " a point") end
  if exchange then tell("Deliveries need", exchange) end
  for _, p in ipairs(ns.Core.Phases()) do
    local n, seconds = #p.items, p.seconds or 0
    local note = p.note or ns.Many(n, "item") .. (seconds >= 60 and ", " .. ns.Duration(seconds, "rough") or "")
    local lines = {}
    for at, i in ipairs(p.items) do
      local right, qty = noteOf(i, p.lead == "from")
      local count
      if p.lead == "seller" then right, qty, count = i.note, nil, i.qty end -- what is left to buy, and what it costs: the tooltip tells the rest
      lines[at] = ns.UI.Item({ id = i.id, name = i.name, item = i, note = right, qty = qty, count = count, lead = LEAD[p.lead] and LEAD[p.lead](i) })
    end
    ns.UI.Section(rows, p.key, p.label, note, lines, p.key == active)
  end
  if #rows == 0 and not ns.Core.Planning() then tell("Nothing to do yet", nil, true) end
  local addons = ns.UI.AddonLines()
  if addons[1] then ns.UI.Section(rows, "addons", "Set up more addons", #addons .. " missing", addons) end
  return rows
end
