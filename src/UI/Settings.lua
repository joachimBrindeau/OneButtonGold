-- The settings window. Nothing changes before they are saved.
local _, ns = ...

local COLUMN, HEIGHT = 210, 30 -- where the controls begin, and how high a control row is
local frame, options -- the window and its scrollable form
local height = 0
local key -- the key on its button, false for none
local choices = {} -- choices made since the window opened

-- The same profile choices in the settings and in the shortcut on the main window.
function ns.UI.ProfileMenu(parent, width, selected, pick)
  local function about(tooltip, p)
    GameTooltip_SetTitle(tooltip, p.label)
    GameTooltip_AddNormalLine(tooltip, p.about)
  end
  local menu = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
  menu:SetWidth(width)
  local function chosen(id) return id == selected() end
  menu:SetTooltip(function(tooltip)
    for _, p in ipairs(ns.Planner.PROFILES) do if chosen(p.key) then return about(tooltip, p) end end
  end)
  local function pickProfile(id) pick(id) end
  menu:SetupMenu(function(_, root)
    for _, p in ipairs(ns.Planner.PROFILES) do
      root:CreateRadio(p.label, chosen, pickProfile, p.key):SetTooltip(function(tooltip) about(tooltip, p) end)
    end
  end)
  return menu
end

local PROFESSIONS = {
  level = { all = "All professions", about = "Leveler only counts skill in the selected profession." },
  collect = { about = "Learner leads to every recipe you do not know for this profession." },
}
-- The professions of one profile, also in both windows. field: where ns.char keeps the choice.
-- staged: returns a choice that is not saved yet, nil without one. False is for all professions.
function ns.UI.ProfessionMenu(parent, width, field, staged, pick)
  local texts = PROFESSIONS[field]
  local menu = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
  menu:SetWidth(width)
  menu:SetDefaultText(NONE)
  menu:SetTooltip(function(tooltip)
    GameTooltip_SetTitle(tooltip, menu:GetText())
    GameTooltip_AddNormalLine(tooltip, texts.about)
  end)
  menu:SetupMenu(function(_, root)
    local professions = ns.Sources.Professions()
    local function chosen(id)
      local wanted = staged()
      if wanted == nil then wanted = ns.char[field] end
      for _, p in ipairs(professions) do if p.id == wanted then return id == wanted end end
      return id == (not texts.all and professions[1] and professions[1].id)
    end
    local function pickProfession(id) pick(id) end
    if texts.all then root:CreateRadio(texts.all, chosen, pickProfession, false) end
    for _, p in ipairs(professions) do root:CreateRadio(p.name, chosen, pickProfession, p.id) end
  end)
  return menu
end

local function heading(text)
  local header = CreateFrame("Frame", nil, options, "SettingsListSectionHeaderTemplate")
  header:SetPoint("TOPLEFT", 0, -height)
  header:SetPoint("TOPRIGHT", 0, -height)
  header.Title:SetText(text)
  height = height + header:GetHeight()
end

-- One setting: its name at the left, its control in the column. inset: how far the art of the control sticks out at its left.
local function row(text, control, inset)
  local y = -height - HEIGHT / 2
  height = height + HEIGHT
  local label = options:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  label:SetPoint("LEFT", options, "TOPLEFT", 0, y)
  label:SetText(text)
  control:SetPoint("LEFT", options, "TOPLEFT", COLUMN + (inset or 0), y)
  return control
end

---------------------------------------------------------------- the key

-- Blizzard's own listener belongs to its options, which break when an addon uses it. The same button and rules, though.
local press
local function drawKey(listening)
  options.key:SetSelected(listening or false)
  options.key:SetText(listening and "Press a key" or key and GetBindingText(key) or NOT_BOUND)
  -- The native key scripts consume input by default. In particular Escape must not reach UISpecialFrames.
  for _, script in ipairs({ "OnKeyDown", "OnGamePadButtonDown", "OnMouseWheel" }) do options.key:SetScript(script, listening and press or nil) end
  options.listening = listening
end
function press(_, input)
  if input == "ESCAPE" then return drawKey() end
  if type(input) == "number" then input = input > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN" end
  input = GetConvertedKeyOrButton(input)
  if IsKeyPressIgnoredForBinding(input) then return end -- such as Shift, until the key that goes with it
  key = CreateKeyChordStringUsingMetaKeyState(input)
  drawKey()
end
local function clickKey(_, button)
  local left, right = button == "LeftButton", button == "RightButton"
  if options.listening and not (left or right) then return press(nil, button) end
  if right and not options.listening then key = false end
  local typing = GetCurrentKeyBoardFocus()
  if typing then typing:ClearFocus() end -- it would get the key instead
  drawKey(left and not options.listening)
end

local function saveKey()
  local action = ns.UI.NEXT_BINDING
  local old, second = GetBindingKey(action)
  if key == (old or false) then return end
  if InCombatLockdown() then return ns.Say("The game does not let keys change during a fight. Set it again after it.") end
  local other = key and GetBindingAction(key) or ""
  for _, k in pairs({ old, second }) do SetBinding(k) end
  if key and not SetBinding(key, action) then
    ns.Say("The game does not allow that key.")
    if old then SetBinding(old, action) end
  elseif other ~= "" and other ~= action then ns.Say(("%s no longer does this: %s."):format(GetBindingText(key), GetBindingName(other))) end
  if key and second and second ~= key then SetBinding(second, action) end
  SaveBindings(GetCurrentBindingSet())
end

---------------------------------------------------------------- the form

