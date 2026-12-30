-- Manages the main window.
local _, ns = ...

local NAME, ICON = "One Button Gold", "Interface\\AddOns\\OneButtonGold\\Icon"

function ns.UI.Refresh()
  if ns.UI.minimap then ns.UI.minimap:SetShown(not ns.db.hideMinimap) end
  if not ns.UI.frame or not ns.UI.frame:IsShown() then -- the arrow still leads from place to place
    if ns.UI.frame and ns.char.marked and not ns.at.ah then ns.Core.Guide(ns.Core.NextStep()) end
    return
  end
  local menu, profile = ns.UI.frame.profile, ns.Core.Profile().key
  if menu.profile ~= profile then
    menu.profile = profile
    menu:SignalUpdate()
  end
  if ns.Core.Continue() then return end -- draws again
  local step = ns.UI.ShowStep()
  ns.UI.TimeWork() -- the lists hold up the button too
  local locked = ns.Core.Setup()
  ns.UI.ShowRows(ns.UI.frame, locked and ns.UI.SetupRows(locked) or ns.UI.PlanRows(step.phase), "Nothing to do yet")
  local rate, left = ns.Time.PerHour(ns.char.plan)
  ns.UI.ShowGoldBar(rate, left)
  local done, all = ns.Core.Progress()
  ns.UI.frame:SetTitle(NAME .. (all > 0 and (": %d of %d done"):format(done, all) or ""))
  ns.UI.DrawLog(rate, left)
  ns.UI.TimeStep()
end

-- Once per account: what the addons that are missing would add.
local function tellAddons()
  if ns.db.told then return end
  ns.db.told = true
  local missing = {}
  local database, lists = ns.HasQuestie()
  if not (database and lists) then missing[1] = "Questie: the way to vendors, mailboxes and auctioneers, and recipes worth learning" end
  if not ns.HasTomTom() then missing[#missing + 1] = "TomTom: its arrow leads to the next stop" end
  if not ns.HasTradeSkillMaster() then missing[#missing + 1] = "TradeSkillMaster with its app: how well goods sell in your region" end
  if #missing > 0 then ns.Say("Optional addons do more here. " .. table.concat(missing, ". ") .. ".") end
end

-- The addon's coin on the edge of the minimap. The game moves it and remembers where, as it does for the window.
local function createMinimapButton()
  local button = CreateFrame("Button", "OneButtonGoldMinimapButton", Minimap, "ClickToDragTemplate")
  button:SetSize(24, 24)
  button:SetFrameStrata("MEDIUM") -- above the frame of the minimap
  button:SetClampedToScreen(true)
  button:SetNormalTexture(ICON)
  button:SetHighlightTexture(ICON, "ADD")
  local round = button:CreateMaskTexture() -- as Blizzard's own round buttons
  round:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  round:SetAllPoints(button)
  button:GetNormalTexture():AddMaskTexture(round)
  button:GetHighlightTexture():AddMaskTexture(round)
  ns.UI.Explain(button, NAME, "Click to open or close\nDrag to move this button")
  button:SetScript("OnClick", OneButtonGold_Toggle)
  button:SetShown(not ns.db.hideMinimap)
  ns.UI.minimap = button
  if button:GetNumPoints() == 0 then button:SetPoint("CENTER", -99, 36) end -- at the left, clear of Blizzard's own buttons
end

function ns.UI.Create()
  ns.UI.frame = ns.UI.NewWindow("OneButtonGoldFrame", NAME, UIParent, "ButtonFrameTemplate,ClickToDragTemplate", "size")
  ns.UI.frame:SetFrameStrata("HIGH")
  ns.UI.frame:SetClampedToScreen(true)
  ns.UI.frame.Inset:SetPoint("BOTTOMRIGHT", -6, 66)
  tinsert(UISpecialFrames, "OneButtonGoldFrame") -- Escape closes it
  ns.UI.frame.amount = ns.UI.IconButton(ns.UI.frame, -33, nil, function() ns.UI.AskSettings() end, "Settings",
    "Click for general settings, profile settings, or to refresh the plan", function()
    local plan = ns.char.plan or {}
    return plan.budget and "You invest up to " .. ns.Money(plan.budget) .. "."
  end)
  ns.UI.frame.amount:SetNormalAtlas(ns.UI.GEAR_ATLAS)
  ns.UI.frame.amount:SetHighlightAtlas(ns.UI.GEAR_ATLAS, "ADD")
  ns.UI.frame.log = ns.UI.IconButton(ns.UI.frame, -14, "Interface\\Buttons\\UI-GuildButton-PublicNote-Up", function() ns.UI.log:SetShown(not ns.UI.log:IsShown()) end,
    "Log", "Click to see what you earned, and what was bought, made, posted and sold")
  ns.UI.CreateStepButton(ns.UI.frame)
  ns.UI.CreateGoldBar(ns.UI.frame)
  ns.UI.frame.profile = ns.UI.ProfileMenu(ns.UI.frame, 110, function() return ns.Core.Profile().key end, ns.Core.SetProfile)
  ns.UI.frame.profile:SetPoint("TOPLEFT", 14, -28)
  ns.UI.CreateHover()
  ns.UI.CreateLog(ns.UI.frame)
  ns.UI.frame:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN) ns.UI.Refresh() ns.Core.Fresh() tellAddons() end)
  ns.UI.frame:SetScript("OnHide", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) ns.UI.log:Hide() ns.UI.DropClick() ns.UI.OfferSpell() ns.UI.LeaveRow() end)
  -- After a /reload the game may have put it back where it was, and then refuses a second place.
  -- Last, so that a refusal can never leave an empty window.
  if ns.UI.frame:GetNumPoints() == 0 then ns.UI.frame:SetPoint("RIGHT", -100, 0) end -- Blizzard's open at the left
  createMinimapButton()
end

ns.On("PLAYER_LOGIN", ns.UI.Create)

local function somethingToDo()
  local step = ns.Core.NextStep()
  -- Offer the next plan at the Auction House if done or empty, or open where there is work, including price checks.
  -- Something to learn here needs no plan.
  return ns.at.ah and ns.char.plan and step.phase == "plan" or (#ns.Lines() > 0 or step.phase == "learn") and step.here and (step.run or ns.at.ah)
end

-- One of Blizzard's windows opened. Ours opens by itself only when a plan has something to do there, and never moves:
-- it stays where the player left it, which the game remembers.
function ns.UI.Dock(host)
  if host and not ns.UI.frame:IsShown() and somethingToDo() then ns.UI.frame:Show() end
  ns.UI.Refresh()
end

function OneButtonGold_Toggle() ns.UI.frame:SetShown(not ns.UI.frame:IsShown()) end
function OneButtonGold_Next()
  if ns.UI.frame:IsShown() then ns.UI.RunStep() else ns.UI.frame:Show() end
end

BINDING_NAME_ONEBUTTONGOLD_TOGGLE = "One Button Gold: open or close"
BINDING_NAME_ONEBUTTONGOLD_NEXT = "One Button Gold: do the next step"
SLASH_ONEBUTTONGOLD1, SLASH_ONEBUTTONGOLD2 = "/gold", "/onebuttongold"
SlashCmdList.ONEBUTTONGOLD = function(text) if text == "times" then ns.UI.SayTimes() else OneButtonGold_Toggle() end end
