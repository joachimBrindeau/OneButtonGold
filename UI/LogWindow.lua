-- The log window, attached to the main one: what was really earned, and what happened each day.
local _, ns = ...
local UI = ns.UI

local frame, log -- the main window, and this one
local HAPPENED = { planned = "New plan", bought = "Bought", failed = "Not bought", crafted = "Crafted", posted = "Posted",
  sold = "Sold", expired = "Expired", cancelled = "Cancelled", changed = "Planned less", held = "On hold",
  skipped = "No tool" }

-- What an entry of the log says at the right: money, or why.
local function outcome(e)
  if e.kind == "planned" then return "Expect " .. UI.Signed(e.gain, UI.Rounded) end
  if e.kind == "posted" then return ns.Money(e.unit) .. " each" end
  if e.profit then return UI.Signed(e.profit, UI.Rounded) end
  return e.why or e.copper and (e.copper < 0 and "-" or "Received ") .. UI.Rounded(math.abs(e.copper))
end

local function dayName(at)
  local day, now = ns.Day(at), time()
  if day == ns.Day(now) then return HONOR_TODAY end
  if day == ns.Day(now - 24 * 3600) then return HONOR_YESTERDAY end
  local d = date("*t", at)
  return FormatShortDate(d.day, d.month)
end

-- Every line above the days looks the same: what it is at the left, the value at the right.
local function stat(text, note, id, item) return { text = text, note = note, id = id, item = item, plain = true } end

-- The plan: what it costs and should earn, the time it still takes, and what all of it should earn an hour.
local function planStats(plan)
  if not plan or plan.spend <= 0 then return {} end
  local left = ns.Time.Left() -- also sets plan.time
  return { stat("Spend", UI.Rounded(plan.spend)), stat("Expect", UI.Signed(plan.profit, UI.Rounded)),
    left > 0 and stat("Time", SecondsToTime(math.max(60, left), true, false, 2)) or nil,
    left > 0 and (plan.time or 0) > 0 and stat("Expect per hour", UI.Signed(plan.profit * 3600 / plan.time, UI.Rounded)) or nil }
end

-- Adds a section, open until clicked, with what it earned at the right. None when there is nothing to tell.
local function addSection(rows, key, text, earned, lines)
  if not (earned or lines[1]) then return end
  if UI.open[key] == nil then UI.open[key] = true end
  rows[#rows + 1] = { phase = key, text = text, active = true, note = earned and "Earned " .. UI.Signed(earned, UI.Rounded) }
  for _, l in ipairs(UI.open[key] and lines or {}) do rows[#rows + 1] = l end
end

-- Status: what was really earned, and the cost of goods in auctions or mail.
-- Items: the profit of each product we sold or tried to, the best first. Its tooltip has the counts.
local function addTotals(rows)
  local stats, earned, tied, items, fromItems = {}, ns.Mail.Earned(), 0, {}, 0
  for _, p in pairs(ns.char.posted) do tied = tied + p.cost end
  for id, t in pairs(ns.char.totals) do
    fromItems = fromItems + t.profit
    items[#items + 1] = stat(("%s x%d"):format(ns.Name(id), t.sold), UI.Signed(t.profit, UI.Rounded), id, { total = t })
  end
  table.sort(items, function(a, b)
    local x, y = a.item.total.profit, b.item.total.profit
    return x > y or x == y and a.id < b.id
  end)
  if tied > 0 then stats[#stats + 1] = stat("Unsold goods", UI.Rounded(tied)) end
  local before = (earned or 0) - fromItems -- earned before products were counted
  if math.abs(before) > 1 then stats[#stats + 1] = stat("Earlier sales", UI.Signed(before, UI.Rounded)) end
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
    local name = e.kind == "planned" and "Spend " .. UI.Rounded(-e.copper) or e.id and ns.Name(e.id) or e.name
    lines[#lines + 1] = { id = e.id, item = { logged = e }, note = outcome(e), lead = HAPPENED[e.kind], icon = not e.id and UI.NOTE_ICON,
      text = name .. (e.qty and " x" .. e.qty or "") }
    if e.profit then earned = (earned or 0) + e.profit end
    if not older or ns.Day(older.at) ~= ns.Day(e.at) then
      addSection(rows, "log" .. ns.Day(e.at), dayName(e.at), earned, lines)
      lines, earned = {}, nil
    end
  end
  return rows
end

function UI.DrawLog()
  local stats = planStats(ns.char.plan) -- also while closed: the time of the whole plan is known only at its start
  local state = ns.logged
  for _, s in ipairs(stats) do state = state .. " " .. s.note end
  if not log:IsShown() or log.drawn == state then return end
  log.drawn = state
  local rows = logRows(stats)
  log.empty:SetShown(#rows == 0)
  log.list:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
end

-- At the right of the main window, or at its left when the screen ends there. As high, until the player gives it a size.
function UI.PlaceLog()
  if not log:IsShown() then return end
  local fits = (frame:GetRight() or 0) + log:GetWidth() <= UIParent:GetRight()
  local side, other, gap = fits and "LEFT" or "RIGHT", fits and "RIGHT" or "LEFT", fits and 4 or -4
  log:ClearAllPoints()
  log:SetPoint("TOP" .. side, frame, "TOP" .. other, gap, 0)
  if not ns.db.logSize then log:SetPoint("BOTTOM" .. side, frame, "BOTTOM" .. other, gap, 0) end
end

-- Looks like Blizzard's Transfer Log, in the currency tab.
function UI.CreateLog(main)
  frame = main
  log = UI.NewWindow("NextGoldLogFrame", "Log", frame, "ButtonFrameTemplate", "logSize")
  UI.log = log
  log:SetDontSavePosition(true) -- resizing would make the game put it back by itself. Its place is beside the main window
  log.TopTileStreaks:Hide()
  log.Inset:ClearAllPoints()
  log.Inset:SetPoint("TOPLEFT", 11, -28)
  log.Inset:SetPoint("BOTTOMRIGHT", -6, 22) -- leaves room for the grip
  local background = log:CreateTexture(nil, "BACKGROUND")
  background:SetAtlas("transfer-log-background")
  background:SetAllPoints(log.Inset)
  log.empty = UI.Text(log, "GameFontNormalMed2", "CENTER")
  log.empty:SetText("Nothing happened yet")
  UI.CreateList(log)
  log:SetScript("OnShow", function()
    log.drawn = nil -- the day may have changed
    UI.PlaceLog()
    UI.DrawLog()
  end)
  frame:HookScript("OnDragStop", UI.PlaceLog)
end
