-- One window, one plan, one button. Built only from Blizzard templates.
local _, ns = ...
local C = ns.Core
local UI = ns.UI

local frame, current
local cast -- lies over the main button when the step casts a spell, which addon code may not do
local INTERACT = "INTERACTTARGET" -- the game's own key to talk to someone, or to open a mailbox
local offered, offeredKey -- the spell it casts now, or INTERACT while the player's key does that. And that key

local function noteOf(phase, i)
  if i.never then return "" end
  if i.why then return i.why end
  if i.learn then return "+" .. ns.Money(i.learn.gain) .. " a plan" end
  if phase == "post" and i.line and i.line.held then return RED_FONT_COLOR:WrapTextInColorCode(ns.LOSS:format(ns.Money(i.line.held))) end
  local done = i.done or i.bags and i.bags + i.mail
  return done and ("%d of %d"):format(done, done + i.qty) or "x" .. i.qty
end

-- One row per phase, and one per item under the phases that are open. An empty plan says why.
local function listRows(active)
  if active ~= current then
    if UI.open[current] == "auto" then UI.open[current] = nil end
    current = active
    if active and not UI.open[active] then UI.open[active] = "auto" end
  end
  local rows, phases, plan = {}, C.Phases(), ns.char.plan
  local why = #ns.Lines() == 0 and (C.Planning() and { { "Loading your items..." } } or plan and plan.why) or #phases == 0 and { { "Nothing to do yet" } } or {}
  for i, w in ipairs(why) do
    rows[i] = { text = w[1], note = w[2], active = i == 1, icon = UI.NOTE_ICON }
  end
  for _, p in ipairs(phases) do
    local n, seconds = #p.items, p.seconds or 0
    local note = p.note or (n == 1 and "1 item" or n .. " items") .. (seconds >= 60 and ", " .. SecondsToTime(math.max(90, seconds), true, false, 1) or "")
    local lines = {}
    for at, i in ipairs(p.items) do lines[at] = UI.Item({ id = i.id, item = i, note = noteOf(p.key, i) }) end
    UI.Section(rows, p.key, p.label, note, lines, p.key == active)
  end
  return rows
end

