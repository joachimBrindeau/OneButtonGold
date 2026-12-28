-- How much a plan may spend.
local _, ns = ...
local C = ns.Core

local LIMIT = "Most gold at work, empty for no limit"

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

-- What the popup shows between its text and its own input, for a profile that may lose gold for skill.
local options
local function lossInput()
  if not options then
    options = CreateFrame("Frame", nil, UIParent)
    options:SetSize(290, 48)
    options.loss = CreateFrame("Frame", "OneButtonGoldLoss", options, "MoneyInputFrameTemplate") -- its boxes need a name
    options.loss:SetPoint("TOP")
    options.limit = options:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    options.limit:SetPoint("TOP", 0, -30)
    options.limit:SetText(LIMIT)
  end
  MoneyInputFrame_SetCopper(options.loss, ns.char.loss or 0)
  return options
end

-- Asks for the settings that the profile uses, in the game's own money popup. The plan follows them.
local function accept(dialog)
  local copper = MoneyInputFrame_GetCopper(dialog.MoneyInputFrame)
  C.SetLimit(copper > 0 and copper or nil)
  if dialog.insertedFrame then ns.char.loss = MoneyInputFrame_GetCopper(options.loss) end
  C.Replan()
end
StaticPopupDialogs.ONEBUTTONGOLD_SETTINGS = {
  text = "%s", button1 = SAVE, button2 = CANCEL,
  hasMoneyInputFrame = 1, timeout = 0, hideOnEscape = 1,
  OnShow = function(dialog) MoneyInputFrame_SetCopper(dialog.MoneyInputFrame, ns.char.limit or 0) end,
  OnHide = function(dialog) MoneyInputFrame_ResetMoney(dialog.MoneyInputFrame) end,
  OnAccept = accept,
  EditBoxOnEnterPressed = function(box)
    local dialog = box:GetParent():GetParent()
    accept(dialog)
    dialog:Hide()
  end,
}
function C.AskSettings()
  local loses = C.Profile().point > 0
  StaticPopup_Show("ONEBUTTONGOLD_SETTINGS", loses and "Most to lose for a skill point" or LIMIT, nil, nil, loses and lossInput() or nil)
end
