-- Presents the next action on the main button.
local _, ns = ...

local cast -- lies over the main button when the step casts a spell, uses an item or pings someone, which addon code may not do
local INTERACT = "INTERACTTARGET" -- the game's own key to talk to someone, or to open a mailbox
local offered, offeredKeys = nil, {} -- the offered spell, item, ping or interact action, and the player's keys by then
local function ourKeys() return { GetBindingKey(ns.UI.NEXT_BINDING) } end -- there can be more than two
local shown -- the step on the button

-- Targets and pings who the step leads to: only a unit can be pinged, and his nameplate is often hidden.
-- Too far away to target: no ping, and never one of the former target. The ping command has another name in each language.
-- Only an NPC that QuestieDB names: a mailbox cannot be a target.
local function pingOf(near)
  if not (near and near.unit and near.unit:find("^Creature") and C_Ping.IsPingSystemEnabled() and GetCVarBool("enablePings")) then return end
  return ("/cleartarget\n/targetexact %s\n%s [@target,exists,nodead]"):format(near.name, SLASH_PING1)
end

local function keyHint()
  local key = GetBindingKey(ns.UI.NEXT_BINDING)
  if not shown or not (shown.run or not InCombatLockdown() and (shown.spell or shown.item or key and offered == INTERACT)) then return end
  return key and "Your key: " .. GetBindingText(key) or "Set a key for this: click the gear above"
end

