-- One window, one plan, one button. Built only from Blizzard templates.
local _, ns = ...
local C = ns.Core
local UI = {}
ns.UI = UI

local frame, current
local log -- the log window, attached to the main one
local open = { changes = true } -- also the sections of the log. Only an automatically opened row closes when its step ends
local cast -- lies over the main button when the step casts a spell, which addon code may not do
local INTERACT = "INTERACTTARGET" -- the game's own key to talk to someone, or to open a mailbox
local offered -- the spell it casts now, or INTERACT while the player's key does that
local offerSpell -- below
local listener, keyNote -- takes the next key press for the next step, and what its row says meanwhile
local hover -- the same for the craft under the mouse: lies over its row

local LESSONS = { vendor = "a vendor", ah = "the Auction House" }
local ROW_HIGHLIGHT = "Interface\\QuestFrame\\UI-QuestTitleHighlight"
local LOADING = { { "Loading your items...", "" } }
local IDLE = { { "Nothing to do yet", "" } }
local WIDTH = 380 -- the smallest: the money line fits
local HAPPENED = { planned = "New plan for", bought = "Bought", failed = "Could not buy", crafted = "Crafted", posted = "Posted",
  sold = "Sold", expired = "Expired", cancelled = "Cancelled", changed = "Planned less", held = "On hold",
  skipped = "Left out recipes that need" }

-- Coppers say nothing in a sum of gold, nor silver in a hundred.
local function rounded(copper)
  local unit = copper >= 1000000 and 10000 or copper >= 10000 and 100 or 1
  return ns.Money(math.floor(copper / unit + 0.5) * unit)
end

local function signed(copper, money)
  return copper < 0 and RED_FONT_COLOR:WrapTextInColorCode("-" .. money(-copper)) or "+" .. money(copper)
end

local function addValue(label, value) GameTooltip:AddDoubleLine(label, value, nil, nil, nil, 1, 1, 1) end

local function tooltip(row)
  local d = row.data
  if not d.id then return end
  local item = d.item
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetItemByID(d.id)
  if item.bags then
    GameTooltip_AddBlankLineToTooltip(GameTooltip)
    addValue("In bags", item.bags)
    addValue("In mail", item.mail)
    addValue("To buy", item.qty)
    if item.limit then addValue("Pay at most", ns.Money(item.limit)) end
  end
  if item.tool then GameTooltip_AddDisabledLine(GameTooltip, "A tool to craft with. You keep it.") end
  local l = item.line
  if l then
    GameTooltip_AddBlankLineToTooltip(GameTooltip)
    addValue("Costs you", ns.Money(l.unitCost))
    addValue("Planned at", ns.Money(l.price))
    addValue("Usual price", ns.Money(l.usual))
    GameTooltip_AddNormalLine(GameTooltip, ("Chosen for a %.0f%% return after the auction cut."):format((ns.Planner.Net(l.price) / l.unitCost - 1) * 100))
    GameTooltip_AddDisabledLine(GameTooltip, ("From %d days of listings, not sales."):format(l.days))
    if l.held then GameTooltip_AddErrorLine(GameTooltip, "On hold: it now lists below your cost.") end
    GameTooltip_AddInstructionLine(GameTooltip, "Click the gear or right-click to leave it out")
  end
  if item.craft then
    GameTooltip_AddInstructionLine(GameTooltip, item.spell and "Click to open " .. item.spell .. " and find it" or "Click to find it in the recipe list")
  end
  local learn = item.learn
  if learn then
    GameTooltip_AddBlankLineToTooltip(GameTooltip)
    addValue("Costs", (learn.about and "about " or "") .. ns.Money(learn.cost))
    addValue("Adds to this plan", "+" .. ns.Money(learn.gain))
    addValue("Learn from", LESSONS[learn.from])
    GameTooltip_AddDisabledLine(GameTooltip, "Estimated from today's listings. Joins your plans once learned.")
    if learn.from == "vendor" then GameTooltip_AddInstructionLine(GameTooltip, "Click to mark the nearest vendor on your map") end
    GameTooltip_AddInstructionLine(GameTooltip, "Click the gear or right-click to leave it out")
  end
  local e = item.logged
  if e and (e.profit or e.unit) then
    GameTooltip_AddBlankLineToTooltip(GameTooltip)
    if e.unit then addValue("Price of one", ns.Money(e.unit)) end
    if e.profit then addValue("Profit", signed(e.profit, ns.Money)) end
  end
  local t = item.total
  if t then
    GameTooltip_AddBlankLineToTooltip(GameTooltip)
    addValue("Sold", t.sold)
    addValue("Came back unsold", t.unsold)
    if t.sold > 0 then addValue("Profit for each sold", signed(t.profit / t.sold, rounded)) end
  end
  if item.never then GameTooltip_AddInstructionLine(GameTooltip, "Click to allow it in your next plan") end
  if item.shop then GameTooltip_AddInstructionLine(GameTooltip, "Click to show all materials in Auctionator") end
  GameTooltip:Show()
