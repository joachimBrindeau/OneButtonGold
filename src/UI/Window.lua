-- Manages the main window.
local _, ns = ...

local NAME, ICON = "One Button Gold", "Interface\\AddOns\\OneButtonGold\\Icon"

-- The profile, at the top left. Each one tells what it does in its tooltip, and the closed menu tells it of the current one.
local function createProfiles(frame)
  local function about(p)
    return function(tooltip)
      local shown = p or ns.Core.Profile()
      GameTooltip_SetTitle(tooltip, shown.label)
      GameTooltip_AddNormalLine(tooltip, shown.about)
    end
  end
  frame.profile = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
  frame.profile:SetWidth(110)
  frame.profile:SetPoint("TOPLEFT", 14, -28)
  frame.profile:SetTooltip(about())
  frame.profile:SetupMenu(function(_, menu)
    for _, p in ipairs(ns.Planner.PROFILES) do
      menu:CreateRadio(p.label, function(key) return ns.Core.Profile().key == key end, ns.Core.SetProfile, p.key):SetTooltip(about(p))
    end
  end)
end

-- A menu of professions beside the profile. now: returns the chosen one. about: its tooltip. all: the name of the choice for
-- every profession, if there is one. Each profile that asks for a profession has its own, as a menu reads its label when it shows.
local function professionMenu(frame, now, choose, about, all)
  local menu = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
  menu:SetWidth(130)
  menu:SetPoint("TOPLEFT", 130, -28)
  menu:SetTooltip(function(tooltip)
    local profession = now()
    if not (profession or all) then return end
    GameTooltip_SetTitle(tooltip, profession and profession.name or all)
    GameTooltip_AddNormalLine(tooltip, profession and about or "Every profession counts.")
  end)
  local function chosen(id) local profession = now() return (profession and profession.id) == id end
  menu:SetupMenu(function(_, root)
    if all then root:CreateRadio(all, chosen, choose) end
    for _, p in ipairs(ns.Sources.Professions()) do root:CreateRadio(p.name, chosen, choose, p.id) end
  end)
  return menu
end

function ns.UI.Refresh()
  if ns.UI.minimap then ns.UI.minimap:SetShown(not ns.db.hideMinimap) end
  if not ns.UI.frame or not ns.UI.frame:IsShown() then -- the arrow still leads from place to place
    if ns.UI.frame and ns.char.marked and not ns.at.ah then ns.Core.Guide(ns.Core.NextStep()) end
    return
  end
  -- Before a new plan can end this here, or both menus would show until it is made.
  ns.UI.frame.collect:SetShown(ns.Core.Collecting() ~= nil)
  ns.UI.frame.level:SetShown(ns.Core.PaysForSkill())
  if ns.Core.Continue() then return end -- draws again
  local step = ns.UI.ShowStep()
  local locked = ns.Core.Setup()
  ns.UI.ShowRows(ns.UI.frame, locked and ns.UI.SetupRows(locked) or ns.UI.PlanRows(step.phase), "Nothing to do yet")
  local rate, left = ns.Time.PerHour(ns.char.plan)
  ns.UI.ShowGoldBar(rate, left)
  local done, all = ns.Core.Progress()
  ns.UI.frame:SetTitle(NAME .. (all > 0 and (": %d of %d done"):format(done, all) or ""))
  ns.UI.frame.amount:SetShown(not locked)
  ns.UI.DrawLog(rate, left)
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
  ns.UI.frame.amount = ns.UI.IconButton(ns.UI.frame, -33, nil, function() ns.UI.AskSettings() end, "Settings", function()
    return "Click to limit the gold at work" .. (ns.Core.PaysForSkill() and " and what a skill point may cost" or "")
      .. ", to set a key for the next step, to show or hide the minimap button, to turn cancelling on or off, or to refresh the plan"
  end, function()
    local plan = ns.char.plan or {}
    return plan.budget and "You invest up to " .. ns.Money(plan.budget) .. "."
  end)
  ns.UI.frame.amount:SetNormalAtlas(ns.UI.GEAR_ATLAS)
  ns.UI.frame.amount:SetHighlightAtlas(ns.UI.GEAR_ATLAS, "ADD")
  ns.UI.frame.log = ns.UI.IconButton(ns.UI.frame, -14, "Interface\\Buttons\\UI-GuildButton-PublicNote-Up", function() ns.UI.log:SetShown(not ns.UI.log:IsShown()) end,
    "Log", "Click to see what you earned, and what was bought, made, posted and sold")
  ns.UI.CreateStepButton(ns.UI.frame)
  ns.UI.CreateGoldBar(ns.UI.frame)
  ns.UI.frame.collect = professionMenu(ns.UI.frame, ns.Core.Collecting, ns.Core.SetCollecting,
    "The route leads to every recipe of this profession that you do not know.")
  ns.UI.frame.level = professionMenu(ns.UI.frame, ns.Core.Leveling, ns.Core.SetLeveling, "The profession to level. Only its skill counts for the plan.", "Everything")
  createProfiles(ns.UI.frame)
  ns.UI.CreateHover()
  ns.UI.CreateLog(ns.UI.frame)
  ns.UI.frame:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN) ns.UI.Refresh() ns.Core.Fresh() tellAddons() end)
  ns.UI.frame:SetScript("OnHide", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) ns.UI.log:Hide() ns.UI.OfferSpell() ns.UI.LeaveRow() end)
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
SlashCmdList.ONEBUTTONGOLD = OneButtonGold_Toggle
