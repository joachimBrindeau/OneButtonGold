-- Displays the interactive rows of both windows.
local _, ns = ...

local hover -- a secure button for the craft under the mouse: lies over its row
local replacingRows -- after a refresh, keep the offer if its row still offers the same action

local ROW_HIGHLIGHT = "Interface\\QuestFrame\\UI-QuestTitleHighlight"
local ROW_HEIGHT = 22
local LEAD_WIDTH = 82
local COUNT_WIDTH, COUNT_GAP = 32, 6
ns.UI.SKIP = "Skip this time"
ns.UI.open = { changes = true } -- the open sections of both windows. Only an automatically opened one closes when its step ends

-- What a left click on an item calls, its argument, and how the tooltip tells of it. Nil for nothing.
function ns.UI.ActionOf(item)
  if not item then return end
  local l = item.learn
  if item.shop then return ns.Auction.Shop, nil, "Click to show all materials in the Auction House"
  elseif item.craft then
    return ns.Craft.Find, item.craft, item.spell and "Click to open " .. item.spell .. " and find it" or "Click to find it in the recipe list"
  elseif l then
    if l.place then return ns.Core.PinLesson, l, "Click to mark it on your map" end
    if not l.stop and (l.from == "vendor" or l.from == "trainer") then
      return ns.Core.PinLesson, l, "Click to mark the nearest " .. l.from .. " on your map"
    end
  elseif item.never then return ns.Core.Never, item.never, "Click to suggest it again"
  elseif item.setKey then return ns.UI.AskSettings
  elseif item.refresh then return ns.Core.RefreshPlan end
end

-- True for a recipe shown by the way to it: on the route of a collector, where nothing tells what it earns, or one to farm.
function ns.UI.OnRoute(learn) return learn ~= nil and learn.stop ~= nil and (learn.farm or not learn.gain) end

-- Whether the row has a gear and right-click menu, and which menu is offered.
local function menuOf(item)
  return item and (item.line ~= nil and "line" or item.learn and (item.learn.cap and "rank" or "lesson") or item.pass and "goods")
end

-- How the item of a menu is named in ns.db.never.
local function keyOf(item)
  return item.line and item.line.key or item.learn and ns.LessonKey(item.learn) or item.pass and ns.VendorKey(item.id)
end

local function clicked(row, button)
  local d = row.data
  local item = d.item
  if d.id and IsModifiedClick() and HandleModifiedItemClick(select(2, C_Item.GetItemInfo(d.id))) then return end -- link it in chat
  if d.phase then
    ns.UI.open[d.phase] = not ns.UI.open[d.phase]
    ns.UI.log.drawn = nil -- it may be a section of the log
    ns.UI.Refresh()
  elseif item and button == "LeftButton" then
    local act, target = ns.UI.ActionOf(item)
    if act then act(target) end
  elseif button == "RightButton" and menuOf(item) then
    local window, kind, key = row.window, menuOf(item), keyOf(item)
    local function target()
      for _, now in ipairs(window.drawnRows) do
        if menuOf(now.item) == kind and keyOf(now.item) == key then return now.item end
      end
    end
    MenuUtil.CreateContextMenu(row, function(_, menu)
      menu:CreateTitle(d.text)
      if not item.waits then menu:CreateButton(ns.UI.SKIP, function() local live = target() if live then ns.Core.SkipItem(live) end end) end
      if kind == "rank" then return end -- a rank is no product to refuse
      menu:CreateButton("Never suggest", function()
        local live = target()
        if not live then return end
        if live.line then return ns.Core.Skip(live.line, true) end
        ns.Core.Never(key, true)
      end)
    end)
  end
end

-- The gear in the empty space at the left opens the menu of a row. The game shows this layer only under the mouse.
local GEAR_SPACE = 20
local function addGear(owner)
  owner.gear = owner:CreateTexture(nil, "HIGHLIGHT")
  owner.gear:SetAtlas(ns.UI.GEAR_ATLAS, true)
  owner.gear:SetPoint("CENTER", owner, "LEFT", GEAR_SPACE / 2, 0)
end

function ns.UI.LeaveRow()
  if InCombatLockdown() or not hover.row then return end
  hover.row = nil
  hover:ClearAllPoints()
  hover:Hide()
end