end

local function stopKey(note)
  keyNote = note
  if listener then listener:Hide() end
end

-- Never takes a key that does something else.
local function setKey(_, pressed)
  if IsKeyPressIgnoredForBinding(pressed) then return end -- Shift and the like, before the key itself
  local key, note = CreateKeyChordStringUsingMetaKeyState(pressed), nil
  local used = GetBindingAction(key)
  if pressed ~= "ESCAPE" then
    if used ~= "" then note = "Used by " .. GetBindingName(used)
    elseif SetBinding(key, "NEXTGOLD_NEXT") then
      SaveBindings(GetCurrentBindingSet())
      offerSpell() -- offered again below, with the new key
    end
  end
  stopKey(note)
  UI.Refresh()
end

local function askKey()
  if InCombatLockdown() then return end
  if not listener then
    listener = CreateFrame("Frame", "NextGoldKeyFrame", frame)
    listener:EnableKeyboard(true)
    listener:SetScript("OnKeyDown", setKey)
  end
  listener:Show()
  keyNote = "Press a key"
  UI.Refresh()
end

local function clicked(row, button)
  local d = row.data
  local item = d.item
  if d.id and IsModifiedClick() and HandleModifiedItemClick(select(2, C_Item.GetItemInfo(d.id))) then return end -- link it in chat
  if d.phase then
    open[d.phase] = not open[d.phase]
    log.drawn = nil -- it may be a section of the log
    UI.Refresh()
  elseif item and button == "LeftButton" then
    if item.shop then ns.Auction.Shop()
    elseif item.craft then ns.Craft.Find(item.craft)
    elseif item.learn then C.PinLesson(item.learn)
    elseif item.never then C.Never(item.never)
    elseif item.setKey then askKey() end
  elseif item and button == "RightButton" and (item.line or item.learn) then
    MenuUtil.CreateContextMenu(row, function(_, menu)
      menu:CreateTitle(ns.Name(d.id))
      if item.line then menu:CreateButton("Skip this time", function() C.Skip(item.line) end) end
      menu:CreateButton("Never suggest", function()
        if item.line then C.Skip(item.line, true) else C.Never(ns.RecipeKey(item.learn.recipe), true) end
      end)
    end)
  end
end

-- The gear opens the menu of a row. Only under the mouse, in the empty space at the left.
local function showMenu(row)
  local item = row.data.item
  row.menu:SetShown(item and (item.line or item.learn) and row:IsMouseOver() or false)
end

local function leaveRow()
  if InCombatLockdown() or not hover.row then return end
  showMenu(hover.row)
  hover.row = nil
  hover:ClearAllPoints()
  hover:Hide()
end

local function enterRow(row)
  tooltip(row)
  showMenu(row)
  local spell = row.data.item and row.data.item.spell
  if not spell or InCombatLockdown() then return end
  hover.row = row
  hover:SetAttribute("spell", spell)
  hover:SetAllPoints(row)
  hover:Show()