-- Instead of the plan, until all is set up. A click on a profession opens it.
local function setupRows(todo)
  local rows, done = {}, 0
  for i, p in ipairs(todo) do
    if p.read then done = done + 1 end
    rows[i + 1] = { text = p.name, note = p.read and "Done" or p.spell and "Click to open" or "To do", done = p.read,
      item = not p.read and p or nil,
      icon = p.read and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-Waiting" }
  end
  rows[1] = { text = "Set up to unlock planning", note = ("%d of %d"):format(done, #todo), active = true, icon = "Interface\\Icons\\INV_Misc_Book_09" }
  if not GetBindingKey("NEXTGOLD_NEXT") then
    rows[#rows + 1] = { text = "Optional: key for the next step", note = "Click to set", item = { setKey = true },
      icon = "Interface\\RaidFrame\\ReadyCheck-Waiting" }
  end
  return rows
end

-- Not part of the window: a secure child, or one anchored to it, would lock the window in combat.
-- So it lies over the main button and lets go before a fight. An offer already made is left alone.
-- Near the stop the step leads to, the player's key is lent to the game's interact key: addon code may not interact.
local function offerSpell(step)
  local spell = step and step.spell
  local offer = spell or step and not (ns.at.bank or ns.at.merchant) and ns.InReach(step.near) and INTERACT or nil
  local mine = GetBindingKey("NEXTGOLD_NEXT")
  if InCombatLockdown() or offer == offered and mine == offeredKey then return end
  offered, offeredKey = offer, mine
  ClearOverrideBindings(cast)
  cast:ClearAllPoints()
  cast:SetShown(spell ~= nil)
  if spell then
    cast:SetAttribute("spell", spell)
    cast:SetText(step.text)
    cast:SetAllPoints(frame.go)
  end
  for _, key in ipairs(offer and { GetBindingKey("NEXTGOLD_NEXT") } or {}) do
    if spell then SetOverrideBindingClick(cast, true, key, "NextGoldCastButton") else SetOverrideBinding(cast, true, key, INTERACT) end
  end
end

-- The main button. Cheap, for what changes often. Returns the step.
function UI.ShowStep()
  if not frame or not frame:IsShown() then return end
  local step = C.NextStep()
  offerSpell(step)
  C.Guide(step)
  local key = offered == INTERACT and GetBindingKey("NEXTGOLD_NEXT")
  frame.go:SetText(key and ("Press %s to interact with %s"):format(GetBindingText(key), step.near.name) or step.text)
  frame.why = step.about
  frame.go:SetEnabled(step.run ~= nil)
  if GameTooltip:IsOwned(frame.go) then frame.go:GetScript("OnEnter")() end -- the mouse stays there from step to step
  return step
end

function UI.Refresh()
  if not frame then return end
  if not frame:IsShown() then -- the arrow still leads from place to place
    if ns.char.marked and not ns.at.ah then C.Guide(C.NextStep()) end
    return
  end
  local step = UI.ShowStep()
  local locked = C.Setup()
  local scanning = C.Scanning() -- the main button tells how far
  UI.ShowRows(frame, locked and setupRows(locked) or listRows(scanning and current or step.phase))
  local done, all = C.Progress()
  frame:SetTitle(not locked and all > 0 and ("Next Gold: %d of %d done"):format(done, all) or "Next Gold")
  frame.amount:SetShown(not locked)
  frame.reset:SetShown(not locked and #ns.Lines() > 0)
  UI.DrawLog()
end

local function keyHint()
  local key = GetBindingKey("NEXTGOLD_NEXT")
  return key and "Your key: " .. GetBindingText(key) or "Set a key for this in Options, Keybindings, AddOns"
end

local function createFooter()
  frame.amount = UI.IconButton(frame, -52, nil, C.AskPlan, "Your plan", function() return "Click for a new plan with another amount" end, function()
    local plan = ns.char.plan or {}
    return (plan.budget and "You invest up to " .. ns.Money(plan.budget) .. ". " or "")
      .. "It spends less when more goods would be hard to sell. Your own sales raise that limit. "
      .. "Products that earn little for their time are left out. Time is what is left to buy, collect, craft and post, with the way there."
  end)
  frame.amount:SetNormalAtlas("questlog-icon-setting")
  frame.amount:SetHighlightAtlas("questlog-icon-setting", "ADD")
  frame.reset = UI.IconButton(frame, -14, "Interface\\PaperDollInfoFrame\\UI-GearManager-LeaveItem-Transparent", C.AskReset,
    "Reset the plan", function() return "Click to drop it. Goods ready to post stay" end)
  frame.log = UI.IconButton(frame, -33, "Interface\\Buttons\\UI-GuildButton-PublicNote-Up", function() UI.log:SetShown(not UI.log:IsShown()) end,
    "Log", function() return "Click to see what you earned, and what was bought, made, posted and sold" end)
  frame.go = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  frame.go:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 20, 40)
  frame.go:SetPoint("BOTTOMRIGHT", -20, 8) -- leaves room for the grip
  frame.go:SetScript("OnClick", C.Run)
  cast = UI.SecureButton("NextGoldCastButton", "SecureActionButtonTemplate,UIPanelButtonTemplate")
  cast:SetAttribute("type", "spell")
  for _, button in ipairs({ frame.go, cast }) do
    button:SetText(" ") -- creates its label
    local label = UI.OneLine(button, "CENTER")
    label:SetPoint("LEFT", 12, 0)
    label:SetPoint("RIGHT", -12, 0)
    UI.Explain(button, "Next step", keyHint, function() return frame.why end)
  end
  -- Talking to someone, such as a barkeep, seems to make the game drop the craft: say goodbye first. Not at the Auction House, where we post next.
  cast:SetScript("PreClick", function(_, _, down) if not (down or ns.at.ah) then C_PlayerInteractionManager.ClearInteraction() end end)
  -- The profession is open as soon as the spell is cast, so the same click can start the craft. The game refuses it later.
  -- Craft first: that hides this button, and the window then moves beside Blizzard's without waiting for its list.
  cast:SetScript("PostClick", function(_, _, down)
    if down or not ns.Sources.OpenProfession() then return end
    if C.NextStep().phase == "craft" then C.Run() end
    ns.Opened("craft", ProfessionsFrame)
  end)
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

function UI.Create()
  frame = UI.NewWindow("NextGoldFrame", "Next Gold", UIParent, "ButtonFrameTemplate,ClickToDragTemplate", "size")
  frame:SetFrameStrata("HIGH")
  frame:SetClampedToScreen(true)
  frame.Inset:SetPoint("BOTTOMRIGHT", -6, 44)
  tinsert(UISpecialFrames, "NextGoldFrame") -- Escape closes it
  createFooter()
  UI.CreateHover()
  UI.CreateLog(frame)
  frame:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN) UI.Refresh() C.Fresh() tellAddons() end)
  frame:SetScript("OnHide", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) UI.log:Hide() offerSpell() UI.LeaveRow() end)
  -- After a /reload the game may have put it back where it was, and then refuses a second place.
  -- Last, so that a refusal can never leave an empty window.
  if frame:GetNumPoints() == 0 then frame:SetPoint("RIGHT", -100, 0) end -- Blizzard's open at the left
end

-- The last moment it can be hidden: it must not float over a fight.
ns.On("PLAYER_REGEN_DISABLED", function() offerSpell() UI.LeaveRow() end)
ns.On("PLAYER_REGEN_ENABLED", UI.Refresh)
-- Only when the player changed our key: lending it brings this event too, and must not offer it again before a fight.
ns.On("UPDATE_BINDINGS", function() if GetBindingKey("NEXTGOLD_NEXT") ~= offeredKey then UI.Refresh() end end)
ns.On("PLAYER_SOFT_INTERACT_CHANGED", UI.ShowStep) -- someone else is in reach of the interact key

local function somethingToDo()
  local step = C.NextStep()
  if ns.at.ah and ns.char.plan and step.phase == "plan" then return true end -- done, or empty: offer the next one
  return #ns.Lines() > 0 and step.here and (step.run or ns.at.ah) -- there, also while it checks prices
end

-- One of Blizzard's windows opened. Ours opens by itself only when a plan has something to do there, and never moves:
-- it stays where the player left it, which the game remembers.
function UI.Dock(host)
  if host and not frame:IsShown() and somethingToDo() then frame:Show() end
  UI.Refresh()
end

function NextGold_Toggle() frame:SetShown(not frame:IsShown()) end
function NextGold_Next()
  if frame:IsShown() then C.Run() else frame:Show() end
end

BINDING_NAME_NEXTGOLD_TOGGLE = "Next Gold: open or close"
BINDING_NAME_NEXTGOLD_NEXT = "Next Gold: do the next step"
SLASH_NEXTGOLD1, SLASH_NEXTGOLD2 = "/gold", "/nextgold"
SlashCmdList.NEXTGOLD = NextGold_Toggle
