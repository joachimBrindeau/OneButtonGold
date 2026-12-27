-- One window, one plan, one button. Built only from Blizzard templates.
local _, ns = ...
local C = ns.Core
local UI = {}
ns.UI = UI

local frame, open = nil, { changes = true }
local current, auto -- the phase of the step, and the same when we opened its row: the player's own rows stay as they are
local cast -- lies over the main button when the step casts a spell, which addon code may not do
local offered -- the spell it casts now
local hover -- the same for the craft under the mouse: lies over its row

local LESSONS = { vendor = "a vendor", ah = "the Auction House" }

local function tooltip(row)
  local d = row.data
  if not d.id then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetItemByID(d.id)
  local function add(label, value) GameTooltip:AddDoubleLine(label, value, nil, nil, nil, 1, 1, 1) end
  if d.item.bags then
    GameTooltip_AddBlankLineToTooltip(GameTooltip)
    add("In bags", d.item.bags)
    add("In mail", d.item.mail)
    add("To buy", d.item.qty)
    if d.item.limit then add("Pay at most", ns.Money(d.item.limit)) end
  end
  if d.item.tool then GameTooltip_AddDisabledLine(GameTooltip, "A tool to craft with. You keep it.") end
  local l = d.line
  if l then
    GameTooltip_AddBlankLineToTooltip(GameTooltip)
    add("Costs you", ns.Money(l.unitCost))
    add("Planned at", ns.Money(l.price))
    add("Usual price", ns.Money(l.usual))
    GameTooltip_AddNormalLine(GameTooltip, ("Chosen for a %.0f%% return after the auction cut."):format((l.price * (1 - ns.Planner.AH_CUT) / l.unitCost - 1) * 100))
    GameTooltip_AddDisabledLine(GameTooltip, ("From %d days of listings, not sales."):format(l.days))
    if l.held then GameTooltip_AddErrorLine(GameTooltip, "On hold: it now lists below your cost.") end
    GameTooltip_AddInstructionLine(GameTooltip, "Right-click to leave it out")
  end
  if d.item.craft then
    GameTooltip_AddInstructionLine(GameTooltip, d.item.spell and "Click to open " .. d.item.spell .. " and find it" or "Click to find it in the recipe list")
  end
  local learn = d.item.learn
  if learn then
    GameTooltip_AddBlankLineToTooltip(GameTooltip)
    add("Costs", (learn.about and "about " or "") .. ns.Money(learn.cost))
    add("Adds to this plan", "+" .. ns.Money(learn.gain))
    add("Learn from", LESSONS[learn.from])
    GameTooltip_AddDisabledLine(GameTooltip, "Estimated from today's listings. Joins your plans once learned.")
    if learn.from == "vendor" then GameTooltip_AddInstructionLine(GameTooltip, "Click to mark the nearest vendor on your map") end
    GameTooltip_AddInstructionLine(GameTooltip, "Right-click to leave it out")
  end
  if d.item.never then GameTooltip_AddInstructionLine(GameTooltip, "Click to allow it in your next plan") end
  if d.item.shop then GameTooltip_AddInstructionLine(GameTooltip, "Click to show all materials in Auctionator") end
  GameTooltip:Show()
end

local function clicked(row, button)
  local d = row.data
  if d.id and IsModifiedClick() and HandleModifiedItemClick(select(2, C_Item.GetItemInfo(d.id))) then return end -- link it in chat
  if d.phase then
    open[d.phase] = not open[d.phase]
    if auto == d.phase then auto = nil end
    UI.Refresh()
  elseif button == "LeftButton" and d.item.shop then
    ns.Auction.Shop()
  elseif button == "LeftButton" and d.item.craft then
    ns.Craft.Find(d.item.craft)
  elseif button == "LeftButton" and d.item.learn then
    C.PinLesson(d.item.learn)
  elseif button == "LeftButton" and d.item.never then
    C.Never(d.item.never)
  elseif button == "RightButton" and (d.line or d.item.learn) then
    MenuUtil.CreateContextMenu(row, function(_, menu)
      menu:CreateTitle(ns.Name(d.id))
      if d.line then menu:CreateButton("Skip this time", function() C.Skip(d.line) end) end
      menu:CreateButton("Never suggest", function()
        if d.line then C.Skip(d.line, true) else C.Never("r" .. d.item.learn.recipe, true) end
      end)
    end)
  end
end

local function leaveRow()
  if InCombatLockdown() then return end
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
  hover:Show()
end

