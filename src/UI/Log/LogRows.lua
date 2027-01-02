-- Presents the log as sections of results.
local _, ns = ...

local HAPPENED = { planned = "New plan", bought = "Bought", failed = "Not bought", crafted = "Crafted", learned = "Learned", posted = "Posted",
  sold = "Sold", expired = "Expired", cancelled = "Cancelled", changed = "Planned less", held = "On hold",
  skipped = "No tool", targetless = "No item", vendored = "To vendor", delivered = "Delivered" }

-- What an entry of the log says at the right: money, or why.
local function outcome(e)
  if e.kind == "planned" then return "Expect " .. ns.Signed(e.gain, ns.Rounded) end
  if e.kind == "posted" then return e.unit and ns.Money(e.unit) .. " each" or "No buyout" end
  if e.profit then return ns.Signed(e.profit, ns.Rounded) end
  return e.why or e.copper and (e.copper < 0 and "-" or "Received ") .. ns.Rounded(math.abs(e.copper))
end

-- The one row for a product in the log, in a day or in Items. e: an entry of the log, or the same with total, its counts since the start.
local function logItem(e)
  return ns.UI.Item({ id = e.id, name = e.kind == "planned" and "Spend " .. ns.Rounded(-e.copper) or not e.id and e.name or nil,
    qty = e.qty, lead = HAPPENED[e.kind], note = outcome(e), item = { logged = e } })
end

local function dayName(at)
  local day, now = ns.Day(at), time()
  if day == ns.Day(now) then return HONOR_TODAY end
  -- Around noon of the day before: a day can have 23 or 25 hours.
  if day == ns.Day(now - (date("*t", now).hour + 12) * SECONDS_PER_HOUR) then return HONOR_YESTERDAY end
  local d = date("*t", at)
  return FormatShortDate(d.day, d.month)
end

-- The plan: what it costs and should earn, the time it still takes, and what all of it should earn an hour.
function ns.UI.LogPlanStats(plan, rate, left)
  if not plan then return {} end
  if plan.spend <= 0 and left <= 0 then return {} end
  local rows = { ns.UI.Line("Spend", ns.Rounded(plan.spend)), ns.UI.Line("Expect", ns.Signed(ns.Time.Projected(plan), ns.Rounded)),
    left > 0 and ns.UI.Line("Time", ns.Duration(left)) or nil,
    rate and ns.UI.Line("Expect per hour", ns.Signed(rate, ns.Rounded)) or nil }
  local profs = GetKeysArray(plan.points or {})
  table.sort(profs)
  for _, prof in ipairs(profs) do
    rows[#rows + 1] = ns.UI.Line("Expect " .. prof, ns.UI.Skill(plan.points[prof]))
  end
  return rows
end

-- Adds a section, open until clicked, with what it earned at the right. None when there is nothing to tell.
local function addSection(rows, key, text, earned, lines)
  if not (earned or lines[1]) then return end
  if ns.UI.open[key] == nil then ns.UI.open[key] = true end
  ns.UI.Section(rows, key, text, ns.UI.EarnedText(earned), lines, true)
end

-- Status: what was really earned, and the gold at work.
-- Items: the profit of each product we sold or tried to, the best first. Its tooltip has the counts.
local function addTotals(rows, tied)
  local stats, earned, items, fromItems = {}, ns.Ledger.Earned(), {}, 0
  for id, t in pairs(ns.char.totals) do
    fromItems = fromItems + t.profit
    local kind = t.sold > 0 and "sold" or t.unsold > 0 and "expired" or "cancelled"
    local qty = kind == "sold" and t.sold or kind == "expired" and t.unsold or nil
    items[#items + 1] = logItem({ kind = kind, id = id, qty = qty, profit = t.profit, total = t })
  end
  table.sort(items, function(a, b)
    local x, y = a.item.logged.profit, b.item.logged.profit
    return x > y or x == y and a.id < b.id
  end)
  if tied > 0 then stats[#stats + 1] = ns.UI.Line("Gold at work", ns.Rounded(tied)) end
  local enchants = ns.char.enchantCost or 0
  if enchants > 0 then stats[#stats + 1] = ns.UI.Line("Enchants for skill", ns.Signed(-enchants, ns.Rounded)) end
  local before = (earned or 0) - fromItems + enchants -- earned before products were counted
  if math.abs(before) > 1 then stats[#stats + 1] = ns.UI.Line("Earlier sales", ns.Signed(before, ns.Rounded)) end
  addSection(rows, "logTotal", "Status", earned, stats)
  addSection(rows, "logItems", ITEMS, items[1] and fromItems, items)
end

-- Under those, newest first: one section for each day.
function ns.UI.LogRows(stats, tied)
  local rows, lines, earned = {}, {}, nil
  addSection(rows, "logPlan", "Current plan", nil, stats)
  addTotals(rows, tied)
  for i = #ns.char.log, 1, -1 do
    local e, older = ns.char.log[i], ns.char.log[i - 1]
    lines[#lines + 1] = logItem(e)
    if e.profit then earned = (earned or 0) + e.profit end
    if not older or ns.Day(older.at) ~= ns.Day(e.at) then
      addSection(rows, "log" .. ns.Day(e.at), dayName(e.at), earned, lines)
      lines, earned = {}, nil
    end
  end
  if #rows == 0 then rows[1] = ns.UI.Line("Nothing happened yet", nil, ns.UI.NOTE_ICON, { active = true }) end
  return rows
end