local function enterRow(row)
  ns.UI.RowTooltip(row)
  local spell = row.data.spell
  if not spell or InCombatLockdown() then return end
  hover.row = row
  hover:SetAttribute("spell", spell)
  hover:SetAllPoints(row)
  hover:SetHitRectInsets(row.menu:IsShown() and GEAR_SPACE or 0, 0, 0, 0) -- leaves the gear free
  hover.gear:SetShown(row.menu:IsShown())
  hover:Show()
end

local function sizeNote(row, width)
  row.note:SetWidth(math.max(1, math.min(math.floor(width / 2), math.ceil(row.note:GetUnboundedStringWidth()))))
end

local function build(row)
  row.note = ns.UI.Text(row, "GameFontHighlight", "RIGHT", -6, 0)
  row.note:SetWordWrap(false)
  row:SetScript("OnSizeChanged", sizeNote)
  row.lead = ns.UI.Text(row, "GameFontDisable", "LEFT", 20, 0) -- a column of its own, so that the names line up
  row.lead:SetWidth(LEAD_WIDTH)
  row.lead:SetJustifyH("LEFT")
  row.lead:SetWordWrap(false) -- the name of a vendor can be long: the tooltip tells all of it
  row.count = ns.UI.Text(row, "GameFontHighlight", "LEFT", 20 + LEAD_WIDTH, 0) -- amounts, one under the other
  row.count:SetWidth(COUNT_WIDTH)
  row.count:SetJustifyH("RIGHT")
  row.count:SetWordWrap(false)
  row.bar = row:CreateTexture(nil, "BACKGROUND") -- as the headers in Blizzard's recipe list
  row.bar:SetAllPoints()
  row.bar:SetAtlas("common-button-list-collapseExpand")
  row.sign = row:CreateTexture(nil, "OVERLAY")
  row.sign:SetPoint("CENTER", row, "LEFT", 13, 0)
  ns.UI.OneLine(row, "LEFT"):SetPoint("RIGHT", row.note, "LEFT", -6, 0) -- fill sets the left edge
  row:SetHighlightTexture(ROW_HIGHLIGHT, "ADD")
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:EnableMouse(true)
  row:SetMotionScriptsWhileDisabled(true)
  row:SetScript("OnClick", clicked)
  row:SetScript("OnEnter", enterRow)
  row:SetScript("OnLeave", GameTooltip_Hide)
  addGear(row)
  row.menu = CreateFrame("Button", nil, row)
  row.menu:SetSize(GEAR_SPACE, ROW_HEIGHT)
  row.menu:SetPoint("LEFT")
  addGear(row.menu)
  row.menu:SetScript("OnClick", function() clicked(row, "RightButton") end)
  row.menu:SetScript("OnEnter", function() ns.UI.RowTooltip(row) end)
  row.menu:SetScript("OnLeave", GameTooltip_Hide)
end

local function display(d)
  d.texture = d.icon or d.id and C_Item.GetItemIconByID(d.id)
  d.quality = d.id and C_Item.GetItemQualityByID(d.id) -- nil until it is loaded
  d.expanded = d.phase and not not ns.UI.open[d.phase]
  local item = d.item
  d.spell = item and item.spell
  d.menu = menuOf(item)
  d.clickable = d.phase ~= nil or ns.UI.ActionOf(item) ~= nil
end

local function sameDisplay(a, b)
  return a.id == b.id and a.text == b.text and a.note == b.note and a.lead == b.lead and a.count == b.count and a.phase == b.phase
    and a.active == b.active and a.done == b.done and a.expanded == b.expanded and a.icon == b.icon and a.texture == b.texture
    and a.quality == b.quality and a.spell == b.spell and a.menu == b.menu and a.clickable == b.clickable
end

-- Keep the provider's element tables when nothing changes on screen or on the secure button.
-- The item itself can be new: the same rows must use it for the next click and tooltip.
function ns.UI.ShowRows(window, rows)
  local drawn = window.drawnRows
  local same = drawn and #drawn == #rows
  for i, d in ipairs(rows) do
    display(d)
    if same and not sameDisplay(d, drawn[i]) then same = false end
  end
  if same then
    for i, d in ipairs(rows) do drawn[i].item = d.item end
    return
  end
  window.drawnRows = rows
  local row = hover.row
  local before = row and row.data
  replacingRows = true
  window.list:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
  replacingRows = nil
  if row and hover.row == row then
    local after = row.data
    if not row:IsShown() or after.id ~= before.id or after.spell ~= hover:GetAttribute("spell") or after.menu ~= before.menu then ns.UI.LeaveRow() end
  end
