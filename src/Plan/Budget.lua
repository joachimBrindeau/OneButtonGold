-- How much a plan may spend.
local _, ns = ...
local C = ns.Core

-- Half of the gold we carry, so profits are invested again. With a limit: what gold at work leaves of it.
function C.Budget()
  local money, limit = GetMoney(), ns.char.limit
  return limit and math.max(0, math.min(limit - ns.AtWork(), money)) or math.floor(money / 2)
end
-- The most gold at work, nil for no limit.
function C.SetLimit(copper) ns.char.limit = copper end

local function tooOld()
  if C.Outdated() then ns.Say("Prices are too old for a new plan. Go to the Auction House first.") return true end
end
local function canReset() return #ns.Lines() > 0 end

-- What the popup shows above the limit: the mode and the accepted loss, saved only when a plan is made with them.
local LOSS = 100 -- proposed until the player answers
local chosen, options
local function choices()
  chosen = C.Mode().key
  if not options then
    options = CreateFrame("Frame", nil, UIParent)
    options:SetSize(290, 100)
    local dropdown = CreateFrame("DropdownButton", nil, options, "WowStyle1DropdownTemplate")
    dropdown:SetWidth(280)
    dropdown:SetPoint("TOP")
    dropdown:SetupMenu(function(_, menu)
      for _, m in ipairs(C.MODES) do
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
  MoneyInputFrame_SetCopper(options.loss, ns.char.loss or LOSS)
  return options
end

-- Asks for a mode, a loss and a limit, in the game's own money popup, and plans with them. The current plan can be dropped there too.
local function accept(dialog)
  if tooOld() then return true end -- stays open
  local copper = MoneyInputFrame_GetCopper(dialog.MoneyInputFrame)
  C.SetLimit(copper > 0 and copper or nil)
  ns.char.loss = MoneyInputFrame_GetCopper(options.loss)
  C.SetMode(chosen)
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