-- For the tooltip: what happens and why, how far to go, and what waits for the end of a fight.
-- While a plan is made, the best one found so far: it counts trips roughly, so it is not yet what to expect.
local function details()
  local out = { shown and shown.about }
  if shown and shown.rate then out[#out + 1] = "Best so far " .. ns.Signed(shown.rate, ns.Rounded) .. " per hour" end
  if shown and shown.busy then out[#out + 1] = "The Auction House is busy. You can click in a moment" end
  out[#out + 1] = shown and shown.near and ns.Time.Away(shown.near) or nil
  if shown and InCombatLockdown() and (shown.spell or shown.item) then out[#out + 1] = "Waits until the fight is over" end
  return out[1] and table.concat(out, "\n")
end

function ns.UI.RunStep()
  if not shown then return ns.UI.ShowStep() end
  local timed = shown.run and not shown.near -- a trip takes as long as the player likes
  if timed then ns.UI.TimeClick(shown) end
  if not ns.Core.Run(shown) and timed then ns.UI.DropClick() end
  ns.RefreshStep() -- the click shows at once, the lists follow
end

-- For the tooltip of the skip button: what a click leaves out.
local function skipped()
  local skip = shown and shown.skip
  if not skip then return "Nothing to skip now" end
  if ns.Core.FindsNobody(shown) then return ("Nobody there? Goes on without %s for a day"):format(shown.to.name) end
  if skip.goods then return "Goes on without getting more " .. ns.Name(skip.goods) end
  if skip.line then return "Leaves " .. ns.LineName(skip.line) .. " out of this plan" end
  return skip.learn and "Leaves this one for later" or "Goes on with the rest first"
end

local SKIP_SIZE = 32 -- as high as the main button
local function createSkipButton(frame)
  frame.skip = CreateFrame("Button", nil, frame, "UIPanelSquareButton")
  frame.skip:SetSize(SKIP_SIZE, SKIP_SIZE)
  frame.skip:SetPoint("BOTTOMRIGHT", -20, 8) -- beside the grip
  SquareButton_SetIcon(frame.skip, "RIGHT")
  frame.skip:SetScript("OnClick", function() ns.Core.SkipStep(shown) ns.RefreshStep() end)
  ns.UI.Explain(frame.skip, ns.UI.SKIP, function() return shown and shown.skip and "Click to see the next step" or nil end, skipped)
end

function ns.UI.CreateStepButton(frame)
  createSkipButton(frame)
  frame.go = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  frame.go:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 20, 40)
  frame.go:SetPoint("BOTTOMRIGHT", -24 - SKIP_SIZE, 8) -- at the bottom, beside the skip button
  frame.go:SetScript("OnClick", ns.UI.RunStep)
  cast = ns.UI.SecureButton("OneButtonGoldCastButton", "SecureActionButtonTemplate,UIPanelButtonTemplate")
  for _, button in ipairs({ frame.go, cast }) do
    button:SetText(" ") -- creates its label
    local label = ns.UI.OneLine(button, "CENTER")
    label:SetPoint("LEFT", 12, 0)
    label:SetPoint("RIGHT", -12, 0)
    ns.UI.Explain(button, function() return frame.go:GetText() end, keyHint, details)
  end
  -- Say goodbye before crafting, but not at the Auction House or when an item may open a quest window.
  local used
  cast:SetScript("PreClick", function(_, _, down)
    if down then return end
    if cast:GetAttribute("type") == "macro" then -- too far away to target: the player keeps the target he has now, or none
      return cast:SetAttribute("macrotext", offered .. (UnitExists("target") and "\n/targetlasttarget [noexists]" or ""))
    end
    if shown then ns.UI.TimeClick(shown) end
    used = shown and shown.used
    if not (used or ns.at.ah) then C_PlayerInteractionManager.ClearInteraction() end
  end)
  -- The profession is open as soon as the spell is cast, so the same click can start the craft. The game refuses it later.
  -- Craft first to clear the offer before announcing that Blizzard's profession window is open.
  cast:SetScript("PostClick", function(_, _, down)
    if down then return end
    if cast:GetAttribute("type") == "macro" then return ns.UI.RunStep() end
    if used then local after = used used = nil return after() end
    if not ns.Sources.OpenProfession() then return end
    ns.Core.Run(nil, "craft")
    ns.Opened("craft", ProfessionsFrame)
  end)
end

-- Not part of the window: a secure child, or one anchored to it, would lock the window in combat.
-- So it lies over the main button and lets go before a fight. An offer already made is left alone.
-- Near the stop the step leads to, the player's key is lent to the game's interact key: addon code may not interact.
function ns.UI.OfferSpell(step)
  local item = step and step.item and "item:" .. step.item
  local spell = item or step and step.spell
  local interact = not spell and step and not (ns.at.bank or ns.at.merchant or ns.at.trainer) and ns.InReach(step.near) and INTERACT
  local ping = not spell and not interact and step and pingOf(step.near)
  local secure = spell or ping
  local offer = secure or interact or nil
  local keys = ourKeys()
  if InCombatLockdown() then return end
  if secure then cast:SetText(step.text) end
  if offer == offered and tCompare(keys, offeredKeys) then return end
  offered, offeredKeys = offer, keys
  ClearOverrideBindings(cast)
  cast:ClearAllPoints()
  cast:SetShown(secure and true or false)
  if secure then
    cast:SetAttribute("type", item and "item" or spell and "spell" or "macro")
    cast:SetAttribute(item and "item" or spell and "spell" or "macrotext", secure)
    cast:SetAllPoints(ns.UI.frame.go)
  end
  for _, key in ipairs(offer and keys or {}) do
    if secure then SetOverrideBindingClick(cast, true, key, "OneButtonGoldCastButton") else SetOverrideBinding(cast, true, key, INTERACT) end
  end
end

-- The Auction House takes no click now. Most of these waits are too short to read: the label only tells after a moment.
local READABLE = 0.5 -- seconds that a text needs to be read
local busySince
local function busyLabel(step)
  if not step.busy then busySince = nil return end
  if not busySince then
    busySince = GetTimePreciseSec()
    C_Timer.After(READABLE, ns.RefreshStep)
  end
  return GetTimePreciseSec() - busySince >= READABLE and "Busy, then: " .. step.text or nil
end

-- Our own work can go faster than anybody reads: each text stays for a moment, and the newest one follows. What the game does shows at once.
local told -- the wait on the button: { step, at, due }. due: a timer will look again
local function tooSoon(step)
  if not GetValueOrCallFunction(step, "ours") then told = nil return false end
  local last, now = told, GetTimePreciseSec()
  if last and last.step.text == step.text and last.step.rate == step.rate then return false end
  local left = last and last.step.phase == step.phase and READABLE - (now - last.at) or 0
  if left <= 0 then told = { step = step, at = now } return false end
  if not last.due then
    last.due = true
    C_Timer.After(left, function() last.due = nil ns.RefreshStep() end)
  end
  return true
end

local function show(step, waiting)
  shown = step
  ns.UI.OfferSpell(step)
  if not waiting then ns.Core.Guide(step) end
  local key = step.near and offered == INTERACT and GetBindingKey(ns.UI.NEXT_BINDING)
  if not tooSoon(step) then
    ns.UI.frame.go:SetText(key and ("Press %s to interact with %s"):format(GetBindingText(key), step.near.name) or busyLabel(step) or step.text)
  end
  ns.UI.frame.go:SetEnabled(step.run ~= nil)
  ns.UI.frame.skip:SetEnabled(step.skip ~= nil)
  -- The mouse stays there from step to step, including over the secure overlay.
  local go, skip = ns.UI.frame.go, ns.UI.frame.skip
  if GameTooltip:IsOwned(go) then go:GetScript("OnEnter")()
  elseif GameTooltip:IsOwned(skip) then skip:GetScript("OnEnter")()
  elseif not InCombatLockdown() and cast:IsShown() and GameTooltip:IsOwned(cast) then cast:GetScript("OnEnter")() end
  ns.UI.TimeStep(step)
  return step
end

-- A craft to click waits until the bags are counted. The progress of one that runs stays.
local function offersCraft(step) return step and step.phase == "craft" and (step.run or step.spell) end
local function waitingForCraft() return show(ns.Waiting("craft", "Waiting for your bags", nil, nil, true), true) end

function ns.UI.PauseCraftOffer()
  if offersCraft(shown) and ns.UI.frame:IsShown() then waitingForCraft() end
end

function ns.UI.ShownStep() return shown end
-- The main button. Cheap, for what changes often. Returns the step.
function ns.UI.ShowStep()
  if not ns.UI.frame or not ns.UI.frame:IsShown() then return end
  ns.UI.TimeWork()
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
  if not tCompare(ourKeys(), offeredKeys) then ns.UI.Refresh() end
end)
ns.On("PLAYER_SOFT_INTERACT_CHANGED", ns.UI.ShowStep) -- someone else is in reach of the interact key
