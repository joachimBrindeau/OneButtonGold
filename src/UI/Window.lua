-- Manages the main window.
local addon, ns = ...

local NAME, ICON = "One Button Gold", C_AddOns.GetAddOnMetadata(addon, "IconTexture")

-- The profile, and beside it the profession when the profile has one. Made again when a choice or the professions changed.
local function showMenus()
  local frame, core = ns.UI.frame, ns.Core
  frame.level:SetShown(core.PaysForSkill())
  frame.collect:SetShown(core.Collects())
  local now = { core.Profile().key, tostring(ns.char.level), tostring(ns.char.collect) }
  for _, p in ipairs(ns.Sources.Professions()) do now[#now + 1] = p.name end
  now = table.concat(now, " ")
  if frame.choices == now then return end
  frame.choices = now
  for _, menu in ipairs({ frame.profile, frame.level, frame.collect }) do menu:GenerateMenu() end
end

-- The button first, then the lists. drawn: the button is up to date.
function ns.UI.Refresh(drawn)
  if ns.UI.minimap then ns.UI.minimap:SetShown(not ns.db.hideMinimap) end
  if not ns.UI.frame or not ns.UI.frame:IsShown() then -- the arrow still leads from place to place
    if ns.UI.frame and ns.char.marked and not ns.at.ah then ns.Core.Guide(ns.Core.NextStep()) end
    return
  end
  showMenus()
  if ns.Core.Continue() then drawn = false end -- a new plan began
  ns.UI.frame.refresh:SetEnabled(not ns.Core.Planning()) -- another click would start it over
  local step = drawn and ns.UI.ShownStep() or ns.UI.ShowStep()
  ns.UI.TimeWork() -- the lists hold up the button too
  local locked = ns.Core.Setup()
  ns.UI.ShowRows(ns.UI.frame, locked and ns.UI.SetupRows(locked) or ns.UI.PlanRows(step.phase))
  local rate, left = ns.Time.PerHour(ns.char.plan)
  ns.UI.ShowGoldBar(rate, left)
  local done, all = ns.Core.Progress()
  ns.UI.frame:SetTitle(NAME .. (all > 0 and ": " .. ns.Of(done, all) .. " done" or ""))
  ns.UI.DrawLog(rate, left)
  ns.UI.TimeStep()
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
  ns.UI.frame = ns.UI.NewWindow("OneButtonGoldFrame", NAME, "size", { list = true })
  ns.UI.frame.amount = ns.UI.IconButton(ns.UI.frame, -33, nil, ns.UI.ToggleSettings, SETTINGS,
    "Click for settings", function()
    local plan = ns.char.plan or {}
    return plan.budget and "Your plan could spend up to " .. ns.Money(plan.budget) .. "."
  end)
  ns.UI.frame.amount:SetNormalAtlas(ns.UI.GEAR_ATLAS)
  ns.UI.frame.amount:SetHighlightAtlas(ns.UI.GEAR_ATLAS, "ADD")
  ns.UI.frame.refresh = ns.UI.IconButton(ns.UI.frame, -52, nil, ns.Core.RefreshPlan, "Refresh plan",
    function() return not ns.Core.Planning() and "Click to make a new plan" or nil end,
    function() return ns.Core.Planning() and "Your new plan is being made" or ns.Core.Suggestion() or "What you bought and made so far still counts" end)
  ns.UI.frame.refresh:SetNormalAtlas("UI-RefreshButton")
  ns.UI.frame.refresh:SetHighlightAtlas("UI-RefreshButton", "ADD")
  ns.UI.frame.log = ns.UI.IconButton(ns.UI.frame, -14, "Interface\\Buttons\\UI-GuildButton-PublicNote-Up", function() ns.UI.log:SetShown(not ns.UI.log:IsShown()) end,
    "Log", "Click to see what you earned, and what was bought, made, posted and sold")
  ns.UI.CreateStepButton(ns.UI.frame)
  ns.UI.CreateGoldBar(ns.UI.frame)
  ns.UI.frame.profile = ns.UI.ProfileMenu(ns.UI.frame, 110, function() return ns.Core.Profile().key end, ns.Core.SetProfile)
  ns.UI.frame.profile:SetPoint("TOPLEFT", 14, -28)
  local function saved() end -- nothing waits to be saved here
  for field, pick in pairs({
    level = function(id) if ns.Core.SetLeveling(id or nil) then ns.Core.RefreshPlan() end end,
    collect = function(id) ns.Core.SetCollecting(id) end,
  }) do
    local menu = ns.UI.ProfessionMenu(ns.UI.frame, 160, field, saved, pick)
    menu:SetPoint("LEFT", ns.UI.frame.profile, "RIGHT", 6, 0)
    menu:Hide()
    ns.UI.frame[field] = menu
  end
  ns.UI.CreateHover()
  ns.UI.CreateLog(ns.UI.frame)
  ns.UI.frame:HookScript("OnShow", function() ns.UI.Refresh() ns.Core.Fresh() end)
  ns.UI.frame:HookScript("OnHide", function() ns.UI.DropClick() ns.UI.OfferSpell() ns.UI.LeaveRow() end)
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
  ns.Refresh()
  ns.RefreshStep()
end

function OneButtonGold_Toggle() ns.UI.frame:SetShown(not ns.UI.frame:IsShown()) end
function OneButtonGold_Next()
  if ns.UI.frame:IsShown() then ns.UI.RunStep() else ns.UI.frame:Show() end
end

BINDING_NAME_ONEBUTTONGOLD_TOGGLE = NAME .. ": open or close"
BINDING_NAME_ONEBUTTONGOLD_NEXT = NAME .. ": do the next step"
SLASH_ONEBUTTONGOLD1, SLASH_ONEBUTTONGOLD2 = "/gold", "/onebuttongold"
SlashCmdList.ONEBUTTONGOLD = function(text) if text == "times" then ns.UI.SayTimes() else OneButtonGold_Toggle() end end