local function build(row)
  row.note = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  row.note:SetPoint("RIGHT", -6, 0)
  row.bar = row:CreateTexture(nil, "BACKGROUND") -- as the headers in Blizzard's recipe list
  row.bar:SetAllPoints()
  row.bar:SetAtlas("common-button-list-collapseExpand")
  row.sign = row:CreateTexture(nil, "OVERLAY")
  row.sign:SetPoint("CENTER", row, "LEFT", 13, 0)
  local label = row:GetFontString()
  label:SetPoint("RIGHT", row.note, "LEFT", -6, 0)
  label:SetJustifyH("LEFT")
  label:SetWordWrap(false)
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", clicked)
  row:SetScript("OnEnter", enterRow)
  row:SetScript("OnLeave", GameTooltip_Hide)
end

-- Rows are recycled while scrolling: build once, fill every time.
local function fill(row, d)
  local icon = d.icon or d.id and C_Item.GetItemIconByID(d.id)
  local color = d.id and ColorManager.GetColorDataForItemQuality(C_Item.GetItemQualityByID(d.id) or 1)
  row.data = d
  row:SetNormalFontObject(d.active and GameFontNormal or d.empty and GameFontDisable or GameFontHighlight)
  row:SetText((icon and ("|T%s:16|t "):format(icon) or "") .. (color and color.color:WrapTextInColorCode(d.text) or d.text))
  if not row.note then build(row) end -- after SetText, which creates the button's label
  row:GetFontString():SetPoint("LEFT", d.phase and 24 or d.id and 20 or 4, 0)
  row.note:SetText(d.note or "")
  row.bar:SetShown(d.phase ~= nil)
  row.sign:SetShown(d.phase ~= nil)
  row.sign:SetAtlas(open[d.phase] and "common-button-list-minus" or "common-button-list-plus", true) -- true: at its own size, the minus is thin
end

local function noteOf(phase, i)
  if i.never then return "" end
  if i.why then return i.why end
  if i.learn then return "+" .. ns.Money(i.learn.gain - i.learn.cost) end
  if phase == "post" and i.line and i.line.held then return RED_FONT_COLOR:WrapTextInColorCode("On hold") end
  local done = i.done or i.bags and i.bags + i.mail
  return done and ("%d of %d"):format(done, done + i.qty) or "x" .. i.qty
end