end

-- Rows are recycled while scrolling: build once, fill every time.
local function fill(row, d)
  local color = d.quality and ColorManager.GetColorDataForItemQuality(d.quality)
  row.data = d
  row:SetNormalFontObject(d.active and GameFontNormal or d.done and GameFontDisable or GameFontHighlight)
  row:SetText((d.texture and CreateSimpleTextureMarkup(d.texture, 16) .. " " or "") .. (color and color.color:WrapTextInColorCode(d.text) or d.text))
  if not row.note then build(row) end -- after SetText, which creates the button's label
  row:GetFontString():SetPoint("LEFT", d.phase and 24 or d.lead and 24 + LEAD_WIDTH + (d.count and COUNT_WIDTH + COUNT_GAP or 0) or d.icon and 4 or 20, 0)
  row.lead:SetText(d.lead or "")
  row.count:SetText(d.count or "")
  row.note:SetText(d.note or "")
  sizeNote(row, row:GetWidth()) -- the ScrollBox lays out the row before filling it
  row.bar:SetShown(d.phase ~= nil)
  row.sign:SetShown(d.phase ~= nil)
  row:SetEnabled(not d.done) -- completed rows can still show clipped text on hover
  row:GetHighlightTexture():SetAlpha(d.clickable and 1 or 0) -- only what a click does something for
  local menu = d.menu ~= nil
  row.menu:SetShown(menu)
  row.gear:SetShown(menu)
  -- The minus is thin: use its own atlas size.
  if d.phase then row.sign:SetAtlas(d.expanded and "common-button-list-minus" or "common-button-list-plus", true) end
end

-- Anything but an item: a figure, a reason, something to set up. d: { active, done, item }, all optional.
function ns.UI.Line(text, note, icon, d)
  d = d or {}
  d.text, d.note, d.icon = text, note, icon
  return d
end

-- An item, the same everywhere: icon, name in its quality colour, note at the right. What happened to it (lead) has a column of its own.
-- d: { id or name, qty, lead, count, note, item }.
-- qty goes after the name, count in a column of its own after lead. item: what its tooltip and clicks are about. The game may know the ID of a name.
function ns.UI.Item(d)
  d.id = d.id or C_Item.GetItemInfoInstant(d.name)
  local name = d.id and ns.Name(d.id) -- also asks for an item that still loads: its quality comes with it
  d.text = (d.name or name) .. (d.qty and " x" .. d.qty or "")
  d.icon = not d.id and ns.UI.NOTE_ICON or nil
  return d
end

-- A header that opens and closes, with its lines under it.
function ns.UI.Section(rows, key, text, note, lines, active)
  rows[#rows + 1] = { phase = key, text = text, note = note, active = active }
  if ns.UI.open[key] then tAppendAll(rows, lines) end
end

function ns.UI.CreateList(window)
  local bar
  window.list, bar = ns.UI.ScrollArea(window, "WowScrollBoxList", 22, 6)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(ROW_HEIGHT)
  view:SetElementInitializer("Button", function(row, data)
    row.window = window
    fill(row, data)
  end)
  view:SetElementResetter(function(row) if not replacingRows and row == hover.row then ns.UI.LeaveRow() end end)
  ScrollUtil.InitScrollBoxListWithScrollBar(window.list, bar, view)
end

function ns.UI.CreateHover()
  hover = ns.UI.SecureButton("OneButtonGoldRowButton", "SecureActionButtonTemplate")
  hover:SetAttribute("type1", "spell") -- left click only, the right one opens our menu
  hover:SetHighlightTexture(ROW_HIGHLIGHT, "ADD")
  addGear(hover)
  hover:SetScript("OnEnter", function(b) if b.row then ns.UI.RowTooltip(b.row) end end)
  hover:SetScript("OnLeave", function() GameTooltip_Hide() ns.UI.LeaveRow() end)
  hover:SetScript("PostClick", function(b, button, down) if not down and b.row then clicked(b.row, button) end end)
end
