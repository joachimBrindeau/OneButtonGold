-- Manages the main window.
local _, ns = ...

-- The gold bar at the bottom: the box of the bags, with our own amounts in it.
local function createGold(frame)
  local bar = CreateFrame("Frame", nil, frame, "ContainerMoneyFrameTemplate")
  MoneyFrame_SetType(bar, "STATIC") -- or it would show the player's gold
  for _, coin in ipairs({ bar.GoldButton, bar.SilverButton, bar.CopperButton }) do coin:Hide() end
  bar:SetPoint("BOTTOMLEFT", 20, 8)
  bar:SetPoint("BOTTOMRIGHT", -22, 8) -- leaves room for the grip
  bar.rate = ns.UI.Text(bar.Border, "NumberFontNormal", "LEFT", 8, 0) -- on the border, or it would cover them
  bar.earned = ns.UI.Text(bar.Border, "NumberFontNormal", "RIGHT", -8, 0)
  bar:EnableMouse(true)
  bar:SetScript("OnEnter", ns.UI.GoldTooltip)
  bar:SetScript("OnLeave", GameTooltip_Hide)
  frame.gold = bar
end

local function showGold()
  local bar, rate = ns.UI.frame.gold, ns.UI.PerHour(ns.char.plan)
  bar.rate:SetText(rate and ns.Signed(rate, ns.Rounded) .. " per hour" or "")
  bar.earned:SetText("Earned " .. ns.Signed(ns.Mail.Earned() or 0, ns.Rounded))
end

function ns.UI.Refresh()
  if not ns.UI.frame or not ns.UI.frame:IsShown() then -- the arrow still leads from place to place
    if ns.UI.frame and ns.char.marked and not ns.at.ah then ns.Core.Guide(ns.Core.NextStep()) end
    return
  end
  local step = ns.UI.ShowStep()
  local locked = ns.Core.Setup()
  ns.UI.ShowRows(ns.UI.frame, locked and ns.UI.SetupRows(locked) or ns.UI.PlanRows(step.phase), "Nothing to do yet")
  showGold()
  ns.UI.frame.amount:SetShown(not locked)
  ns.UI.DrawLog()
end

-- Once per account: what the addons that are missing would add.
local function tellAddons()
  if ns.db.told then return end
  ns.db.told = true
  local missing = {}
  if not (QuestieLoader and GetLibQuestieDB) then missing[1] = "Questie: the way to vendors, mailboxes and auctioneers, and recipes worth learning" end
  if not TomTom then missing[#missing + 1] = "TomTom: its arrow leads to the next stop" end
  if not TSM_API then missing[#missing + 1] = "TradeSkillMaster with its app: how well goods sell in your region" end
  if #missing > 0 then ns.Say("Optional addons do more here. " .. table.concat(missing, ". ") .. ".") end
end

function ns.UI.Create()
  ns.UI.frame = ns.UI.NewWindow("OneButtonGoldFrame", "One Button Gold", UIParent, "ButtonFrameTemplate,ClickToDragTemplate", "size")
  ns.UI.frame:SetFrameStrata("HIGH")
  ns.UI.frame:SetClampedToScreen(true)
  ns.UI.frame.Inset:SetPoint("BOTTOMRIGHT", -6, 66)
  tinsert(UISpecialFrames, "OneButtonGoldFrame") -- Escape closes it
  ns.UI.frame.amount = ns.UI.IconButton(ns.UI.frame, -33, nil, ns.Core.AskPlan, "Your plan", "Click for a new plan, a mode, a limit, or to reset the plan", function()
    local plan = ns.char.plan or {}
    return (plan.budget and "You invest up to " .. ns.Money(plan.budget) .. ". " or "")
      .. ns.Core.Mode().label .. ". "
      .. "It spends less when more goods would be hard to sell. Your own sales raise that limit. "
      .. "Products that earn little for their time are left out. Time is what is left to buy, collect, craft and post, with the way there."
  end)
  ns.UI.frame.amount:SetNormalAtlas(ns.UI.GEAR_ATLAS)
  ns.UI.frame.amount:SetHighlightAtlas(ns.UI.GEAR_ATLAS, "ADD")
  ns.UI.frame.log = ns.UI.IconButton(ns.UI.frame, -14, "Interface\\Buttons\\UI-GuildButton-PublicNote-Up", function() ns.UI.log:SetShown(not ns.UI.log:IsShown()) end,
    "Log", "Click to see what you earned, and what was bought, made, posted and sold")
  ns.UI.CreateStepButton(ns.UI.frame)
  createGold(ns.UI.frame)
  ns.UI.CreateHover()
  ns.UI.CreateLog(ns.UI.frame)
  ns.UI.frame:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN) ns.UI.Refresh() ns.Core.Fresh() tellAddons() end)
  ns.UI.frame:SetScript("OnHide", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) ns.UI.log:Hide() ns.UI.OfferSpell() ns.UI.LeaveRow() end)
  -- After a /reload the game may have put it back where it was, and then refuses a second place.
  -- Last, so that a refusal can never leave an empty window.
  if ns.UI.frame:GetNumPoints() == 0 then ns.UI.frame:SetPoint("RIGHT", -100, 0) end -- Blizzard's open at the left
end

ns.On("PLAYER_LOGIN", ns.UI.Create)

local function somethingToDo()
  local step = ns.Core.NextStep()
  -- Offer the next plan at the Auction House if done or empty, or open where there is work, including price checks.
  return ns.at.ah and ns.char.plan and step.phase == "plan" or #ns.Lines() > 0 and step.here and (step.run or ns.at.ah)
end

-- One of Blizzard's windows opened. Ours opens by itself only when a plan has something to do there, and never moves:
-- it stays where the player left it, which the game remembers.
function ns.UI.Dock(host)
  if host and not ns.UI.frame:IsShown() and somethingToDo() then ns.UI.frame:Show() end
  ns.UI.Refresh()
end

function OneButtonGold_Toggle() ns.UI.frame:SetShown(not ns.UI.frame:IsShown()) end
function OneButtonGold_Next()
  if ns.UI.frame:IsShown() then ns.Core.Run() else ns.UI.frame:Show() end
end

BINDING_NAME_ONEBUTTONGOLD_TOGGLE = "One Button Gold: open or close"
BINDING_NAME_ONEBUTTONGOLD_NEXT = "One Button Gold: do the next step"
SLASH_ONEBUTTONGOLD1, SLASH_ONEBUTTONGOLD2 = "/gold", "/onebuttongold"
SlashCmdList.ONEBUTTONGOLD = OneButtonGold_Toggle
