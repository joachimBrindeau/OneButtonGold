-- The amount the player invests in a plan.
local _, ns = ...
local C = ns.Core

function C.Budget() return math.min(ns.char.budget or math.floor(GetMoney() / 2), GetMoney()) end
function C.SetBudget(copper) ns.char.budget = copper end

-- Asks how much to invest, in the game's own money popup, and plans with it.
local function accept(dialog)
  local copper = MoneyInputFrame_GetCopper(dialog.MoneyInputFrame)
  if copper <= 0 then return true end -- stays open
  C.SetBudget(copper)
  C.NewPlan()
end
StaticPopupDialogs.ONEBUTTONGOLD_PLAN = {
  text = "How much do you want to invest?", button1 = "Make a plan", button2 = CANCEL,
  hasMoneyInputFrame = 1, timeout = 0, hideOnEscape = 1,
  OnShow = function(dialog) MoneyInputFrame_SetCopper(dialog.MoneyInputFrame, C.Budget()) end,
  OnHide = function(dialog) MoneyInputFrame_ResetMoney(dialog.MoneyInputFrame) end,
  OnAccept = accept,
  EditBoxOnEnterPressed = function(box)
    local dialog = box:GetParent():GetParent()
    if not accept(dialog) then dialog:Hide() end
  end,
}
function C.AskPlan()
  if C.Outdated() then return ns.Say("Prices are too old for a new plan. Go to the Auction House first.") end
  StaticPopup_Show("ONEBUTTONGOLD_PLAN")
end
