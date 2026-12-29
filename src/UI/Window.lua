-- Manages the main window.
local _, ns = ...

local NAME = "One Button Gold"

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

-- The profession to collect recipes of, beside the profile and only for one that collects.
local function createCollecting(frame)
  frame.collect = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
  frame.collect:SetWidth(130)
  frame.collect:SetPoint("TOPLEFT", 130, -28)
  frame.collect:SetTooltip(function(tooltip)
    GameTooltip_SetTitle(tooltip, "Profession")
    GameTooltip_AddNormalLine(tooltip, "The route leads to every recipe of this profession that you do not know.")
  end)
  frame.collect:SetupMenu(function(_, menu)
    for _, p in ipairs(ns.Sources.Professions()) do
      menu:CreateRadio(p.name, function(id) local now = ns.Core.Collecting() return now ~= nil and now.id == id end, ns.Core.SetCollecting, p.id)
    end
  end)
end

-- What the route takes. The tooltip counts the recipes nobody can estimate.
local function routeText(found)
  if not found or #found.stops == 0 then return "" end
  local about = found.guesses + found.asks > 0 and "At least" or "About"
  return ("%s %s, %s"):format(about, ns.Duration(found.seconds), ns.Rounded(found.gold))
end
-- What the plan is for: skill when it gives any, else gold.
local function planText(plan, rate, left)
  if not (plan and plan.points and left > 0) then return rate and "Expect " .. ns.Signed(rate, ns.Rounded) .. " per hour" or "" end
  local points = 0
  for _, n in pairs(plan.points) do points = points + n end
  return "Expect " .. ns.UI.Skill(points)
end

local function showGold(rate, left)
  local bar, totals = ns.UI.frame.gold, ns.Collector.Totals()
  bar.rate:SetText(totals and routeText(totals.route) or planText(ns.char.plan, rate, left))
  local earned = ns.Ledger.Earned()
  bar.earned:SetText(earned and "Earned " .. ns.Signed(earned, ns.Rounded) or "Nothing earned yet")
end

function ns.UI.Refresh()
  if not ns.UI.frame or not ns.UI.frame:IsShown() then -- the arrow still leads from place to place
    if ns.UI.frame and ns.char.marked and not ns.at.ah then ns.Core.Guide(ns.Core.NextStep()) end
    return
  end
  if ns.Core.Continue() then return end -- draws again
  local step = ns.UI.ShowStep()
  local locked = ns.Core.Setup()
  ns.UI.ShowRows(ns.UI.frame, locked and ns.UI.SetupRows(locked) or ns.UI.PlanRows(step.phase), "Nothing to do yet")
  local rate, left = ns.UI.PerHour(ns.char.plan)
  showGold(rate, left)
  local done, all = ns.Core.Progress()
  ns.UI.frame:SetTitle(NAME .. (all > 0 and (": %d of %d done"):format(done, all) or ""))
  ns.UI.frame.amount:SetShown(not locked)
  ns.UI.frame.collect:SetShown(ns.Core.Collecting() ~= nil)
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

function ns.UI.Create()
  ns.UI.frame = ns.UI.NewWindow("OneButtonGoldFrame", NAME, UIParent, "ButtonFrameTemplate,ClickToDragTemplate", "size")
  ns.UI.frame:SetFrameStrata("HIGH")
  ns.UI.frame:SetClampedToScreen(true)
  ns.UI.frame.Inset:SetPoint("BOTTOMRIGHT", -6, 66)
  tinsert(UISpecialFrames, "OneButtonGoldFrame") -- Escape closes it
  ns.UI.frame.amount = ns.UI.IconButton(ns.UI.frame, -33, nil, function(_, button)
    if button == "RightButton" then ns.UI.SetKey() else ns.Core.AskSettings() end
  end, "Settings", function()
    return (ns.Core.Profile().point > 0 and "Click to limit the gold at work, and what a skill point may cost" or "Click to limit the gold at work")
      .. "\nRight-click to set a key for the next step"
  end, function()
    local plan = ns.char.plan or {}
    return plan.budget and "You invest up to " .. ns.Money(plan.budget) .. "."
  end)
  ns.UI.frame.amount:SetNormalAtlas(ns.UI.GEAR_ATLAS)
  ns.UI.frame.amount:SetHighlightAtlas(ns.UI.GEAR_ATLAS, "ADD")
  ns.UI.frame.log = ns.UI.IconButton(ns.UI.frame, -14, "Interface\\Buttons\\UI-GuildButton-PublicNote-Up", function() ns.UI.log:SetShown(not ns.UI.log:IsShown()) end,
    "Log", "Click to see what you earned, and what was bought, made, posted and sold")
  ns.UI.CreateStepButton(ns.UI.frame)
  createGold(ns.UI.frame)
  createCollecting(ns.UI.frame)
  createProfiles(ns.UI.frame)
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
  if ns.UI.frame:IsShown() then ns.UI.RunStep() else ns.UI.frame:Show() end
end

BINDING_NAME_ONEBUTTONGOLD_TOGGLE = "One Button Gold: open or close"
BINDING_NAME_ONEBUTTONGOLD_NEXT = "One Button Gold: do the next step"
SLASH_ONEBUTTONGOLD1, SLASH_ONEBUTTONGOLD2 = "/gold", "/onebuttongold"
SlashCmdList.ONEBUTTONGOLD = OneButtonGold_Toggle
