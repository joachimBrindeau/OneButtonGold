-- The components both windows are made of. A new kind of row or button belongs here, never in a window.
local _, ns = ...
local UI = { WIDTH = 440, NOTE_ICON = "Interface\\Icons\\INV_Misc_Note_01" } -- the smallest width, and the icon of a row without an item
ns.UI = UI
UI.open = { changes = true } -- the open sections of both windows. Only an automatically opened one closes when its step ends

local hover -- a secure button for the craft under the mouse: lies over its row
local LESSONS = { vendor = "a vendor", ah = "the Auction House" }
local LEAVE_OUT = "Click the gear or right-click to leave it out"
local ROW_HIGHLIGHT = "Interface\\QuestFrame\\UI-QuestTitleHighlight"
local ROW_HEIGHT = 22

-- Coppers say nothing in a sum of gold, nor silver in a hundred.
function UI.Rounded(copper)
  local unit = copper >= 1000000 and 10000 or copper >= 10000 and 100 or 1
  return ns.Money(math.floor(copper / unit + 0.5) * unit)
end

-- Money gained is green, money lost is red.
function UI.Signed(copper, money)
  return copper < 0 and RED_FONT_COLOR:WrapTextInColorCode("-" .. money(-copper)) or GREEN_FONT_COLOR:WrapTextInColorCode("+" .. money(copper))
end

local function addValue(label, value) GameTooltip:AddDoubleLine(label, value, nil, nil, nil, 1, 1, 1) end

local function tooltip(row)
  local d = row.data
  local item, e = d.item, d.item and d.item.logged
  if not (d.id or e) then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if d.id then GameTooltip:SetItemByID(d.id) else GameTooltip:SetText(d.text) end
  GameTooltip_AddBlankLineToTooltip(GameTooltip)
  if item.bags then
    addValue("In bags", item.bags)
    addValue("In mail", item.mail)
    addValue("To buy", item.qty)
    if item.limit then addValue("Pay at most", ns.Money(item.limit)) end
  end
  if item.tool then GameTooltip_AddDisabledLine(GameTooltip, "A tool to craft with. You keep it.") end
  local l = item.line
  if l then
    addValue("Costs you", ns.Money(l.unitCost))
    addValue("Planned at", ns.Money(l.price))
    addValue("Usual price", ns.Money(l.usual))
    GameTooltip_AddNormalLine(GameTooltip, ("A %.0f%% return after the auction cut."):format((ns.Planner.Net(l.price) / l.unitCost - 1) * 100))
    GameTooltip_AddDisabledLine(GameTooltip, ("From %d days of listings, not sales."):format(l.days))
    if l.held then GameTooltip_AddErrorLine(GameTooltip, "On hold: it now lists below your cost.") end
  end
  if item.craft then
    GameTooltip_AddInstructionLine(GameTooltip, item.spell and "Click to open " .. item.spell .. " and find it" or "Click to find it in the recipe list")
  end
  local learn = item.learn
  if learn then
    addValue("Costs", (learn.about and "about " or "") .. ns.Money(learn.cost))
    if learn.skill then addValue("Needs", learn.prof .. " " .. learn.skill) end
    addValue("Adds to each plan", "+" .. ns.Money(learn.gain))
    local plans = math.ceil(learn.cost / learn.gain)
    addValue("Pays back after", plans == 1 and "1 plan" or plans .. " plans")
    addValue("Learn from", LESSONS[learn.from])
    GameTooltip_AddDisabledLine(GameTooltip, "Estimated from today's listings, less what your time is worth. Joins your plans once learned.")
    if learn.skill then GameTooltip_AddDisabledLine(GameTooltip, "What it costs to raise your skill is not counted.") end
    if learn.from == "vendor" then GameTooltip_AddInstructionLine(GameTooltip, "Click to mark the nearest vendor on your map") end
  end
  if l or learn then GameTooltip_AddInstructionLine(GameTooltip, LEAVE_OUT) end
  if e then
    local at = date("*t", e.at)
    addValue(d.lead, GameTime_GetFormattedTime(at.hour, at.min, true))
    if e.copper then addValue(e.copper < 0 and "Cost" or "Received", ns.Money(math.abs(e.copper))) end
    if e.copper and e.qty then addValue("For each", ns.Money(math.abs(e.copper) / e.qty)) end
    if e.profit then addValue("Profit", UI.Signed(e.profit, ns.Money)) end
  end
  local t = item.total
  if t then
    addValue("Sold", t.sold)
    addValue("Came back unsold", t.unsold)
    if t.sold > 0 then addValue("Profit for each sold", UI.Signed(t.profit / t.sold, UI.Rounded)) end
    if t.gap then addValue("Sales against the plan", UI.Signed(t.gap, UI.Rounded)) end
  end
  if item.never then GameTooltip_AddInstructionLine(GameTooltip, "Click to allow it in your next plan") end
  if item.shop then GameTooltip_AddInstructionLine(GameTooltip, "Click to show all materials in Auctionator") end
  GameTooltip:Show()
