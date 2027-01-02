-- Simulates frames, widgets, bindings, menus, tooltips.
local G, none = ...

-- Only these methods exist: a misspelled one fails the test.
local M = {}
for _, m in ipairs({
  "SetNormalAtlas", "SetHighlightAtlas", "SetTexture", "AddMaskTexture",
  "SetJustifyH", "SetWordWrap", "SetHighlightTexture", "RegisterForClicks", "SetNormalTexture", "SetAtlas", "SetMotionScriptsWhileDisabled", "SetSelected" }) do M[m] = none end
function G.frame() return setmetatable({ shown = true, scripts = {}, events = {} }, { __index = M }) end
function M:RegisterEvent(e) self.events[e] = true end
function M:UnregisterEvent(e) self.events[e] = nil end
GameFontNormal, GameFontHighlight, GameFontDisable = "normal", "highlight", "disable"
function M:SetNormalFontObject(font) self.font = assert(font, "no such font") end
function M:SetScript(e, f) self.scripts[e] = f end
function M:Show() if not self.shown then self.shown = true if self.scripts.OnShow then self.scripts.OnShow(self) end end end
function M:Hide() if self.shown then self.shown = false if self.scripts.OnHide then self.scripts.OnHide(self) end end end
function M:SetAttribute(k, v) assert(not G.combat, "protected in combat") self.attributes = self.attributes or {} self.attributes[k] = v end
function M:GetAttribute(k) return self.attributes and self.attributes[k] end
function M:SetAllPoints(f) self.over = f end
function M:ClearAllPoints() self.over, self.restored, self.point, self.points = nil, nil, nil, {} end
function M:GetNumPoints()
  if self.restored then return 1 end
  local n = 0
  for _ in pairs(self.points or {}) do n = n + 1 end
  return n
end
function M:HookScript(e, f) local old = self.scripts[e] self.scripts[e] = function(...) if old then old(...) end f(...) end end
function M:GetRight() return self.right or 500 end
function M:GetLeft() return self:GetRight() - self:GetWidth() end
function M:GetWidth() return self.w or 380 end
function M:GetHeight() return self.h end
function M:SetHeight(h) self.h = h end
function M:SetWidth(w) self.w = w end
function M:SetPoint(point, ...)
  assert(not self.restored, "SetPoint would result in anchor family connection")
  self.point, self.x = point, ...
  self.points = self.points or {}
  self.points[point] = { ... }
end
function M:GetPointByName(point)
  local args = self.points and self.points[point]
  if args then return point, unpack(args) end
end
function M:SetResizable(on) self.resizable = on end
function M:SetFrameStrata(strata) self.strata = strata end
function M:SetToplevel(on) self.toplevel = on end
function M:Raise() G.raised = self end
function M:SetClampedToScreen(on) self.clamped = on end
function M:SetDontSavePosition(on) self.dontSave = on end
function M:SetUserPlaced(on) self.userPlaced = on end
function M:Init(target, w, h) self.resizeTarget, self.minWidth, self.minHeight = target, w, h end
function M:IsActive() return self.resizing end

-- Moving and sizing both detach from other frames and can mark a frame for native layout persistence.
local function finishPlacement(f)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", f.dragX or 20, f.dragY or 700)
  f.userPlaced = true
end

function G.drag(frame, x, y)
  frame.scripts.OnDragStart(frame)
  frame.dragX, frame.dragY = x, y
  frame.scripts.OnDragStop(frame)
end

function G.resize(frame, w, h)
  local grip = frame.grip
  grip.resizing = true
  frame:SetSize(math.max(w, grip.minWidth), math.max(h, grip.minHeight))
  finishPlacement(frame)
  grip.resizing = false
  grip.resized(frame)
end

function G.click(frame, button) frame.scripts.OnClick(frame, button or "LeftButton") end
-- What the tooltip tells with the mouse on a frame.
function G.tip(frame)
  GameTooltip.lines = {}
  frame.scripts.OnEnter(frame)
  return table.concat(GameTooltip.lines, "\n")
end

function G.keyDown(key)
  if key == "ESCAPE" and G.focus and G.focus.scripts.OnEscapePressed then
    return G.focus.scripts.OnEscapePressed(G.focus)
  end
  for i = #G.made, 1, -1 do
    local f = G.made[i]
    if f:IsVisible() and f.scripts.OnKeyDown then
      f.scripts.OnKeyDown(f, key)
      return true -- scripts receive the key before bindings and block it by default
    end
  end
  if key ~= "ESCAPE" then G.gameKey = key return end
  for _, name in pairs(UISpecialFrames) do
    local frame = _G[name]
    if frame and frame:IsShown() then frame:Hide() end
  end