local function save(refresh)
  local copper = MoneyInputFrame_GetCopper(options.limit)
  ns.Core.SetLimit(copper > 0 and copper or nil)
  ns.char.loss = MoneyInputFrame_GetCopper(options.loss)
  ns.db.hideMinimap = not options.minimap:GetChecked() or nil
  ns.db.keepUndercut = not options.cancel:GetChecked() or nil
  saveKey()
  if choices.collect then ns.Core.SetCollecting(choices.collect) end
  if choices.level ~= nil and ns.Core.SetLeveling(choices.level or nil) then refresh = true end
  if ns.Core.SetCleaning(not options.bags:GetChecked(), not options.bank:GetChecked()) then refresh = true end
  if choices.profile and ns.Core.SetProfile(choices.profile) then return end
  if refresh then ns.Core.RefreshPlan() else ns.Core.Replan() end
end
local function close() frame:Hide() end
local function accept() save() close() end

local function moneyRow(text, name, scroll) -- the boxes need a name
  local input = CreateFrame("Frame", name, options, "MoneyInputFrameTemplate")
  local top = height
  row(text, input, 5)
  for _, box in ipairs({ input.gold, input.silver, input.copper }) do
    box:SetScript("OnEnterPressed", accept)
    box:HookScript("OnEscapePressed", close)
    box:HookScript("OnEditFocusGained", function()
      if options.listening then drawKey() end
      local offset, visible = scroll:GetDerivedScrollOffset(), scroll:GetVisibleExtent()
      if top < offset then scroll:ScrollToOffset(top, true)
      elseif top + HEIGHT > offset + visible then scroll:ScrollToOffset(top + HEIGHT - visible, true) end
    end)
  end
  return input
end

local function checkbox(text)
  local box = row(text, CreateFrame("CheckButton", nil, options, "MinimalCheckboxTemplate"))
  box:SetHitRectInsets(-COLUMN, 0, 0, 0) -- its name can be clicked too
  return box
end

local function professionRow(text, field)
  return row(text, ns.UI.ProfessionMenu(options, 160, field, function() return choices[field] end, function(id) choices[field] = id end))
end

local function footer(text, width, x, click)
  local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  button:SetPoint("BOTTOM", x, 20)
  button:SetSize(width, 26)
  button:SetText(text)
  button:SetScript("OnClick", click)
  return button
end

local function create()
  frame = ns.UI.NewWindow("OneButtonGoldSettingsFrame", "Settings", "settingsSize", { main = ns.UI.frame, insetTop = 28 })
  local scroll = CreateFrame("Frame", nil, frame, "WowScrollBox")
  scroll:SetPoint("TOPLEFT", frame.Inset, 6, -5)
  scroll:SetPoint("BOTTOMRIGHT", frame.Inset, -15, 5)
  local bar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 4, 0)
  bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 4, 0)
  options = CreateFrame("Frame", nil, scroll)
  options.scrollable, frame.options = true, options
  heading(GENERAL)
  options.profile = row("Profile", ns.UI.ProfileMenu(options, 160, function() return choices.profile or ns.Core.Profile().key end,
    function(id) choices.profile = id end))
  options.key = row("Key for the next step", CreateFrame("Button", nil, options, "KeyBindingFrameBindingButtonTemplate"))
  options.key:SetSize(160, 22) -- as in the game's options
  options.key:SetScript("OnClick", clickKey)
  ns.UI.Explain(options.key, "Key for the next step", "Click, then press a key\nRight-click for no key")
  options.minimap = checkbox("Minimap button")
  options.cancel = checkbox("Cancel undercut auctions")
  options.limit = moneyRow("Most gold at work, empty for auto", "OneButtonGoldLimit", scroll)
  heading("Leveler")
  options.level = professionRow("Profession to level", "level")
  options.loss = moneyRow("Most to lose for a skill point", "OneButtonGoldLoss", scroll)
  heading("Learner")
  options.collect = professionRow("Profession to collect for", "collect")
  heading("Cleaner")
  options.bags = checkbox("Sell from your bags")
  options.bank = checkbox("Sell from your bank")
  options:SetHeight(height + 8)
  MoneyInputFrame_SetNextFocus(options.limit, options.loss.gold)
  MoneyInputFrame_SetPreviousFocus(options.loss, options.limit.copper)
  local view = CreateScrollBoxLinearView()
  view:SetPanExtent(HEIGHT)
  ScrollUtil.InitScrollBoxWithScrollBar(scroll, bar, view)
  frame.save = footer(SAVE, 90, -110, accept)
  frame.cancel = footer(CANCEL, 90, -12, close)
  frame.refresh = footer("Refresh plan", 114, 98, function() save(true) close() end)

  frame:HookScript("OnShow", function()
    choices = {}
    for _, menu in ipairs({ options.profile, options.level, options.collect }) do menu:GenerateMenu() end
    for input, copper in pairs({ [options.limit] = ns.char.limit or 0, [options.loss] = ns.char.loss or 0 }) do
      MoneyInputFrame_ResetMoney(input)
      MoneyInputFrame_SetCopper(input, copper)
    end
    options.minimap:SetChecked(not ns.db.hideMinimap)
    options.cancel:SetChecked(not ns.db.keepUndercut)
    options.bags:SetChecked(not ns.char.keepBags)
    options.bank:SetChecked(not ns.char.keepBank)
    key = GetBindingKey(ns.UI.NEXT_BINDING) or false
    drawKey()
    scroll:ScrollToBegin(true)
  end)
  frame:HookScript("OnHide", function() drawKey() end) -- no longer waits for a key
end

function ns.UI.AskSettings()
  if not frame then create() end
  frame:Show()
end

function ns.UI.ToggleSettings()
  if frame and frame:IsShown() then close() else ns.UI.AskSettings() end
end
