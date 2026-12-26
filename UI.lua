-- One window, one plan, one button. Built only from Blizzard templates.
local _, ns = ...
local C = ns.Core
local UI = {}
ns.UI = UI

local frame, open = nil, {}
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
  local l = d.line
  if l then
    GameTooltip_AddBlankLineToTooltip(GameTooltip)
    add("Costs you", ns.Money(l.unitCost))
    add("Planned at", ns.Money(l.price))
    add("Usual price", ns.Money(l.usual))
    GameTooltip:AddLine(("Chosen for a %.0f%% return after the auction cut."):format((l.price * (1 - ns.Planner.AH_CUT) / l.unitCost - 1) * 100))
    GameTooltip_AddDisabledLine(GameTooltip, ("From %d days of listings, not sales."):format(l.days))
    if l.held then GameTooltip:AddLine("On hold: it now lists below your cost.", 1, 0.3, 0.3, true) end
    GameTooltip_AddInstructionLine(GameTooltip, "Right-click to skip")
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
    GameTooltip_AddInstructionLine(GameTooltip, "Right-click to dismiss")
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
  elseif button == "RightButton" and d.item.learn then
    MenuUtil.CreateContextMenu(row, function(_, menu)
      menu:CreateTitle(ns.Name(d.id))
      menu:CreateButton("Never suggest", function() C.Never("r" .. d.item.learn.recipe, true) end)
    end)
  elseif button == "RightButton" and d.line then
    MenuUtil.CreateContextMenu(row, function(_, menu)
      menu:CreateTitle(ns.Name(d.id))
      menu:CreateButton("Skip this time", function() C.Skip(d.line) end)
      menu:CreateButton("Never suggest", function() C.Skip(d.line, true) end)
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
  local rows, why = {}, #ns.Lines() == 0 and ns.char.plan and ns.char.plan.why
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
  if C.Scanning() then return "Scanning prices..." end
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

function UI.Refresh()
  if not frame then return end
  if not frame:IsShown() then -- the arrow still leads from place to place
    if ns.char.marked and not ns.at.ah then C.Guide(C.NextStep()) end
    return
  end
  local step = C.NextStep()
  local locked = step.professions
  offerSpell(step)
  C.Guide(step)
  frame.list:SetDataProvider(CreateDataProvider(locked and lockedRows(locked) or listRows(step.phase)), ScrollBoxConstants.RetainScrollPosition)
  local under = hover.row and hover.row.data.item -- rows are recycled: the one under the mouse may be another item now
  if hover.row and not (hover.row:IsShown() and under and under.spell == hover:GetAttribute("spell")) then leaveRow() end
  frame.go:SetText(step.text)
  frame.go:SetEnabled(step.run ~= nil)
  local plan = ns.char.plan
  frame.gain:SetText(locked and "Invest and Plan unlock when all are done."
    or plan and plan.profit > 0 and ("Plan: spend %s, expect +%s"):format(ns.Money(plan.spend), ns.Money(plan.profit)) or "")
  frame.earned:SetText(earnedText(ns.Mail.Earned()))
  frame.age:SetText(locked and "" or ageText(ns.Sources.ScanAge()))
  frame.rescan:SetShown(not locked)
  frame.rescan:SetEnabled(C.CanScan())
  frame.rescan:SetAlpha(C.CanScan() and 1 or 0.4)
  if locked then frame.budget:ClearFocus() end
  frame.budget:SetEnabled(not locked)
  frame.budget:SetAlpha(locked and 0.5 or 1)
  frame.plan:SetEnabled(not locked)
  if not locked and C.Stale() then frame.plan:LockHighlight() else frame.plan:UnlockHighlight() end
  if not frame.budget:HasFocus() then frame.budget:SetNumber(math.floor(C.Budget() / 10000)) end
end

local function makePlan()
  if frame.budget:HasFocus() then
    C.SetBudget(frame.budget:GetNumber() * 10000)
    frame.budget:ClearFocus()
  end
  C.MakePlan()
end

local function text(font, ...)
  local s = frame:CreateFontString(nil, "ARTWORK", font)
  s:SetPoint(...)
  return s
end

local function createWindow()
  frame = CreateFrame("Frame", "NextGoldFrame", UIParent, "ButtonFrameTemplate")
  frame:Hide()
  frame:SetSize(338, 344)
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
  frame.Inset:SetPoint("BOTTOMRIGHT", -6, 80)
  tinsert(UISpecialFrames, "NextGoldFrame") -- Escape closes it
end

local function createBudget()
  local label = text("GameFontNormal", "TOPLEFT", 16, -36)
  label:SetText("Invest")
  frame.budget = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
  frame.budget:SetSize(48, 20)
  frame.budget:SetPoint("LEFT", label, "RIGHT", 10, 0)
  frame.budget:SetAutoFocus(false)
  frame.budget:SetNumeric(true)
  frame.budget:SetMaxLetters(6)
  frame.budget:SetScript("OnEnterPressed", makePlan)
  frame.budget:SetScript("OnEscapePressed", function(box) box:ClearFocus() UI.Refresh() end)
  text("GameFontHighlight", "LEFT", frame.budget, "RIGHT", 4, 0):SetText(CreateAtlasMarkup("coin-gold", 14, 14))
  frame.plan = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  frame.plan:SetSize(60, 22)
  frame.plan:SetPoint("TOPRIGHT", -12, -31)
  frame.plan:SetText("Plan")
  frame.plan:SetScript("OnClick", makePlan)
  frame.plan:SetScript("OnEnter", function(b)
    if not C.Stale() then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetText("Prices are newer than this plan")
    GameTooltip_AddInstructionLine(GameTooltip, "Click to plan again")
    GameTooltip:Show()
  end)
  frame.plan:SetScript("OnLeave", GameTooltip_Hide)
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

local function scanTooltip(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText("Auction House prices")
  GameTooltip:AddLine("Plans use the prices of Auctionator's last full scan.", 1, 1, 1, true)
  GameTooltip_AddInstructionLine(GameTooltip, C.Scanning() and "Scanning now..." or C.CanScan() and "Click to scan again"
    or "Go to the Auction House to scan again")
  GameTooltip:Show()
end

local function goTooltip(owner)
  local key = GetBindingKey("NEXTGOLD_NEXT")
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText("Next step")
  GameTooltip_AddInstructionLine(GameTooltip, key and "Your key: " .. GetBindingText(key) or "Set a key for this in Options, Keybindings, AddOns")
  GameTooltip:Show()
end

local function createFooter()
  frame.earned = text("GameFontHighlightSmall", "BOTTOMLEFT", 14, 64)
  frame.gain = text("GameFontHighlightSmall", "BOTTOMLEFT", 14, 50)
  -- As wide as the text and the icon, so that both show the tooltip. It works while disabled too.
  frame.rescan = CreateFrame("Button", nil, frame)
  frame.rescan:SetSize(16, 16)
  frame.rescan:SetPoint("BOTTOMRIGHT", -12, 61) -- beside what was earned: the plan needs a whole line
  frame.rescan:SetNormalTexture("Interface\\Buttons\\UI-RefreshButton")
  frame.rescan:SetHighlightTexture("Interface\\Buttons\\UI-RefreshButton", "ADD")
  frame.rescan:SetHitRectInsets(-130, 0, 0, 0)
  frame.rescan:SetMotionScriptsWhileDisabled(true)
  frame.rescan:SetScript("OnClick", C.Scan)
  frame.rescan:SetScript("OnEnter", scanTooltip)
  frame.rescan:SetScript("OnLeave", GameTooltip_Hide)
  frame.age = text("GameFontHighlightSmall", "RIGHT", frame.rescan, "LEFT", -3, 0)
  frame.go = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  frame.go:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 10, 40)
  frame.go:SetPoint("BOTTOMRIGHT", -10, 8)
  frame.go:SetScript("OnClick", C.Run)
  cast = secureButton("NextGoldCastButton", "SecureActionButtonTemplate,UIPanelButtonTemplate")
  cast:SetAttribute("type", "spell")
  frame.go:SetMotionScriptsWhileDisabled(true)
  for _, b in ipairs({ frame.go, cast }) do
    b:SetScript("OnEnter", goTooltip)
    b:SetScript("OnLeave", GameTooltip_Hide)
  end
end

function UI.Create()
  createWindow()
  createBudget()
  createList()
  createFooter()
  createHover()
  frame:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN) UI.Refresh() C.Fresh() end)
  frame:SetScript("OnHide", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) offerSpell() leaveRow() end)
end

-- The last moment it can be hidden: it must not float over a fight.
ns.On("PLAYER_REGEN_DISABLED", function() offerSpell() leaveRow() end)
ns.On("PLAYER_REGEN_ENABLED", UI.Refresh)
ns.On("TRADE_SKILL_CLOSE", function() if frame:IsShown() then C.Fresh() end end) -- the first plan, once all professions are read

local function somethingToDo()
  local step = C.NextStep()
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