end

local function clicked(row, button)
  local d = row.data
  local item = d.item
  if d.id and IsModifiedClick() and HandleModifiedItemClick(select(2, C_Item.GetItemInfo(d.id))) then return end -- link it in chat
  if d.phase then
    UI.open[d.phase] = not UI.open[d.phase]
    UI.log.drawn = nil -- it may be a section of the log
    UI.Refresh()
  elseif item and button == "LeftButton" then
    if item.shop then ns.Auction.Shop()
    elseif item.craft then ns.Craft.Find(item.craft)
    elseif item.learn then ns.Core.PinLesson(item.learn)
    elseif item.never then ns.Core.Never(item.never)
    elseif item.setKey and not InCombatLockdown() then Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID, ADDONS) end
  elseif item and button == "RightButton" and (item.line or item.learn) then
    MenuUtil.CreateContextMenu(row, function(_, menu)
      menu:CreateTitle(ns.Name(d.id))
      if item.line then menu:CreateButton("Skip this time", function() ns.Core.Skip(item.line) end) end
      menu:CreateButton("Never suggest", function()
        if item.line then ns.Core.Skip(item.line, true) else ns.Core.Never(ns.RecipeKey(item.learn.recipe), true) end
      end)
    end)
  end
end

-- The gear in the empty space at the left opens the menu of a row. The game shows this layer only under the mouse.
local GEAR_SPACE = 20
local function addGear(owner)
  owner.gear = owner:CreateTexture(nil, "HIGHLIGHT")
  owner.gear:SetAtlas("questlog-icon-setting", true)
  owner.gear:SetPoint("CENTER", owner, "LEFT", GEAR_SPACE / 2, 0)
end

function UI.LeaveRow()
  if InCombatLockdown() or not hover.row then return end
  hover.row = nil
  hover:ClearAllPoints()
  hover:Hide()
end

local function enterRow(row)
  tooltip(row)
  local spell = row.data.item and row.data.item.spell
  if not spell or InCombatLockdown() then return end
  hover.row = row
  hover:SetAttribute("spell", spell)
  hover:SetAllPoints(row)
  hover:SetHitRectInsets(row.menu:IsShown() and GEAR_SPACE or 0, 0, 0, 0) -- leaves the gear free
  hover.gear:SetShown(row.menu:IsShown())
  hover:Show()
end

-- Holds the label of a button between two edges: the game then cuts it with dots at any size.
-- Without the anchor the game gave it, which would keep it from following the edges.
function UI.OneLine(button, justify)
  local label = button:GetFontString()
  label:ClearAllPoints()
  label:SetJustifyH(justify)
  label:SetWordWrap(false)
  return label
end

local function build(row)
  row.note = UI.Text(row, "GameFontHighlight", "RIGHT", -6, 0)
  row.lead = UI.Text(row, "GameFontDisable", "LEFT", 20, 0) -- a column of its own, so that the names line up
  row.bar = row:CreateTexture(nil, "BACKGROUND") -- as the headers in Blizzard's recipe list
  row.bar:SetAllPoints()
  row.bar:SetAtlas("common-button-list-collapseExpand")
  row.sign = row:CreateTexture(nil, "OVERLAY")
  row.sign:SetPoint("CENTER", row, "LEFT", 13, 0)
  UI.OneLine(row, "LEFT"):SetPoint("RIGHT", row.note, "LEFT", -6, 0) -- fill sets the left edge
  row:SetHighlightTexture(ROW_HIGHLIGHT, "ADD")
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", clicked)
  row:SetScript("OnEnter", enterRow)
  row:SetScript("OnLeave", GameTooltip_Hide)
  addGear(row)
  row.menu = CreateFrame("Button", nil, row)
  row.menu:SetSize(GEAR_SPACE, ROW_HEIGHT)
  row.menu:SetPoint("LEFT")
  addGear(row.menu)
  row.menu:SetScript("OnClick", function() clicked(row, "RightButton") end)
  row.menu:SetScript("OnEnter", function() tooltip(row) end)
  row.menu:SetScript("OnLeave", GameTooltip_Hide)
end

-- Shows these rows in the list of a window. Rows are recycled: the one under the mouse may be another item now.
function UI.ShowRows(window, rows)
  window.list:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
  local under = hover.row and hover.row.data.item
  if hover.row and not (hover.row:IsShown() and under and under.spell == hover:GetAttribute("spell")) then UI.LeaveRow() end
end

