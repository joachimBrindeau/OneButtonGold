-- Presents the log as sections of results.
local _, ns = ...

local HAPPENED = { planned = "New plan", bought = "Bought", failed = "Not bought", crafted = "Crafted", posted = "Posted",
  sold = "Sold", expired = "Expired", cancelled = "Cancelled", changed = "Planned less", held = "On hold",
  skipped = "No tool" }

-- What an entry of the log says at the right: money, or why.
local function outcome(e)
  if e.kind == "planned" then return "Expect " .. ns.UI.Signed(e.gain, ns.UI.Rounded) end
  if e.kind == "posted" then return ns.Money(e.unit) .. " each" end
  if e.profit then return ns.UI.Signed(e.profit, ns.UI.Rounded) end
  return e.why or e.copper and (e.copper < 0 and "-" or "Received ") .. ns.UI.Rounded(math.abs(e.copper))
end

local function dayName(at)
  local day, now = ns.Day(at), time()
  if day == ns.Day(now) then return HONOR_TODAY end
  if day == ns.Day(now - 24 * 3600) then return HONOR_YESTERDAY end
  local d = date("*t", at)
  return FormatShortDate(d.day, d.month)
end

-- A figure: what it is at the left, the value at the right.
local function stat(text, note) return { text = text, note = note } end

-- The plan: what it costs and should earn, the time it still takes, and what all of it should earn an hour.
function ns.UI.LogPlanStats(plan)
  if not plan or plan.spend <= 0 then return {} end
  local left = ns.Time.Left() -- also sets plan.time
  return { stat("Spend", ns.UI.Rounded(plan.spend)), stat("Expect", ns.UI.Signed(plan.profit, ns.UI.Rounded)),
    left > 0 and stat("Time", SecondsToTime(math.max(60, left), true, false, 2)) or nil,
    left > 0 and (plan.time or 0) > 0 and stat("Expect per hour", ns.UI.Signed(plan.profit * 3600 / plan.time, ns.UI.Rounded)) or nil }
end

-- Adds a section, open until clicked, with what it earned at the right. None when there is nothing to tell.
local function addSection(rows, key, text, earned, lines)
  if not (earned or lines[1]) then return end
  if ns.UI.open[key] == nil then ns.UI.open[key] = true end
  ns.UI.Section(rows, key, text, earned and "Earned " .. ns.UI.Signed(earned, ns.UI.Rounded), lines, true)
end

-- Status: what was really earned, and the cost of goods in auctions or mail.
-- Items: the profit of each product we sold or tried to, the best first. Its tooltip has the counts.
local function addTotals(rows)
  local stats, earned, tied, items, fromItems = {}, ns.Mail.Earned(), 0, {}, 0
  for _, p in pairs(ns.char.posted) do tied = tied + p.cost end
  for id, t in pairs(ns.char.totals) do
    fromItems = fromItems + t.profit
    local sold = t.sold > 0
    items[#items + 1] = ns.UI.Item({ id = id, qty = sold and t.sold or t.unsold, lead = sold and HAPPENED.sold or HAPPENED.expired,
      note = ns.UI.Signed(t.profit, ns.UI.Rounded), item = { total = t } })
  end
  table.sort(items, function(a, b)
    local x, y = a.item.total.profit, b.item.total.profit
    return x > y or x == y and a.id < b.id
  end)
  if tied > 0 then stats[#stats + 1] = stat("Unsold goods", ns.UI.Rounded(tied)) end
  local before = (earned or 0) - fromItems -- earned before products were counted
  if math.abs(before) > 1 then stats[#stats + 1] = stat("Earlier sales", ns.UI.Signed(before, ns.UI.Rounded)) end
  addSection(rows, "logTotal", "Status", earned, stats)
  addSection(rows, "logItems", ITEMS, items[1] and fromItems, items)
end

-- Under those, newest first: one section for each day.
function ns.UI.LogRows(stats)
  local rows, lines, earned = {}, {}, nil
  addSection(rows, "logPlan", "Current plan", nil, stats)
  addTotals(rows)
  for i = #ns.char.log, 1, -1 do
    local e, older = ns.char.log[i], ns.char.log[i - 1]
    lines[#lines + 1] = ns.UI.Item({ id = e.id, name = e.kind == "planned" and "Spend " .. ns.UI.Rounded(-e.copper) or not e.id and e.name or nil,
      qty = e.qty, lead = HAPPENED[e.kind], note = outcome(e), item = { logged = e } })
    if e.profit then earned = (earned or 0) + e.profit end
    if not older or ns.Day(older.at) ~= ns.Day(e.at) then
      addSection(rows, "log" .. ns.Day(e.at), dayName(e.at), earned, lines)
      lines, earned = {}, nil
    end
  end
  return rows
end