end

-- Holds the label of a button between two edges: the game then cuts it with dots at any size.
-- Without the anchor the game gave it, which would keep it from following the edges.
local function oneLine(button, justify)
  local label = button:GetFontString()
  label:ClearAllPoints()
  label:SetJustifyH(justify)
  label:SetWordWrap(false)
  return label
end

local function build(row)
  row.note = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  row.note:SetPoint("RIGHT", -6, 0)
  row.bar = row:CreateTexture(nil, "BACKGROUND") -- as the headers in Blizzard's recipe list
  row.bar:SetAllPoints()
  row.bar:SetAtlas("common-button-list-collapseExpand")
  row.sign = row:CreateTexture(nil, "OVERLAY")
  row.sign:SetPoint("CENTER", row, "LEFT", 13, 0)
  oneLine(row, "LEFT"):SetPoint("RIGHT", row.note, "LEFT", -6, 0) -- fill sets the left edge
  row:SetHighlightTexture(ROW_HIGHLIGHT, "ADD")
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", clicked)
  row:SetScript("OnEnter", enterRow)
  local function leave() GameTooltip_Hide() showMenu(row) end
  row:SetScript("OnLeave", leave)
  row.menu = CreateFrame("Button", nil, row)
  row.menu:SetSize(14, 14)
  row.menu:SetPoint("LEFT", 3, 0)
  row.menu:SetNormalAtlas("questlog-icon-setting")
  row.menu:SetHighlightAtlas("questlog-icon-setting", "ADD")
  row.menu:SetScript("OnClick", function() clicked(row, "RightButton") end)
  row.menu:SetScript("OnEnter", function() tooltip(row) end)
  row.menu:SetScript("OnLeave", leave)
end

-- Rows are recycled while scrolling: build once, fill every time.
local function fill(row, d)
  local icon = d.icon or d.id and C_Item.GetItemIconByID(d.id)
  local color = d.id and ColorManager.GetColorDataForItemQuality(C_Item.GetItemQualityByID(d.id) or 1)
  row.data = d
  row:SetNormalFontObject(d.active and GameFontNormal or d.done and GameFontDisable or GameFontHighlight)
  row:SetText((d.lead or "") .. (icon and ("|T%s:16|t "):format(icon) or "") .. (color and color.color:WrapTextInColorCode(d.text) or d.text))
  if not row.note then build(row) end -- after SetText, which creates the button's label
  row:GetFontString():SetPoint("LEFT", d.phase and 24 or (d.id or d.lead) and 20 or 4, 0)
  row.note:SetText(d.note or "")
  row.bar:SetShown(d.phase ~= nil)
  row.sign:SetShown(d.phase ~= nil)
  row:EnableMouse(not d.done) -- nothing to open
  showMenu(row)
  -- The minus is thin: use its own atlas size.
  if d.phase then row.sign:SetAtlas(open[d.phase] and "common-button-list-minus" or "common-button-list-plus", true) end
end

local function noteOf(phase, i)
  if i.never then return "" end
  if i.why then return i.why end
  if i.learn then return "+" .. ns.Money(i.learn.gain - i.learn.cost) end
  if phase == "post" and i.line and i.line.held then return RED_FONT_COLOR:WrapTextInColorCode(ns.LOSS:format(ns.Money(i.line.held))) end
  local done = i.done or i.bags and i.bags + i.mail
  return done and ("%d of %d"):format(done, done + i.qty) or "x" .. i.qty
end

