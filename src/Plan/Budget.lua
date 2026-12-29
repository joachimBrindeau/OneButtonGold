-- How much a plan may spend.
local _, ns = ...
local C = ns.Core

-- A part of the gold we carry, so profits are invested again. With a limit: what gold at work leaves of it.
function C.Budget()
  local money, room = C.Spendable()
  return room and math.min(room, money) or math.floor(money * C.Profile().gold)
end
-- Gold in the purse, and room under the explicit ceiling, if set. The profile's share sizes a new plan only.
function C.Spendable()
  local limit = ns.char.limit
  return GetMoney(), limit and math.max(0, limit - ns.AtWork())
end
function C.CapStep(phase)
  local step = ns.Step(phase, "No room under your gold-at-work limit", nil, "Come back when goods have sold, or change the limit in the gear above")
  step.capped = true
  return step
end
-- The most gold at work, nil for no limit.
function C.SetLimit(copper) ns.char.limit = copper end

-- What the popup shows between its title and its own input, which is for the limit.
local options
local function createOptions()
  options = CreateFrame("Frame", nil, UIParent)
  local function label(text, ...)
    local s = options:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    s:SetPoint(...)
    s:SetText(text)
    return s
  end
  options.minimap = CreateFrame("CheckButton", nil, options, "CheckboxWithLabelTemplate")
  options.minimap:SetPoint("TOP", -75, 0)
  options.minimap:SetHitRectInsets(0, -150, 0, 0) -- its text can be clicked too
  options.minimap.Text:SetText("Show the minimap button")
  options.ask = label("Most to lose for a skill point", "TOP", 0, -36)
  options.loss = CreateFrame("Frame", "OneButtonGoldLoss", options, "MoneyInputFrameTemplate") -- its boxes need a name
  options.loss:SetPoint("TOP", 0, -54)
  label("Most gold at work, empty for no limit", "BOTTOM", 0, 4)
end

-- Asks for the settings, in the game's own money popup. What a skill point may cost only for a profile that pays for skill.
local function save(dialog)
  local copper = MoneyInputFrame_GetCopper(dialog.MoneyInputFrame)
  C.SetLimit(copper > 0 and copper or nil)
  if options.loss:IsShown() then ns.char.loss = MoneyInputFrame_GetCopper(options.loss) end
  ns.db.hideMinimap = not options.minimap:GetChecked() or nil
end
local function accept(dialog)
  save(dialog)
  C.Replan()
end
StaticPopupDialogs.ONEBUTTONGOLD_SETTINGS = {
  text = "One Button Gold", button1 = SAVE, button2 = CANCEL, button3 = "Refresh plan",
  hasMoneyInputFrame = 1, timeout = 0, hideOnEscape = 1,
  OnShow = function(dialog)
    local limit = dialog.MoneyInputFrame
    MoneyInputFrame_SetCopper(limit, ns.char.limit or 0)
    if options.loss:IsShown() then
      MoneyInputFrame_SetNextFocus(options.loss, limit.gold)
      MoneyInputFrame_SetPreviousFocus(limit, options.loss.copper)
    end
  end,
  OnHide = function(dialog)
    MoneyInputFrame_SetNextFocus(options.loss, nil)
    MoneyInputFrame_SetPreviousFocus(dialog.MoneyInputFrame, nil)
    MoneyInputFrame_ResetMoney(dialog.MoneyInputFrame)
  end,
  OnAccept = accept,
  OnAlt = function(dialog) -- the third button. The new plan follows what was just filled in
    save(dialog)
    C.RefreshPlan()
  end,
  EditBoxOnEnterPressed = function(box)
    local dialog = box:GetParent():GetParent()
    accept(dialog)
    dialog:Hide()
  end,
}
function C.AskSettings()
  if not options then createOptions() end
  local loses = C.PaysForSkill()
  options:SetSize(290, loses and 100 or 54)
  options.ask:SetShown(loses)
  options.loss:SetShown(loses)
  MoneyInputFrame_SetCopper(options.loss, ns.char.loss or 0)
  options.minimap:SetChecked(not ns.db.hideMinimap)
  StaticPopup_Show("ONEBUTTONGOLD_SETTINGS", nil, nil, nil, options)
end
