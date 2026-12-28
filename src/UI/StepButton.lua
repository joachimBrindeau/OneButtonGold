-- Presents the next action on the main button.
local _, ns = ...

local cast -- lies over the main button when the step casts a spell or uses an item, which addon code may not do
local INTERACT = "INTERACTTARGET" -- the game's own key to talk to someone, or to open a mailbox
local offered, offeredKey, offeredSecondKey -- the offered spell, item or interact action, plus its bindings
local shown -- the step on the button

local function keyHint()
  local key = GetBindingKey(ns.UI.NEXT_BINDING)
  if not shown or not (shown.run or not InCombatLockdown() and (shown.spell or shown.item or key and offered == INTERACT)) then return end
  return key and "Your key: " .. GetBindingText(key) or "Set a key for this: " .. (ns.UI.frame.amount:IsShown() and "right-click the gear above" or "see the list")
end

function ns.UI.RunStep()
  if shown then ns.Core.Run(shown) else ns.UI.ShowStep() end
end

-- The game's own page for it.
function ns.UI.SetKey()
  if not InCombatLockdown() then Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID, ADDONS) end
end

function ns.UI.CreateStepButton(frame)
  frame.about = ns.UI.Text(frame, "GameFontNormalSmall", "BOTTOMLEFT", 20, 66) -- one line, always there, so that the list never jumps
  frame.about:SetPoint("BOTTOMRIGHT", -20, 66)
  frame.about:SetWordWrap(false)
  frame.go = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  frame.go:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 20, 62)
  frame.go:SetPoint("BOTTOMRIGHT", -20, 30) -- above the gold bar
  frame.go:SetScript("OnClick", ns.UI.RunStep)
  cast = ns.UI.SecureButton("OneButtonGoldCastButton", "SecureActionButtonTemplate,UIPanelButtonTemplate")
  for _, button in ipairs({ frame.go, cast }) do
    button:SetText(" ") -- creates its label
    local label = ns.UI.OneLine(button, "CENTER")
    label:SetPoint("LEFT", 12, 0)
    label:SetPoint("RIGHT", -12, 0)
    ns.UI.Explain(button, function() return frame.go:GetText() end, keyHint, function() return frame.why end)
  end
  -- Talking to someone, such as a barkeep, seems to make the game drop the craft: say goodbye first. Not at the Auction House, where we post next.
  cast:SetScript("PreClick", function(_, _, down) if not (down or ns.at.ah) then C_PlayerInteractionManager.ClearInteraction() end end)
  -- The profession is open as soon as the spell is cast, so the same click can start the craft. The game refuses it later.
  -- Craft first to clear the offer before announcing that Blizzard's profession window is open.
  cast:SetScript("PostClick", function(_, _, down)
    if down or not ns.Sources.OpenProfession() then return end
    if ns.Core.NextStep().phase == "craft" then ns.Core.Run() end
    ns.Opened("craft", ProfessionsFrame)
  end)
end

-- Not part of the window: a secure child, or one anchored to it, would lock the window in combat.
-- So it lies over the main button and lets go before a fight. An offer already made is left alone.
-- Near the stop the step leads to, the player's key is lent to the game's interact key: addon code may not interact.
function ns.UI.OfferSpell(step)
  local item = step and step.item and "item:" .. step.item
  local spell = item or step and step.spell
  local offer = spell or step and not (ns.at.bank or ns.at.merchant or ns.at.trainer) and ns.InReach(step.near) and INTERACT or nil
  local mine, second = GetBindingKey(ns.UI.NEXT_BINDING)
  if InCombatLockdown() then return end
  if spell then cast:SetText(step.text) end
  if offer == offered and mine == offeredKey and second == offeredSecondKey then return end
  offered, offeredKey, offeredSecondKey = offer, mine, second
  ClearOverrideBindings(cast)
  cast:ClearAllPoints()
  cast:SetShown(spell ~= nil)
  if spell then
    cast:SetAttribute("type", item and "item" or "spell")
    cast:SetAttribute(item and "item" or "spell", spell)
    cast:SetAllPoints(ns.UI.frame.go)
  end
  for _, key in ipairs(offer and { GetBindingKey(ns.UI.NEXT_BINDING) } or {}) do
    if spell then SetOverrideBindingClick(cast, true, key, "OneButtonGoldCastButton") else SetOverrideBinding(cast, true, key, INTERACT) end
  end
end

-- The line above the button: why there is nothing to click, or how far to go.
local function lineOf(step)
  if InCombatLockdown() and (step.spell or step.item) then return "Waits until the fight is over" end
  return step.near and ns.Time.Away(step.near) or not (step.run or step.spell or step.item) and step.about or ""
end

local function show(step, waiting)
  shown = step
  ns.UI.OfferSpell(step)
  if not waiting then ns.Core.Guide(step) end
  local key = step.near and offered == INTERACT and GetBindingKey(ns.UI.NEXT_BINDING)
  ns.UI.frame.go:SetText(key and ("Press %s to interact with %s"):format(GetBindingText(key), step.near.name) or step.text)
  ns.UI.frame.why = step.about
  ns.UI.frame.about:SetText(lineOf(step))
  ns.UI.frame.go:SetEnabled(step.run ~= nil)
  -- The mouse stays there from step to step, including over the secure overlay.
  local go = ns.UI.frame.go
  if GameTooltip:IsOwned(go) then go:GetScript("OnEnter")()
  elseif not InCombatLockdown() and cast:IsShown() and GameTooltip:IsOwned(cast) then cast:GetScript("OnEnter")() end
  return step
end

-- A craft to click waits until the bags are counted. The progress of one that runs stays.
local function offersCraft(step) return step and step.phase == "craft" and (step.run or step.spell) end
local function waitingForCraft() return show(ns.Step("craft", "Waiting for your bags..."), true) end

function ns.UI.PauseCraftOffer()
  if offersCraft(shown) and ns.UI.frame:IsShown() then waitingForCraft() end
end

-- The main button. Cheap, for what changes often. Returns the step.
function ns.UI.ShowStep()
  if not ns.UI.frame or not ns.UI.frame:IsShown() then return end
  local step = ns.Core.NextStep()
  if offersCraft(step) and ns.Settling() then return waitingForCraft() end
  return show(step)
end

-- The last moment they can be hidden: they must not float over a fight.
ns.On("PLAYER_REGEN_DISABLED", function()
  ns.UI.OfferSpell()
  ns.UI.LeaveRow()
  C_Timer.After(0, ns.UI.ShowStep) -- the fight has begun by then: says what waits for its end
end)
ns.On("PLAYER_REGEN_ENABLED", ns.UI.Refresh)
-- Only when the player changed our key: lending it brings this event too, and must not offer it again before a fight.
ns.On("UPDATE_BINDINGS", function()
  local mine, second = GetBindingKey(ns.UI.NEXT_BINDING)
  if mine ~= offeredKey or second ~= offeredSecondKey then ns.UI.Refresh() end
end)
ns.On("PLAYER_SOFT_INTERACT_CHANGED", ns.UI.ShowStep) -- someone else is in reach of the interact key