-- One row per phase, and one per item under the phases that are open. An empty plan says why.
local function listRows(active)
  if active ~= current then
    if open[current] == "auto" then open[current] = nil end
    current = active
    if active and not open[active] then open[active] = "auto" end
  end
  local rows, phases, plan = {}, C.Phases(), ns.char.plan
  local why = #ns.Lines() == 0 and (C.Planning() and LOADING or plan and plan.why) or #phases == 0 and IDLE or {}
  for i, w in ipairs(why) do
    rows[i] = { text = w[1], note = w[2], active = i == 1, icon = "Interface\\Icons\\INV_Misc_Note_01" }
  end
  for _, p in ipairs(phases) do
    local n, seconds = #p.items, p.seconds or 0
    local note = p.note or (n == 1 and "1 item" or n .. " items") .. (seconds >= 60 and (", %d min"):format(math.ceil(seconds / 60)) or "")
    rows[#rows + 1] = { phase = p.key, text = p.label, active = p.key == active, note = note }
    for _, i in ipairs(open[p.key] and p.items or {}) do
      rows[#rows + 1] = { id = i.id, item = i, text = ns.Name(i.id), note = noteOf(p.key, i) }
    end
  end
  return rows
end

-- Instead of the plan, until all is set up. A click on a profession opens it.
local function setupRows(todo)
  local rows, done = {}, 0
  for i, p in ipairs(todo) do
    if p.read then done = done + 1 end
    rows[i + 1] = { text = p.name, note = p.read and "Done" or p.spell and "Click to open" or "To do", done = p.read,
      item = not p.read and p or nil,
      icon = p.read and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-Waiting" }
  end
  rows[1] = { text = "Set up", note = ("%d of %d"):format(done, #todo), active = true, icon = "Interface\\Icons\\INV_Misc_Book_09" }
  if not GetBindingKey("NEXTGOLD_NEXT") then
    rows[#rows + 1] = { text = "Optional: key for the next step", note = keyNote or "Click to set", item = { setKey = true },
      icon = "Interface\\RaidFrame\\ReadyCheck-Waiting" }
  end
  return rows
end

local function ageText()
  local age = ns.Sources.ScanAge()
  if not age then return "Scan with Auctionator first" end
  local color = age > ns.Sources.OLD and "|cffff5050" or "|cff999999"
  return color .. "Prices: " .. SecondsToTime(math.max(90, age), true, false, 1) .. " ago|r" -- below 90 seconds the game says nothing
end

-- Not part of the window: a secure child, or one anchored to it, would lock the window in combat.
-- So it lies over the main button and lets go before a fight. An offer already made is left alone.
-- Near the stop the step leads to, the player's key is lent to the game's interact key: addon code may not interact.
function offerSpell(step)
  local spell = step and step.spell
  local offer = spell or step and not (ns.at.bank or ns.at.merchant) and ns.InReach(step.near) and INTERACT or nil
  if InCombatLockdown() or offer == offered then return end
  offered = offer
  ClearOverrideBindings(cast)
  cast:ClearAllPoints()
  cast:SetShown(spell ~= nil)
  if spell then
    cast:SetAttribute("spell", spell)
    cast:SetText(step.text)
    cast:SetAllPoints(frame.go)
  end
  for _, key in ipairs(offer and { GetBindingKey("NEXTGOLD_NEXT") } or {}) do
    if spell then SetOverrideBindingClick(cast, true, key, "NextGoldCastButton") else SetOverrideBinding(cast, true, key, INTERACT) end
  end
end

-- The plan on one line: what it costs and should earn, and the time it still takes. What was really earned is in the log.
local function moneyText(plan)
  if not plan or plan.spend <= 0 then return "" end
  local function label(name) return NORMAL_FONT_COLOR:WrapTextInColorCode(name) .. " " end
  local left = ns.Time.Left()
  return label("Spend") .. rounded(plan.spend) .. "   " .. label("Expect") .. signed(plan.profit, rounded)
    .. (left > 0 and "   " .. label("Time") .. SecondsToTime(math.max(60, left), true, false, 2) or "") .. " |A:Pencil-Icon:12:12|a"
end

-- What an entry of the log says at the right: money, or why.
local function outcome(e)
  if e.kind == "planned" then return "Expect " .. signed(e.gain, rounded) end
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
    products[#products + 1] = { id = id, item = { total = t }, note = signed(t.profit, rounded),
      lead = t.sold + t.unsold > 0 and ("Sold %d of %d "):format(t.sold, t.sold + t.unsold) or "Cancelled ", text = ns.Name(id) }
  end
  if not earned and tied == 0 and #products == 0 then return {} end
  local rows = { { phase = "logTotal", text = "All time", active = true, note = earned and "Earned " .. signed(earned, rounded) } }
  if not open.logTotal then return rows end
  if tied > 0 then rows[#rows + 1] = { lead = "", text = "Cost of goods in auctions or mail", note = rounded(tied) } end
  table.sort(products, function(a, b)
    local x, y = a.item.total.profit, b.item.total.profit
    if x ~= y then return x > y end
    return a.id < b.id
  end)
  for _, p in ipairs(products) do rows[#rows + 1] = p end
  if math.abs(before) > 1 then rows[#rows + 1] = { lead = "", text = "Earlier sales", note = signed(before, rounded) } end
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
      if open[key] == nil then open[key] = true end
      rows[#rows + 1] = day
    end
    if e.profit then
      earned = (earned or 0) + e.profit
      day.note = "Earned " .. signed(earned, rounded)
    end
    if open[key] then
      local t = date("*t", e.at)
      rows[#rows + 1] = { id = e.id, item = { logged = e }, note = outcome(e),
        lead = ("|cff999999%s|r  %s %s"):format(GameTime_GetFormattedTime(t.hour, t.min, true), HAPPENED[e.kind], e.qty and ("%d "):format(e.qty) or ""),
        text = e.kind == "planned" and rounded(-e.copper) or e.id and ns.Name(e.id) or e.name }
    end
  end
  return rows
end

local function drawLog()
  if not log:IsShown() or log.drawn == ns.logged then return end
  log.drawn = ns.logged
  local rows = logRows()
  log.empty:SetShown(#rows == 0)
  log.list:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
end

-- The main button and the line above it. Cheap, for what changes often. Returns the step.
function UI.ShowStep()
  if not frame or not frame:IsShown() then return end
  local step = C.NextStep()
  offerSpell(step)
  C.Guide(step)
  frame.go:SetText(step.text)
  local key = offered == INTERACT and GetBindingKey("NEXTGOLD_NEXT")
  frame.about:SetText(key and ("Press %s to interact with %s"):format(GetBindingText(key), step.near.name) or step.about or "")
  frame.go:SetEnabled(step.run ~= nil)
  return step
end

function UI.Refresh()
  if not frame then return end
  if not frame:IsShown() then -- the arrow still leads from place to place
    if ns.char.marked and not ns.at.ah then C.Guide(C.NextStep()) end
    return
  end
  local step = UI.ShowStep()
  local locked = step.setup
  if not locked then stopKey() end
  local scanning = C.Scanning() -- the main button tells how far
  frame.list:SetDataProvider(CreateDataProvider(locked and setupRows(locked) or listRows(scanning and current or step.phase)), ScrollBoxConstants.RetainScrollPosition)
  local under = hover.row and hover.row.data.item -- rows are recycled: the one under the mouse may be another item now
  if hover.row and not (hover.row:IsShown() and under and under.spell == hover:GetAttribute("spell")) then leaveRow() end
  local done, all = C.Progress()
  frame:SetTitle(not locked and all > 0 and ("Next Gold: %d of %d done"):format(done, all) or "Next Gold")
  frame.gain:SetEnabled(not locked)
  frame.gain:SetText(locked and "Planning unlocks when all are done." or moneyText(ns.char.plan))
  frame.reset:SetShown(not locked and #ns.Lines() > 0)
  frame.rescan:SetShown(not locked and not scanning)
  local canScan = C.CanScan()
  frame.rescan:SetEnabled(canScan)
  frame.rescan:SetAlpha(canScan and 1 or 0.4)
  drawLog()
end

local function text(owner, font, ...)
  local s = owner:CreateFontString(nil, "ARTWORK", font)
  s:SetPoint(...)
  return s
end

local function createWindow()
  frame = CreateFrame("Frame", "NextGoldFrame", UIParent, "ButtonFrameTemplate,ClickToDragTemplate")
  frame:Hide()
  local size = ns.db.size or { WIDTH, 344 }
  frame:SetSize(size[1], size[2])
  frame:SetResizable(true)
  frame:SetFrameStrata("HIGH")
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetTitle("Next Gold")
  ButtonFrameTemplate_HidePortrait(frame)
  frame.Inset:SetPoint("BOTTOMRIGHT", -6, 63)
  frame.grip = CreateFrame("Button", nil, frame, "PanelResizeButtonTemplate")
  frame.grip:SetPoint("BOTTOMRIGHT", -4, 4)
  frame.grip:Init(frame, WIDTH, 240) -- the smallest size
  frame.grip:SetOnResizeStoppedCallback(function() ns.db.size = { frame:GetSize() } UI.PlaceLog() end)
  tinsert(UISpecialFrames, "NextGoldFrame") -- Escape closes it
end

local function createList(owner)
  local list = CreateFrame("Frame", nil, owner, "WowScrollBoxList")
  owner.list = list
  list:SetPoint("TOPLEFT", owner.Inset, 6, -5)
  list:SetPoint("BOTTOMRIGHT", owner.Inset, -22, 5)
  local bar = CreateFrame("EventFrame", nil, owner, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 6, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(22)
  view:SetElementInitializer("Button", fill)
  ScrollUtil.InitScrollBoxListWithScrollBar(list, bar, view)
end

local function secureButton(name, template)
  local b = CreateFrame("Button", name, UIParent, template)
  b:Hide()
  b:SetFrameStrata("DIALOG")
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("useOnKeyDown", false) -- once per click, on release
  return b
end

local function createHover()
  hover = secureButton("NextGoldRowButton", "SecureActionButtonTemplate")
  hover:SetAttribute("type1", "spell") -- left click only, the right one opens our menu
  hover:SetHighlightTexture(ROW_HIGHLIGHT, "ADD")
  hover:SetHitRectInsets(20, 0, 0, 0) -- leaves the gear of the row free
  hover:SetScript("OnEnter", function(b) if b.row then tooltip(b.row) end end)
  hover:SetScript("OnLeave", function() GameTooltip_Hide() leaveRow() end)
  hover:SetScript("PostClick", function(b, button, down) if not down and b.row then clicked(b.row, button) end end)
end

-- One tooltip for all buttons: what it is, and what a click does now. about: gives more to say, or nil.
local function explain(button, title, hint, about)
  button:SetMotionScriptsWhileDisabled(true)
  button:SetScript("OnEnter", function()
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    if about then GameTooltip_AddNormalLine(GameTooltip, about()) end
    GameTooltip_AddInstructionLine(GameTooltip, hint())
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", GameTooltip_Hide)
end

local function keyHint()
  local key = GetBindingKey("NEXTGOLD_NEXT")
  return key and "Your key: " .. GetBindingText(key) or "Set a key for this in Options, Keybindings, AddOns"
end

local function iconButton(texture, run, ...)
  local button = CreateFrame("Button", nil, frame)
  button:SetSize(16, 16)
  button:SetPoint(...)
  button:SetNormalTexture(texture)
  button:SetHighlightTexture(texture, "ADD")
  button:SetScript("OnClick", run)
  return button
end

local function createFooter()
  frame.about = text(frame, "GameFontHighlightSmallLeft", "BOTTOMLEFT", 14, 46) -- what the button does or waits for, and why
  frame.about:SetPoint("BOTTOMRIGHT", -33, 46)
  frame.about:SetWordWrap(false)
  frame.gain = CreateFrame("Button", nil, frame) -- the money. A click makes another plan
  frame.gain:SetPoint("TOPLEFT", 16, -34)
  frame.gain:SetPoint("TOPRIGHT", -52, -34)
  frame.gain:SetHeight(16)
  frame.gain:SetNormalFontObject(GameFontHighlightSmall)
  frame.gain:SetHighlightFontObject(GameFontNormalSmall)
  frame.gain:SetText(" ") -- creates its label
  oneLine(frame.gain, "LEFT"):SetAllPoints()
  frame.gain:SetScript("OnClick", C.AskPlan)
  explain(frame.gain, "Your plan", function() return "Click for a new plan with another amount" end, function()
    local budget = ns.char.plan and ns.char.plan.budget
    return (budget and "You invest up to " .. ns.Money(budget) .. ". " or "")
      .. "It spends less when more goods would be hard to sell. Your own sales raise that limit. "
      .. "Products that earn little for their time, compared with the rest of the plan, are left out. "
      .. "Time is what is left to buy, collect, craft and post, with the way there. It learns your pace."
  end)
  frame.reset = iconButton("Interface\\PaperDollInfoFrame\\UI-GearManager-LeaveItem-Transparent", C.AskReset, "TOPRIGHT", -14, -34)
  explain(frame.reset, "Reset the plan", function() return "Click to drop it. Goods ready to post stay" end)
  frame.log = iconButton("Interface\\Buttons\\UI-GuildButton-PublicNote-Up", function() log:SetShown(not log:IsShown()) end, "TOPRIGHT", -33, -34)
  explain(frame.log, "Log", function() return "Click to see what you earned, and what was bought, made, posted and sold" end)
  frame.rescan = iconButton("Interface\\Buttons\\UI-RefreshButton", C.Scan, "BOTTOMRIGHT", -14, 44)
  explain(frame.rescan, "Prices of Auctionator's last scan", function()
    return C.CanScan() and "Click to scan again" or "Go to the Auction House to scan again"
  end, ageText)
  frame.go = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  frame.go:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 20, 40)
  frame.go:SetPoint("BOTTOMRIGHT", -20, 8) -- leaves room for the grip
  frame.go:SetScript("OnClick", C.Run)
  cast = secureButton("NextGoldCastButton", "SecureActionButtonTemplate,UIPanelButtonTemplate")
  cast:SetAttribute("type", "spell")
  for _, button in ipairs({ frame.go, cast }) do
    button:SetText(" ") -- creates its label
    local label = oneLine(button, "CENTER")
    label:SetPoint("LEFT", 12, 0)
    label:SetPoint("RIGHT", -12, 0)
  end
  -- The profession is open as soon as the spell is cast, so the same click can start the craft. The game refuses it later.
  -- Craft first: that hides this button, and the window then moves beside Blizzard's without waiting for its list.
  cast:SetScript("PostClick", function(_, _, down)
    if down or not ns.Sources.OpenProfession() then return end
    if C.NextStep().phase == "craft" then C.Run() end
    ns.Opened("craft", ProfessionsFrame)
  end)
  explain(frame.go, "Next step", keyHint)
  explain(cast, "Next step", keyHint)
end

-- At the right of the main window and as high, or at its left when the screen ends there.
function UI.PlaceLog()
  if not log:IsShown() then return end
  local fits = (frame:GetRight() or 0) + log:GetWidth() <= UIParent:GetRight()
  local side, other, gap = fits and "LEFT" or "RIGHT", fits and "RIGHT" or "LEFT", fits and 4 or -4
  log:ClearAllPoints()
  log:SetPoint("TOP" .. side, frame, "TOP" .. other, gap, 0)
  log:SetPoint("BOTTOM" .. side, frame, "BOTTOM" .. other, gap, 0)
end

-- Looks like Blizzard's Transfer Log, in the currency tab.
local function createLog()
  log = CreateFrame("Frame", "NextGoldLogFrame", frame, "ButtonFrameTemplate")
  log:Hide()
  log:SetWidth(WIDTH)
  log:EnableMouse(true)
  log:SetTitle("Log")
  ButtonFrameTemplate_HidePortrait(log)
  log.TopTileStreaks:Hide()
  log.Inset:ClearAllPoints()
  log.Inset:SetPoint("TOPLEFT", 11, -28)
  log.Inset:SetPoint("BOTTOMRIGHT", -6, 10)
  local background = log:CreateTexture(nil, "BACKGROUND")
  background:SetAtlas("transfer-log-background")
  background:SetAllPoints(log.Inset)
  log.empty = text(log, "GameFontNormalMed2", "CENTER")
  log.empty:SetText("Nothing happened yet")
  createList(log)
  log:SetScript("OnShow", function()
    log.drawn = nil -- the day may have changed
    UI.PlaceLog()
    drawLog()
  end)
  frame:HookScript("OnDragStop", UI.PlaceLog)
end

-- Once per account: what the addons that are missing would add.
local function tellAddons()
  if ns.db.told then return end
  ns.db.told = true
  local missing = {}
  if not (QuestieLoader and GetLibQuestieDB) then missing[1] = "Questie: the way to vendors, mailboxes and auctioneers, and recipes worth learning" end
  if not TomTom then missing[#missing + 1] = "TomTom: its arrow leads to the next stop" end
  if not TSM_API then missing[#missing + 1] = "TradeSkillMaster with its app: how well goods sell in your region" end
  if #missing > 0 then ns.Say("Optional addons do more here. " .. table.concat(missing, ". ") .. ".") end
end

function UI.Create()
  createWindow()
  createList(frame)
  createFooter()
  createHover()
  createLog()
  frame:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN) UI.Refresh() C.Fresh() tellAddons() end)
  frame:SetScript("OnHide", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) log:Hide() stopKey() offerSpell() leaveRow() end)
  -- After a /reload the game may have put it back where it was, and then refuses a second place.
  -- Last, so that a refusal can never leave an empty window.
  if frame:GetNumPoints() == 0 then frame:SetPoint("RIGHT", -100, 0) end -- Blizzard's open at the left
end

-- The last moment it can be hidden: it must not float over a fight.
ns.On("PLAYER_REGEN_DISABLED", function() stopKey() offerSpell() leaveRow() end)
ns.On("PLAYER_REGEN_ENABLED", UI.Refresh)
ns.On("PLAYER_SOFT_INTERACT_CHANGED", UI.ShowStep) -- someone else is in reach of the interact key
ns.On("BANKFRAME_OPENED", function() ns.at.bank = true UI.ShowStep() end)
ns.On("BANKFRAME_CLOSED", function() ns.at.bank = nil UI.ShowStep() end)

local function somethingToDo()
  local step = C.NextStep()
  if ns.at.ah and ns.char.plan and step.phase == "plan" then return true end -- done, or empty: offer the next one
  return #ns.Lines() > 0 and step.here and (step.run or ns.at.ah) -- there, also while it checks prices
end

-- One of Blizzard's windows opened. Ours opens by itself only when a plan has something to do there, and never moves:
-- it stays where the player left it, which the game remembers.
function UI.Dock(host)
  if host and not frame:IsShown() and somethingToDo() then frame:Show() end
  UI.Refresh()
end

function NextGold_Toggle() frame:SetShown(not frame:IsShown()) end
function NextGold_Next()
  if frame:IsShown() then C.Run() else frame:Show() end
end

BINDING_NAME_NEXTGOLD_TOGGLE = "Next Gold: open or close"
BINDING_NAME_NEXTGOLD_NEXT = "Next Gold: do the next step"
SLASH_NEXTGOLD1, SLASH_NEXTGOLD2 = "/gold", "/nextgold"
SlashCmdList.NEXTGOLD = NextGold_Toggle
