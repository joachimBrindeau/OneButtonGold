-- The settings, in the game's own popup. Nothing changes before they are saved.
local _, ns = ...

local COLUMN, HEIGHT = 210, 30 -- where the controls begin, and how high a row is
local options -- the rows of the popup
local key -- the key on its button, false for none

-- One setting: its name at the left, its control in the column. inset: how far the art of the control sticks out at its left.
local function row(place, text, control, inset)
  local y = (0.5 - place) * HEIGHT
  local label = options:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  label:SetPoint("LEFT", options, "TOPLEFT", 0, y)
  label:SetText(text)
  control:SetPoint("LEFT", options, "TOPLEFT", COLUMN + (inset or 0), y)
  return control, label
end

---------------------------------------------------------------- the key

-- Blizzard's own listener belongs to its options, which break when an addon uses it. The same button and rules, though.
local press
local function drawKey(listening)
  options.key:SetSelected(listening or false)
  options.key:SetText(listening and "Press a key" or key and GetBindingText(key) or NOT_BOUND)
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

---------------------------------------------------------------- the popup

local function save()
  local copper = MoneyInputFrame_GetCopper(options.limit)
  ns.Core.SetLimit(copper > 0 and copper or nil)
  if options.loss:IsShown() then ns.char.loss = MoneyInputFrame_GetCopper(options.loss) end
  ns.db.hideMinimap = not options.minimap:GetChecked() or nil
  ns.db.keepUndercut = not options.cancel:GetChecked() or nil
  saveKey()
end
local function accept()
  save()
  ns.Core.Replan()
end
StaticPopupDialogs.ONEBUTTONGOLD_SETTINGS = {
  text = "One Button Gold", button1 = SAVE, button2 = CANCEL, button3 = "Refresh plan", timeout = 0, hideOnEscape = 1,
  OnAccept = accept,
  OnAlt = function() -- the third button. The new plan follows what was just filled in
    save()
    ns.Core.RefreshPlan()
  end,
}

local function moneyInput(name) -- its boxes need a name
  local input = CreateFrame("Frame", name, options, "MoneyInputFrameTemplate")
  for _, box in ipairs({ input.gold, input.silver, input.copper }) do
    box:SetScript("OnEnterPressed", function()
      accept()
      StaticPopup_Hide("ONEBUTTONGOLD_SETTINGS")
    end)
  end
  return input
end

local function checkbox(place, text)
  local box = row(place, text, CreateFrame("CheckButton", nil, options, "MinimalCheckboxTemplate"))
  box:SetHitRectInsets(-COLUMN, 0, 0, 0) -- its name can be clicked too
  return box
end

local function create()
  options = CreateFrame("Frame", nil, UIParent)
  options:SetScript("OnHide", function() drawKey() end) -- no longer waits for a key
  options.key = row(1, "Key for the next step", CreateFrame("Button", nil, options, "KeyBindingFrameBindingButtonTemplate"))
  options.key:SetSize(160, 22) -- as in the game's options
  options.key:SetScript("OnClick", clickKey)
  ns.UI.Explain(options.key, "Key for the next step", "Click, then press a key\nRight-click for no key")
  options.minimap = checkbox(2, "Minimap button")
  options.cancel = checkbox(3, "Cancel undercut auctions")
  options.limit = row(4, "Most gold at work, empty for auto", moneyInput("OneButtonGoldLimit"), 5)
  options.loss, options.lossLabel = row(5, "Most to lose for a skill point", moneyInput("OneButtonGoldLoss"), 5)
  MoneyInputFrame_SetPreviousFocus(options.loss, options.limit.copper)
end

-- What a skill point may cost only for a profile that pays for skill.
function ns.UI.AskSettings()
  if not options then create() end
  local loses = ns.Core.PaysForSkill()
  options:SetSize(400, (loses and 5 or 4) * HEIGHT + 8)
  options.loss:SetShown(loses)
  options.lossLabel:SetShown(loses)
  MoneyInputFrame_SetNextFocus(options.limit, loses and options.loss.gold or nil)
  for input, copper in pairs({ [options.limit] = ns.char.limit or 0, [options.loss] = ns.char.loss or 0 }) do
    MoneyInputFrame_ResetMoney(input)
    MoneyInputFrame_SetCopper(input, copper)
  end
  options.minimap:SetChecked(not ns.db.hideMinimap)
  options.cancel:SetChecked(not ns.db.keepUndercut)
  key = GetBindingKey(ns.UI.NEXT_BINDING) or false
  drawKey()
  StaticPopup_Show("ONEBUTTONGOLD_SETTINGS", nil, nil, nil, options)
end
