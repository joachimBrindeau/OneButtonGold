-- The log window, attached to the main one: what was really earned, and what happened each day.
local _, ns = ...
local UI = ns.UI

local frame, log -- the main window, and this one
local HAPPENED = { planned = "New plan for", bought = "Bought", failed = "Could not buy", crafted = "Crafted", posted = "Posted",
  sold = "Sold", expired = "Expired", cancelled = "Cancelled", changed = "Planned less", held = "On hold",
  skipped = "Left out recipes that need" }

-- What an entry of the log says at the right: money, or why.
local function outcome(e)
  if e.kind == "planned" then return "Expect " .. UI.Signed(e.gain, UI.Rounded) end
  if e.kind == "failed" then return "Purchase failed" end
  if e.kind == "posted" then return ns.Money(e.unit) .. " each" end
  if e.why or not e.copper then return e.why end
  return e.copper < 0 and "-" .. ns.Money(-e.copper) or GREEN_FONT_COLOR:WrapTextInColorCode("+" .. ns.Money(e.copper))
end

local function dayName(at)
  local day, now = ns.Day(at), time()
  if day == ns.Day(now) then return HONOR_TODAY end
  if day == ns.Day(now - 24 * 3600) then return HONOR_YESTERDAY end
  local d = date("*t", at)
  return FormatShortDate(d.day, d.month)
end

-- The first section of the log, closed until clicked: what was really earned, the money still in goods, and each product
-- we sold or tried to, the best first.
local function totalRows()
  local earned, tied, products = ns.Mail.Earned(), 0, {}
  for _, p in pairs(ns.char.posted) do tied = tied + p.cost end
  local before = earned or 0 -- earned before products were counted
  for id, t in pairs(ns.char.totals) do
    before = before - t.profit
    products[#products + 1] = { id = id, item = { total = t }, note = UI.Signed(t.profit, UI.Rounded),
      lead = t.sold + t.unsold > 0 and ("Sold %d of %d "):format(t.sold, t.sold + t.unsold) or "Cancelled ", text = ns.Name(id) }
  end
  if not earned and tied == 0 and #products == 0 then return {} end
  local rows = { { phase = "logTotal", text = "All time", active = true, note = earned and "Earned " .. UI.Signed(earned, UI.Rounded) } }
  if not UI.open.logTotal then return rows end
  if tied > 0 then rows[#rows + 1] = { lead = "", text = "Cost of goods in auctions or mail", note = UI.Rounded(tied) } end
  table.sort(products, function(a, b)
    local x, y = a.item.total.profit, b.item.total.profit
    if x ~= y then return x > y end
    return a.id < b.id
  end)
  for _, p in ipairs(products) do rows[#rows + 1] = p end
  if math.abs(before) > 1 then rows[#rows + 1] = { lead = "", text = "Earlier sales", note = UI.Signed(before, UI.Rounded) } end
  return rows
end

-- Under All time, newest first: one section for each day, open until clicked, with what that day earned.
local function logRows()
  local rows, day, earned = totalRows(), nil, nil
  for i = #ns.char.log, 1, -1 do
    local e = ns.char.log[i]
    local key = "log" .. ns.Day(e.at)
    if not day or day.phase ~= key then
      day, earned = { phase = key, text = dayName(e.at), active = true }, nil
      if UI.open[key] == nil then UI.open[key] = true end
      rows[#rows + 1] = day
    end
    if e.profit then
      earned = (earned or 0) + e.profit
      day.note = "Earned " .. UI.Signed(earned, UI.Rounded)
    end
    if UI.open[key] then
      local t = date("*t", e.at)
      rows[#rows + 1] = { id = e.id, item = { logged = e }, note = outcome(e),
        lead = ("%s  %s %s"):format(GRAY_FONT_COLOR:WrapTextInColorCode(GameTime_GetFormattedTime(t.hour, t.min, true)), HAPPENED[e.kind],
          e.qty and ("%d "):format(e.qty) or ""),
        text = e.kind == "planned" and UI.Rounded(-e.copper) or e.id and ns.Name(e.id) or e.name }
    end
  end
  return rows
end

function UI.DrawLog()
  if not log:IsShown() or log.drawn == ns.logged then return end
  log.drawn = ns.logged
  local rows = logRows()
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