-- Rows are recycled while scrolling: build once, fill every time.
local function fill(row, d)
  local icon = d.icon or d.id and C_Item.GetItemIconByID(d.id)
  local color = d.id and ColorManager.GetColorDataForItemQuality(C_Item.GetItemQualityByID(d.id) or 1)
  row.data = d
  row:SetNormalFontObject(d.active and GameFontNormal or d.done and GameFontDisable or GameFontHighlight)
  row:SetText((icon and ("|T%s:16|t "):format(icon) or "") .. (color and color.color:WrapTextInColorCode(d.text) or d.text))
  if not row.note then build(row) end -- after SetText, which creates the button's label
  row:GetFontString():SetPoint("LEFT", d.phase and 24 or d.lead and 106 or d.icon and 4 or 20, 0)
  row.lead:SetText(d.lead or "")
  row.note:SetText(d.note or "")
  row.bar:SetShown(d.phase ~= nil)
  row.sign:SetShown(d.phase ~= nil)
  row:EnableMouse(not d.done) -- nothing to open
  local menu = d.item and (d.item.line or d.item.learn) ~= nil or false
  row.menu:SetShown(menu)
  row.gear:SetShown(menu)
  -- The minus is thin: use its own atlas size.
  if d.phase then row.sign:SetAtlas(UI.open[d.phase] and "common-button-list-minus" or "common-button-list-plus", true) end
end

-- An item, the same everywhere: icon, name in its quality colour, note at the right. What happened to it (lead) has a column of its own.
-- d: { id or name, qty, lead, note, item }. item: what its tooltip and clicks are about.
function UI.Item(d)
  d.text = (d.name or ns.Name(d.id)) .. (d.qty and " x" .. d.qty or "")
  d.icon = not d.id and UI.NOTE_ICON or nil
  return d
end

-- A header that opens and closes, with its lines under it.
function UI.Section(rows, key, text, note, lines, active)
  rows[#rows + 1] = { phase = key, text = text, note = note, active = active }
  for _, l in ipairs(UI.open[key] and lines or {}) do rows[#rows + 1] = l end
end

function UI.Text(owner, font, ...)
  local s = owner:CreateFontString(nil, "ARTWORK", font)
  s:SetPoint(...)
  return s
end

-- A hidden window with a list, that can be resized. saved: where ns.db keeps its size.
function UI.NewWindow(name, title, parent, template, saved)
  local window = CreateFrame("Frame", name, parent, template)
  window:Hide()
  local size = ns.db[saved] or { UI.WIDTH, 344 }
  window:SetSize(math.max(UI.WIDTH, size[1]), size[2])
  window:SetResizable(true)
  window:EnableMouse(true)
  window:SetTitle(title)
  ButtonFrameTemplate_HidePortrait(window)
  window.grip = CreateFrame("Button", nil, window, "PanelResizeButtonTemplate")
  window.grip:SetPoint("BOTTOMRIGHT", -4, 4)
  window.grip:Init(window, UI.WIDTH, 240) -- the smallest size
  window.grip:SetOnResizeStoppedCallback(function() ns.db[saved] = { window:GetSize() } UI.PlaceLog() end)
  window.list = CreateFrame("Frame", nil, window, "WowScrollBoxList")
  window.list:SetPoint("TOPLEFT", window.Inset, 6, -5)
  window.list:SetPoint("BOTTOMRIGHT", window.Inset, -22, 5)
  local bar = CreateFrame("EventFrame", nil, window, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", window.list, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", window.list, "BOTTOMRIGHT", 6, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(ROW_HEIGHT)
  view:SetElementInitializer("Button", fill)
  ScrollUtil.InitScrollBoxListWithScrollBar(window.list, bar, view)
  return window
end

function UI.SecureButton(name, template)
  local b = CreateFrame("Button", name, UIParent, template)
  b:Hide()
  b:SetFrameStrata("DIALOG")
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("useOnKeyDown", false) -- once per click, on release
  return b
end

function UI.CreateHover()
  hover = UI.SecureButton("NextGoldRowButton", "SecureActionButtonTemplate")
  hover:SetAttribute("type1", "spell") -- left click only, the right one opens our menu
  hover:SetHighlightTexture(ROW_HIGHLIGHT, "ADD")
  addGear(hover)
  hover:SetScript("OnEnter", function(b) if b.row then tooltip(b.row) end end)
  hover:SetScript("OnLeave", function() GameTooltip_Hide() UI.LeaveRow() end)
  hover:SetScript("PostClick", function(b, button, down) if not down and b.row then clicked(b.row, button) end end)
end

-- One tooltip for all buttons: what it is, and what a click does now. about: gives more to say, if anything.
function UI.Explain(button, title, hint, about)
  button:SetMotionScriptsWhileDisabled(true)
  button:SetScript("OnEnter", function()
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    local more = about and about()
    if more then GameTooltip_AddNormalLine(GameTooltip, more) end
    GameTooltip_AddInstructionLine(GameTooltip, hint())
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", GameTooltip_Hide)
end

-- An icon at the top right of a window, x from its edge.
function UI.IconButton(owner, x, texture, run, ...)
  local button = CreateFrame("Button", nil, owner)
  button:SetSize(16, 16)
  button:SetPoint("TOPRIGHT", x, -34)
  UI.Explain(button, ...)
  if texture then button:SetNormalTexture(texture) button:SetHighlightTexture(texture, "ADD") end
  button:SetScript("OnClick", run)
  return button
end