end
function G.escape() return G.keyDown("ESCAPE") end

function M:SetShown(s) if s then self:Show() else self:Hide() end end
function M:IsShown() return self.shown end
function M:IsVisible() return self:IsShown() and (not self.parent or self.parent:IsVisible()) end
function M:SetSize(w, h)
  local changed = w ~= self.w or h ~= self.h
  self.w, self.h = w, h
  if not changed then return end
  if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, w, h) end
  if self.list then self.list:SetSize(w - 28, h) end -- ScrollBox insets
  for _, d in ipairs(self.rows or {}) do d.row:SetSize(w, d.row.h) end
end
function M:GetSize() return self.w, self.h end
function M:SetOnResizeStoppedCallback(f) self.resized = f end
function M:SetText(t) self.text = t if self.label then self.label.text = t end end
function M:GetText() return self.text end
function M:GetUnboundedStringWidth() return #(tostring(self.text or ""):gsub("|T.-|t", "  ")) * 6 end -- an icon is not its code
function M:IsTruncated() return self:GetUnboundedStringWidth() > self:GetWidth() end
function M:GetHighlightTexture() self.highlight = self.highlight or G.frame() return self.highlight end
function M:SetTitle(t) self.title = t end
function M:SetupMenu(f) self.generator = f end
function M:SetDefaultText(text) self.defaultText = text end
function M:SetSelectionText(f) self.selectionText = f end
function M:SignalUpdate()
  local chosen = {}
  for _, c in ipairs(G.choices(self)) do if c.chosen then chosen[#chosen + 1] = c end end
  self:SetText(self.selectionText and self.selectionText(chosen) or chosen[1] and chosen[1].text or self.defaultText)
end
M.GenerateMenu = M.SignalUpdate
function M:SetTooltip(f) self.tooltip = f end
-- The choices of a dropdown, the window's profiles by default: { key, chosen, pick, text, tooltip } each.
function G.choices(menu)
  local out = {}
  menu = menu or OneButtonGoldFrame.profile
  local function add(_, label, is, set, key)
    local c = G.frame()
    c.key, c.chosen, c.text = key, is(key), label
    c.pick = function() set(key) menu:SignalUpdate() end
    out[#out + 1] = c
    return c
  end
  menu.generator(menu, { CreateRadio = add, CreateCheckbox = add, CreateTitle = function() end, SetScrollMode = function() end })
  return out
end
function M:GetScript(name) return self.scripts[name] end
function M:SetHitRectInsets(left) self.inset = left end
function M:EnableMouse(e) self.mouse = e end
function M:SetEnabled(e) self.enabled = e end
function M:SetChecked(c) self.checked = c end
function M:GetChecked() return self.checked end
function M:SetFocus() G.focus = self if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end end
function M:ClearFocus() G.focus = nil end
function M:SetAlpha(a) self.alpha = a end
function M:CreateFontString() return G.frame() end
M.CreateTexture, M.CreateMaskTexture, M.GetNormalTexture = M.CreateFontString, M.CreateFontString, M.CreateFontString
function M:SetAtlas(name) self.atlas = name end
function M:GetFontString() -- a button has no label before its first text. The game centers it
  if self.text and not self.label then self.label = G.frame() self.label:SetText(self.text) self.label:SetPoint("CENTER") end
  return self.label
end
function M:SetDataProvider(p) -- rows are recycled, so each one is filled twice
  local old = self.rows or {}
  self.rows = p
  if not OneButtonGoldLogFrame or OneButtonGoldLogFrame.list ~= self then G.rows = p end
  for _, d in ipairs(old) do G.releaseRow(self, d.row) end
  for i, d in ipairs(p) do
    local r = old[i] and old[i].row or G.frame()
    r:SetSize(self:GetWidth(), 22) -- layout comes before the initializer
    self.view.fill(r, d) self.view.fill(r, d) setmetatable(d, { __index = { row = r } }) r:Show()
  end
end

function G.releaseRow(list, row)
  if list.view.reset then list.view.reset(row, row.data) end -- before the frame factory releases it
  row:Hide()
end

function G.settings()
  local window = OneButtonGoldSettingsFrame
  return window and window:IsShown() and window or nil
end

-- The player saves settings: an amount, or nil to keep what it proposes. enter: with the key, not the button.
-- loss: the same for what a skill point may lose.
function G.invest(copper, enter, loss)
  local window = assert(G.settings(), "settings are closed")
  if copper then MoneyInputFrame_SetCopper(OneButtonGoldLimit, copper) end
  if loss then MoneyInputFrame_SetCopper(OneButtonGoldLoss, loss) end
  if loss then assert(OneButtonGoldLoss.shown, "does not ask for a loss") end
  if enter then OneButtonGoldLimit.gold.scripts.OnEnterPressed()
  else G.click(window.save) end
  if G.draw then G.draw() end
end
-- Opens the settings, also in a game without the window.
function G.askSettings()
  local ns = G.ns
  if not ns.UI then
    ns = G.load(setmetatable({}, { __index = G.ns }), function(f) return f:find("^src/UI/Shared/[FB]") or f == "src/UI/Settings.lua" end)
  end
  ns.UI.AskSettings()
end
function G.refreshPlan() local button = assert(G.settings(), "settings are closed").refresh G.click(button) if G.draw then G.draw() end end

function G.fire(e, ...)
  for _, f in ipairs(G.made) do if f.events[e] then f.scripts.OnEvent(f, e, ...) end end
  if G.draw then G.draw() end
end

local named = {}
local function moneyFrame(f)
  f.gold, f.silver = G.frame(), G.frame()
  f.copper = G.frame()
  for _, box in ipairs({ f.gold, f.silver, f.copper }) do box:SetScript("OnEscapePressed", M.ClearFocus) end
  -- The native money inputs send Tab from copper and Shift-Tab from gold to their configured neighbours.
  f.copper:SetScript("OnTabPressed", function(box)
    if G.shift then f.silver:SetFocus()
    elseif f.nextFocus then f.nextFocus:SetFocus()
    else box:ClearFocus() end
  end)
  f.gold:SetScript("OnTabPressed", function()
    if G.shift and f.previousFocus then f.previousFocus:SetFocus() else f.silver:SetFocus() end
  end)
  return f
end
return function(reload)
  local layout = {}
  for name in pairs(named) do
    local f = _G[name]
    if reload and f.userPlaced and not f.dontSave then
      local point = f.points and f.points[f.point]
      if point then layout[name] = { f.point, point[3], point[4] } end
    end
    _G[name] = nil
  end
  named = {}
  OneButtonGold_Toggle, OneButtonGold_Next, SLASH_ONEBUTTONGOLD1, SLASH_ONEBUTTONGOLD2 = nil, nil, nil, nil
  BINDING_NAME_ONEBUTTONGOLD_TOGGLE, BINDING_NAME_ONEBUTTONGOLD_NEXT = nil, nil
  G.rows, G.menu, G.made = {}, {}, {}
  G.focus, G.gameKey = nil, nil
  CreateFrame = function(_, name, parent, template)
    local f = G.frame()
    f.parent = parent
    f.template = template
    if template == "ButtonFrameTemplate,ClickToDragTemplate" then
      f.CloseButton = G.frame()
      f.CloseButton:SetScript("OnClick", function() f:Hide() end)
      f:SetScript("OnDragStart", function() f.dragging = true end)
      f:SetScript("OnDragStop", function() assert(f.dragging) f.dragging = false finishPlacement(f) end)
    end
    if template == "WowScrollBoxList" then f:SetSize(parent:GetWidth() - 28, parent.h) end
    if template == "WowScrollBox" then
      f.GetDerivedScrollOffset = function() return f.offset end
      f.GetVisibleExtent = function() return parent:GetHeight() - 28 - 66 - 10 end
      f.ScrollToOffset = function(_, offset) f.offset = math.min(math.max(0, f.content:GetHeight() - f:GetVisibleExtent()), offset) end
      f.ScrollToBegin = function() f.offset = 0 end
    end
    if template == "SettingsListSectionHeaderTemplate" then f.Title, f.h = G.frame(), 45 end
    f.Inset, f.TopTileStreaks, f.Text = G.frame(), G.frame(), G.frame()
    if f.CloseButton then
      f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -60)
      f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 26)
    end
    f.Border, f.GoldButton, f.SilverButton, f.CopperButton = G.frame(), G.frame(), G.frame(), G.frame()
    if template == "MoneyInputFrameTemplate" then moneyFrame(f) end
    G.made[#G.made + 1] = f
    if name then _G[name], named[name] = f, true end
    local saved = layout[name]
    if saved then
      f:SetPoint(saved[1], UIParent, "BOTTOMLEFT", saved[2], saved[3])
      f.userPlaced = true
    end
    f.restored = saved or (name == "OneButtonGoldFrame" or name == "OneButtonGoldMinimapButton") and G.restored -- put back by the game after a /reload
    return f
  end
  SquareButton_SetIcon = function(b, name) b.icon = name end
  HONOR_TODAY, HONOR_YESTERDAY, ITEMS, DONE, SETTINGS = "Today", "Yesterday", "Items", "Done", "Settings"
  BASE_MOVEMENT_SPEED, Round = 7, function(n) return n < 0 and math.ceil(n - 0.5) or math.floor(n + 0.5) end
  SECONDS_PER_MIN, SECONDS_PER_HOUR, SECONDS_PER_DAY = 60, 3600, 86400
  FormatShortDate = function(day, month) return month .. "/" .. day end
  GameTime_GetFormattedTime = function(h, m) return ("%02d:%02d"):format(h, m) end
  G.combat, G.keys = false, {} -- keys: what the player's own key does while a spell is offered
  InCombatLockdown = function() return G.combat end
  IsPlayerMoving = function() return not G.still end -- most tests are about the smaller share of a frame
  GetBindingKey = function() return G.key, G.secondKey end
  NOT_BOUND, G.chord, G.taken, G.badKey, G.savedKeys = "Not bound", "", {}, nil, 0 -- chord: like "SHIFT-". taken: actions of other keys
  GetConvertedKeyOrButton = function(k) return k == "MiddleButton" and "BUTTON3" or k end
  IsKeyPressIgnoredForBinding = function(k) return k == "LSHIFT" end
  CreateKeyChordStringUsingMetaKeyState = function(k) return G.chord .. k end
  GetCurrentKeyBoardFocus = function() return G.focus end
  GetBindingAction, GetBindingName = function(k) return G.taken[k] or "" end, function(action) return action end
  GetCurrentBindingSet, SaveBindings = function() return 2 end, function(set) assert(set == 2) G.savedKeys = G.savedKeys + 1 end
  SetBinding = function(k, action)
    assert(not G.combat, "protected in combat")
    if k == G.badKey then return false end
    if k == G.key then G.key, G.secondKey = G.secondKey, nil elseif k == G.secondKey then G.secondKey = nil end
    if action then if G.key then G.secondKey = k else G.key = k end end
    G.fire("UPDATE_BINDINGS")
    return true
  end
  GetBindingText = function(k) return "<" .. k .. ">" end
  G.key, G.secondKey, G.sounds, G.flashes, SOUNDKIT = "F", nil, 0, 0, { READY_CHECK = 1, IG_CHARACTER_INFO_OPEN = 2, IG_CHARACTER_INFO_CLOSE = 3 }
  G.windowSounds = {}
  PlaySound = function(id)
    assert(id, "no sound")
    if id == SOUNDKIT.READY_CHECK then G.sounds = G.sounds + 1
    else G.windowSounds[#G.windowSounds + 1] = id end
  end
  FlashClientIcon = function() G.flashes = G.flashes + 1 end
  ClearOverrideBindings = function() assert(not G.combat, "protected in combat") G.keys = {} end
  SetOverrideBinding = function(_, _, key, action) assert(not G.combat, "protected in combat") G.keys[key] = action end
  G.reach = nil -- the GUID of who the interact key would pick
  G.pings = false -- whether the player has pings on
  SLASH_PING1 = "/ping"
  C_Ping = { IsPingSystemEnabled = function() return true end }
  GetCVarBool = function(name) assert(name == "enablePings") return G.pings end
  UnitGUID = function(unit) if unit == "npc" then return G.npc end assert(unit == "softinteract") return G.reach end
  issecretvalue = function(v) return v == "secret" end
  strsplit = function(by, s) local out = {} for part in s:gmatch("[^%" .. by .. "]+") do out[#out + 1] = part end return unpack(out) end
  SetOverrideBindingClick = function(_, _, key, button) assert(not G.combat, "protected in combat") G.keys[key] = button end
  UIParent, Minimap, MerchantFrame, MailFrame, ProfessionsFrame = G.frame(), G.frame(), G.frame(), G.frame(), G.frame()
  UIParent.right, UIParent.w = 2000, 2000
  G.search, G.list, G.held, G.charges = nil, nil, nil, nil
  ProfessionsFrame.CraftingPage = { RecipeList = { SearchBox = { SetText = function(_, s) G.search = s end, GetText = function() return G.search end } } }
  UISpecialFrames, SlashCmdList, tinsert = {}, {}, table.insert
  ButtonFrameTemplate_HidePortrait = function(f)
    f.portraitHidden = true
    local point, parent, edge, _, y = f.Inset:GetPointByName("TOPLEFT")
    if point then f.Inset:SetPoint(point, parent, edge, 9, y) end
  end
  FrameTemplate_SetButtonBarHeight = function(f, height) f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, height) end
  GameTooltip_Hide = none
  GameTooltip_AddBlankLineToTooltip = function(t) t:AddLine(" ") end
  GameTooltip_SetTitle = function(t, l) t:SetText(l) end
  GameTooltip_AddInstructionLine = function(t, l) t:AddLine(l) end
  GameTooltip_AddDisabledLine, GameTooltip_AddNormalLine, GameTooltip_AddErrorLine = GameTooltip_AddInstructionLine, GameTooltip_AddInstructionLine, GameTooltip_AddInstructionLine
  FormatPercentageRounded = function(part) return ("%d%%"):format(math.floor(part * 100 + 0.5)) end
  CreateSimpleTextureMarkup = function(file, size) return ("|T%s:%d:%d:0:0|t"):format(file, size, size) end
  CreateDataProvider = function(t) return t end
  ScrollBoxConstants = { RetainScrollPosition = true }
  ScrollUtil = {
    InitScrollBoxListWithScrollBar = function(list, _, view) list.view = view end,
    InitScrollBoxWithScrollBar = function(scroll, bar, view)
      scroll.bar, scroll.view = bar, view
      for _, f in ipairs(G.made) do if f.parent == scroll and f.scrollable then scroll.content = f end end
      assert(scroll.content, "no scrollable form")
      scroll:ScrollToBegin()
    end,
  }
  CreateScrollBoxLinearView = function() return { SetPanExtent = function(view, extent) view.pan = extent end } end
  CreateScrollBoxListLinearView = function() return { SetElementExtent = none, SetElementInitializer = function(view, _, f) view.fill = f end,
    SetElementResetter = function(view, f) view.reset = f end } end
  ColorManager = { GetColorDataForItemQuality = function(q) return { color = { WrapTextInColorCode = function(_, t) return q == 3 and "<blue>" .. t or t end } } end }
  IsModifiedClick = function() return G.shift end
  HandleModifiedItemClick = function(link) G.linked = link return true end
  G.shift, G.linked = nil, nil
  SecondsToTime = function(s, noSeconds, _, _, roundUp)
    if not noSeconds then return (roundUp and math.ceil(s) or math.floor(s)) .. "s" end
    return s < 90 and "" or s .. "s"
  end
  NORMAL_FONT_COLOR = { WrapTextInColorCode = function(_, t) return t end }
  GREEN_FONT_COLOR = NORMAL_FONT_COLOR
  HIGHLIGHT_FONT_COLOR = { GetRGB = function() return 1, 1, 1 end }
  local function colour(name) return { WrapTextInColorCode = function(_, t) return "<" .. name .. ">" .. t end } end
  DIFFICULT_DIFFICULTY_COLOR, FAIR_DIFFICULTY_COLOR, EASY_DIFFICULTY_COLOR = colour("orange"), colour("yellow"), colour("green")
  RED_FONT_COLOR = { WrapTextInColorCode = function(_, t) return "<red>" .. t .. "</red>" end }
  GameTooltip = { lines = {}, SetText = function(t, l) t.lines = { l } end, SetOwner = function(t, owner) t.owner = owner end, IsOwned = function(t, owner) return t.owner == owner end, SetItemByID = none, Show = none,
    AddLine = function(t, l) t.lines[#t.lines + 1] = l end, AddDoubleLine = function(t, l, value) t.lines[#t.lines + 1] = l .. " " .. tostring(value) end }
  MoneyFrame_SetType = function(f, kind) f.moneyType = kind end
  CANCEL, SAVE = "Cancel", "Save"
  GENERAL, NONE = "General", "None"
  MoneyInputFrame_GetCopper = function(f) return f.amount or 0 end
  MoneyInputFrame_SetCopper = function(f, c) f.amount = c end
  MoneyInputFrame_ResetMoney = function(f) f.amount = 0 end
  MoneyInputFrame_SetPreviousFocus = function(f, target) f.previousFocus = target end
  MoneyInputFrame_SetNextFocus = function(f, target) f.nextFocus = target end
  MenuUtil = { CreateContextMenu = function(_, f) f(nil, { CreateTitle = none, CreateButton = function(_, t, g) G.menu[t] = g end }) end }
end
