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

local function tooOld()
  if C.Outdated() then ns.Say("Prices are too old for a new plan. Go to the Auction House first.") return true end
end
local function canReset() return #ns.Lines() > 0 end

-- What the popup shows above the limit: the profile and the accepted loss, saved only when a plan is made with them.
local chosen, options
local function choices()
  chosen = C.Profile().key
  if not options then
    options = CreateFrame("Frame", nil, UIParent)
    options:SetSize(290, 100)
    local dropdown = CreateFrame("DropdownButton", nil, options, "WowStyle1DropdownTemplate")
    dropdown:SetWidth(280)
    dropdown:SetPoint("TOP")
    dropdown:SetupMenu(function(_, menu)
      for _, m in ipairs(ns.Planner.PROFILES) do
        menu:CreateRadio(m.label, function(key) return chosen == key end, function(key) chosen = key end, m.key)
      end
    end)
    local function label(text, y)
      local line = options:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      line:SetPoint("TOP", 0, y)
      line:SetText(text)
    end
    label("Leveler: most to lose for a skill point", -34)
    options.loss = CreateFrame("Frame", "OneButtonGoldLoss", options, "MoneyInputFrameTemplate") -- its boxes need a name
    options.loss:SetPoint("TOP", 0, -52)
    label("Most gold at work, empty for no limit", -82) -- the popup's own input follows
  end
  MoneyInputFrame_SetCopper(options.loss, ns.char.loss or C.Profile().loss)
  return options
end

-- Asks for a profile, a loss and a limit, in the game's own money popup, and plans with them. The current plan can be dropped there too.
local function accept(dialog)
  if tooOld() then return true end -- stays open
  local copper = MoneyInputFrame_GetCopper(dialog.MoneyInputFrame)
  C.SetLimit(copper > 0 and copper or nil)
  ns.char.loss = MoneyInputFrame_GetCopper(options.loss)
  C.SetProfile(chosen)
  C.NewPlan()
end
StaticPopupDialogs.ONEBUTTONGOLD_PLAN = {
  text = "Profits are invested again. How do you want to make gold?",
  button1 = "Make a plan", button2 = CANCEL, button3 = "Reset the plan",
  hasMoneyInputFrame = 1, timeout = 0, hideOnEscape = 1,
  DisplayButton3 = canReset,
  OnShow = function(dialog) MoneyInputFrame_SetCopper(dialog.MoneyInputFrame, ns.char.limit or 0) end,
  OnHide = function(dialog) MoneyInputFrame_ResetMoney(dialog.MoneyInputFrame) end,
  OnAccept = accept,
  OnAlt = function() C.AskReset() end, -- the third button
  EditBoxOnEnterPressed = function(box)
    local dialog = box:GetParent():GetParent()
    if not accept(dialog) then dialog:Hide() end
  end,
}
function C.AskPlan()
  if not canReset() and tooOld() then return end -- a plan can be dropped at any time
  StaticPopup_Show("ONEBUTTONGOLD_PLAN", nil, nil, nil, choices())
end
