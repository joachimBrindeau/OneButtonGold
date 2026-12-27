-- The log window, attached to the main one: what was really earned, and what happened each day.
local _, ns = ...

local frame -- the main window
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
local function planStats(plan)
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
local function logRows(stats)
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

function ns.UI.DrawLog()
  local stats = planStats(ns.char.plan) -- also while closed: the time of the whole plan is known only at its start
  local state = ns.logged
  for _, s in ipairs(stats) do state = state .. " " .. s.note end
  if not ns.UI.log:IsShown() or ns.UI.log.drawn == state then return end
  ns.UI.log.drawn = state
  local rows = logRows(stats)
  ns.UI.log.empty:SetShown(#rows == 0)
  ns.UI.ShowRows(ns.UI.log, rows)
end

-- At the right of the main window, or at its left when the screen ends there. As high, until the player gives it a size.
function ns.UI.PlaceLog()
  if not ns.UI.log:IsShown() then return end
  local fits = (frame:GetRight() or 0) + ns.UI.log:GetWidth() <= UIParent:GetRight()
  local side, other, gap = fits and "LEFT" or "RIGHT", fits and "RIGHT" or "LEFT", fits and 4 or -4
  ns.UI.log:ClearAllPoints()
  ns.UI.log:SetPoint("TOP" .. side, frame, "TOP" .. other, gap, 0)
  if not ns.db.logSize then ns.UI.log:SetPoint("BOTTOM" .. side, frame, "BOTTOM" .. other, gap, 0) end
end

-- Looks like Blizzard's Transfer Log, in the currency tab.
function ns.UI.CreateLog(main)
  frame = main
  ns.UI.log = ns.UI.NewWindow("NextGoldLogFrame", "Log", frame, "ButtonFrameTemplate", "logSize")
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
  frame:HookScript("OnDragStop", ns.UI.PlaceLog)
end