-- One row per phase, and one per item under the phases that are open. An empty plan says why instead of listing empty phases.
local function listRows(active)
  if active ~= current then
    if auto then open[auto] = nil end
    current, auto = active, not open[active] and active or nil
    if auto then open[auto] = true end
  end
  local rows, why = {}, nil
  if #ns.Lines() == 0 then
    why = C.Planning() and { { "Loading your items...", "" } } or ns.char.plan and ns.char.plan.why
  end
  for i, w in ipairs(why or {}) do
    rows[i] = { text = w[1], note = w[2], active = i == 1, item = {}, icon = "Interface\\Icons\\INV_Misc_Note_01" }
  end
  for _, p in ipairs(C.Phases()) do
    local n = #p.items
    if n > 0 or not why then
      rows[#rows + 1] = { phase = p.key, text = p.label, active = p.key == active, empty = n == 0,
        note = p.note or n == 1 and "1 item" or n > 1 and n .. " items" or nil }
    end
    if open[p.key] then
      for _, i in ipairs(p.items) do
        rows[#rows + 1] = { id = i.id, line = i.line, item = i, text = ns.Name(i.id), note = noteOf(p.key, i) }
      end
    end
  end
  return rows
end

-- Instead of the plan, until every profession has been open once. A click on a row opens it.
local function lockedRows(professions)
  local rows, done = {}, 0
  for i, p in ipairs(professions) do
    if p.read then done = done + 1 end
    rows[i + 1] = { text = p.name, note = p.read and "Done" or "Click to open", empty = p.read,
      item = { spell = not p.read and p.spell or nil },
      icon = p.read and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-Waiting" }
  end
  rows[1] = { text = "First, open each profession once", note = ("%d of %d"):format(done, #professions), active = true, item = {},
    icon = "Interface\\Icons\\INV_Misc_Book_09" }
  return rows
end

local function ageText(age)
  if not age then return "Scan with Auctionator first" end
  local color = age > 86400 and "|cffff5050" or "|cff999999"
  return color .. "Prices: " .. SecondsToTime(math.max(60, age), true, false, 1) .. " ago|r"
end

local function earnedText(copper)
  if not copper then return "" end
  return "Earned: " .. (copper < 0 and RED_FONT_COLOR:WrapTextInColorCode("-" .. ns.Money(-copper)) or "+" .. ns.Money(copper))
end

-- Not part of the window: a secure child, or one anchored to it, would lock the window in combat.
-- So it lies over the main button and lets go before a fight. An offer already made is left alone.
local function offerSpell(step)
  local spell = step and step.spell
  if InCombatLockdown() or spell == offered then return end
  offered = spell
  ClearOverrideBindings(cast)
  cast:ClearAllPoints()
  cast:SetShown(spell ~= nil)
  if not spell then return end
  cast:SetAttribute("spell", spell)
  cast:SetText(step.text)
  cast:SetAllPoints(frame.go)
  for _, key in ipairs({ GetBindingKey("NEXTGOLD_NEXT") }) do
    SetOverrideBindingClick(cast, true, key, "NextGoldCastButton")
  end
end

-- Coppers say nothing in a sum of gold.
local function rounded(copper) return ns.Money(copper >= 10000 and math.floor(copper / 100 + 0.5) * 100 or copper) end

local function planText(plan)
  if not plan or plan.profit <= 0 then return "" end
  return ("Spend %s, expect +%s"):format(rounded(plan.spend), rounded(plan.profit))
end

-- The main button and the line above it. Cheap, for what changes often. Returns the step.
function UI.ShowStep()
  if not frame or not frame:IsShown() then return end
  local step = C.NextStep()
  offerSpell(step)
  C.Guide(step)
  frame.go:SetText(step.text)
  frame.about:SetText(step.about or "")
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
  local locked = step.professions
  local scanning = C.Scanning() -- the main button tells how far
  frame.list:SetDataProvider(CreateDataProvider(locked and lockedRows(locked) or listRows(scanning and current or step.phase)), ScrollBoxConstants.RetainScrollPosition)
  local under = hover.row and hover.row.data.item -- rows are recycled: the one under the mouse may be another item now
  if hover.row and not (hover.row:IsShown() and under and under.spell == hover:GetAttribute("spell")) then leaveRow() end
  local plan = ns.char.plan
  frame.gain:SetEnabled(not locked)
  frame.gain:SetText(locked and "Planning unlocks when all are done."
    or planText(plan))
  frame.reset:SetShown(not locked and #ns.Lines() > 0)
  frame.earned:SetText(earnedText(ns.Mail.Earned()))
  frame.age:SetText((locked or scanning) and "" or ageText(ns.Sources.ScanAge()))
  frame.rescan:SetShown(not locked and not scanning)
  frame.rescan:SetEnabled(C.CanScan())
  frame.rescan:SetAlpha(C.CanScan() and 1 or 0.4)
end

local function text(font, ...)
  local s = frame:CreateFontString(nil, "ARTWORK", font)
  s:SetPoint(...)
  return s
end

local function createWindow()
  frame = CreateFrame("Frame", "NextGoldFrame", UIParent, "ButtonFrameTemplate")
  frame:Hide()
  local size = ns.db.size or { 338, 344 }
  frame:SetSize(size[1], size[2])
  frame:SetResizable(true)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("HIGH")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetTitle("Next Gold")
  ButtonFrameTemplate_HidePortrait(frame)
  ButtonFrameTemplate_HideButtonBar(frame)
  frame.Inset:SetPoint("BOTTOMRIGHT", -6, 82)
  frame.grip = CreateFrame("Button", nil, frame, "PanelResizeButtonTemplate")
  frame.grip:SetPoint("BOTTOMRIGHT", -4, 4)
  frame.grip:Init(frame, 338, 240) -- the smallest size
  frame.grip:SetOnResizeStoppedCallback(function() ns.db.size = { frame:GetSize() } end)
  tinsert(UISpecialFrames, "NextGoldFrame") -- Escape closes it
end

local function createList()
  frame.list = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
  frame.list:SetPoint("TOPLEFT", frame.Inset, 6, -5)
  frame.list:SetPoint("BOTTOMRIGHT", frame.Inset, -22, 5)
  local bar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", frame.list, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", frame.list, "BOTTOMRIGHT", 6, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(22)
  view:SetElementInitializer("Button", fill)
  ScrollUtil.InitScrollBoxListWithScrollBar(frame.list, bar, view)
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
  hover:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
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

local function createFooter()
  frame.earned = text("GameFontHighlightSmall", "TOPLEFT", 16, -37)
  frame.about = text("GameFontHighlightSmall", "BOTTOMLEFT", 14, 65) -- what the button does or waits for, and why
  frame.about:SetPoint("BOTTOMRIGHT", -14, 65)
  frame.about:SetJustifyH("LEFT")
  frame.about:SetWordWrap(false)
  frame.gain = CreateFrame("Button", nil, frame) -- the plan in one line. A click makes another one
  frame.gain:SetPoint("BOTTOMLEFT", 14, 46)
  frame.gain:SetPoint("BOTTOMRIGHT", -34, 46)
  frame.gain:SetHeight(16)
  frame.gain:SetNormalFontObject(GameFontHighlightSmall)
  frame.gain:SetHighlightFontObject(GameFontNormalSmall)
  frame.gain:SetText(" ") -- creates its label
  frame.gain:GetFontString():SetPoint("LEFT")
  frame.gain:SetScript("OnClick", C.AskPlan)
  explain(frame.gain, "Your plan", function() return "Click for a new plan with another amount" end, function()
    local budget = ns.char.plan and ns.char.plan.budget
    return (budget and "You invest up to " .. ns.Money(budget) .. ". " or "")
      .. "It spends less when more goods would be hard to sell. Your own sales raise that limit. "
      .. "Crafts that earn less than " .. ns.Money(ns.Planner.WAGE * 60) .. " a minute are left out."
  end)
  frame.reset = CreateFrame("Button", nil, frame)
  frame.reset:SetSize(16, 16)
  frame.reset:SetPoint("BOTTOMRIGHT", -14, 46)
  frame.reset:SetNormalTexture("Interface\\PaperDollInfoFrame\\UI-GearManager-LeaveItem-Transparent")
  frame.reset:SetHighlightTexture("Interface\\PaperDollInfoFrame\\UI-GearManager-LeaveItem-Transparent", "ADD")
  frame.reset:SetScript("OnClick", C.Reset)
  explain(frame.reset, "Reset the plan", function() return "Click to drop it. Goods ready to post stay" end)
  -- As wide as the text and the icon, so that both show the tooltip. It works while disabled too.
  frame.rescan = CreateFrame("Button", nil, frame)
  frame.rescan:SetSize(16, 16)
  frame.rescan:SetPoint("TOPRIGHT", -14, -34)
  frame.rescan:SetNormalTexture("Interface\\Buttons\\UI-RefreshButton")
  frame.rescan:SetHighlightTexture("Interface\\Buttons\\UI-RefreshButton", "ADD")
  frame.rescan:SetHitRectInsets(-130, 0, 0, 0)
  frame.rescan:SetScript("OnClick", C.Scan)
  explain(frame.rescan, "Prices of Auctionator's last scan", function()
    return C.CanScan() and "Click to scan again" or "Go to the Auction House to scan again"
  end)
  frame.age = text("GameFontHighlightSmall", "RIGHT", frame.rescan, "LEFT", -3, 0)
  frame.go = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  frame.go:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 20, 40)
  frame.go:SetPoint("BOTTOMRIGHT", -20, 8) -- leaves room for the grip
  frame.go:SetScript("OnClick", C.Run)
  cast = secureButton("NextGoldCastButton", "SecureActionButtonTemplate,UIPanelButtonTemplate")
  cast:SetAttribute("type", "spell")
  explain(frame.go, "Next step", keyHint)
  explain(cast, "Next step", keyHint)
end

function UI.Create()
  createWindow()
  createList()
  createFooter()
  createHover()
  frame:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN) UI.Refresh() C.Fresh() end)
  frame:SetScript("OnHide", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) offerSpell() leaveRow() end)
end

-- The last moment it can be hidden: it must not float over a fight.
ns.On("PLAYER_REGEN_DISABLED", function() offerSpell() leaveRow() end)
ns.On("PLAYER_REGEN_ENABLED", UI.Refresh)

local function somethingToDo()
  local step = C.NextStep()
  if ns.at.ah and ns.char.plan and step.phase == "plan" then return true end -- done, or empty: offer the next one
  return #ns.Lines() > 0 and step.here and (step.run or ns.at.ah) -- there, also while it checks prices
end

-- Beside Blizzard's window. Opens by itself only when a plan has something to do there.
function UI.Dock(host)
  if host and not frame:IsShown() and somethingToDo() then frame:Show() end
  if host and frame:IsShown() and frame.host ~= host then
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", host, "TOPRIGHT", 8, 0)
    frame.host = host
  end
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
