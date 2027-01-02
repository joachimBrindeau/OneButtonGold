-- Carries out the next exchange with the game's own controls.
local _, ns = ...
local Stop = {}
ns.Delivery = Stop
local progress
local asked -- what the game still has to confirm: { step, event, targets, reason }. event: of a quest. targets: bag counts after an item use

-- phase: "vendor" for what a vendor sells, which the window lists under Buy.
local function step(text, run, about, phase) return ns.Step(phase or "delivery", text, run, about, run and ns.Deliveries.SkipItem() or nil) end

-- True for a match, false for a known mismatch, nil when the panel does not show enough.
local function knownCost(s, r)
  local money = GetQuestMoneyToGet()
  if money and money ~= 0 then return false end
  local live, unknown = {}, money == nil
  local function add(kind, id, qty)
    if not id or not qty or qty <= 0 then unknown = true return end
    local key = kind .. id
    live[key] = (live[key] or 0) + qty
  end
  local items, currencies = GetNumQuestItems(), GetNumQuestCurrencies()
  if not (items and currencies) then unknown = true end
  for i = 1, items or 0 do
    local link = GetQuestItemLink("required", i)
    local _, _, qty = GetQuestItemInfo("required", i)
    add("i", link and C_Item.GetItemInfoInstant(link) or nil, qty)
  end
  for i = 1, currencies or 0 do
    local c = C_QuestOffer.GetQuestRequiredCurrencyInfo(i)
    add("c", c and c.currencyID, c and c.requiredAmount)
  end
  for key, qty in pairs(live) do if qty > (s.kept[key] or 0) then return false end end
  local starter = r.by.starter and ns.Planner.ItemKey(r.by.starter)
  if unknown then return end
  local empty = not next(live)
  for key, qty in pairs(s.kept) do
    -- A starter already used to accept the quest need not be paid again.
    if live[key] ~= qty and not (key == starter and qty == 1 and not live[key]) then
      if empty then return end -- the reward panel may hide the requirements entirely
      return false
    end
  end
  return true
end

local function currentProgress(s, id)
  if progress and (progress.step ~= s or progress.id ~= id or progress.done ~= s.done) then progress = nil end
  return progress
end

local function rememberProgress(s, r)
  if knownCost(s, r) then
    progress = { step = s, id = r.by.quest, done = s.done }
  else progress = nil end
  return progress
end

local function noRewardDecision(s, r)
  if not (QuestFrameRewardPanel:IsVisible() and GetQuestID() == r.by.quest and GetNumQuestChoices() == 0) then return end
  local cost = knownCost(s, r)
  if cost == false then progress = nil end
  return cost or cost == nil and currentProgress(s, r.by.quest)
end

local function canTurnIn(s, r)
  local X = ns.Exchanges
  local open, why = X.Open(r)
  if open then
    local cap = r.limits and r.limits.max
    local standing = cap and ns.Planner.StandingKey(cap[1])
    local gains = {}
    for _, reward in ipairs(r.gives or {}) do
      local key = reward.key
      if key == standing or ns.Sources.CostOf(key) == "c" then
        if not reward.qty then why = "Unknown reward for " .. ns.Sources.BalanceName(key) break end
        gains[key] = (gains[key] or 0) + reward.qty
      end
    end
    if not why then
      for key, qty in pairs(gains) do
        local paid = s.kept[key] or 0
        if key == standing then
          if ns.Sources.Have(key) + qty - paid > cap[2] then
            why = "Standing ceiling reached for " .. ns.Sources.BalanceName(key)
          end
        else
          local room, unknown, total = X.Room(key)
          if unknown or ns.Planner.RoomUsed(total, qty, paid) > room then
            why = unknown or "Not enough room for " .. ns.Sources.BalanceName(key)
          end
        end
        if why then break end
      end
    end
  end
  if not why then return true end
  ns.Deliveries.Refuse(s, why)
end

local function await(request, unconfirmed)
  asked = request
  ns.Asked(function()
    if asked ~= request then return end
    asked, progress = nil, nil
    ns.Deliveries.Refuse(request.step, request.reason or unconfirmed)
  end)
end

local function ask(s, event, action)
  return function()
    await({ step = s, event = event }, "The game did not confirm the quest action")
    if action then action() end
    ns.RefreshStep()
  end
end

local function counts(costs)
  if not costs then return end
  local out = {}
  for _, cost in ipairs(costs) do
    local id = ns.Planner.ItemOf(cost.key)
    if not (id and cost.qty) then return end
    out[id] = (out[id] or 0) + cost.qty
  end
  return out
end

local function held(costs, stock, paying)
  for id, n in pairs(costs) do if stock(id, paying) < n then return false end end
  return true
end

-- The secure button uses the item, then calls used.
local function useStep(item, purpose, used)
  local offer = step("Use " .. ns.Name(item) .. purpose)
  offer.skip, offer.item, offer.used = ns.Deliveries.SkipItem(), item, used
  return offer
end

local function checkUse()
  local use = asked
  if not (use and use.targets) then return end
  for id, n in pairs(use.targets) do
    if ns.Bags(id) < n then return end
  end
  asked = nil
  ns.Deliveries.Finish(use.step)
end

local function itemStep(s, r)
  local gains = counts(r.gives)
  if not gains or not next(gains) then return step("The result of this item use is not known") end
  return useStep(r.by.use, "", function()
    local targets = {}
    for id, n in pairs(gains) do targets[id] = ns.Bags(id) + n end
    await({ step = s, targets = targets }, "The game did not confirm the item use")
    ns.RefreshStep()
    checkUse()
  end)
end

-- A pouch that a quest gave: its coins count only once it is open.
local function pouchStep()
  for id in pairs(ns.Exchanges.COINS) do
    if ns.Bags(id) > 0 then
      local offer = step("Open " .. ns.Name(id))
      offer.item, offer.used = id, ns.RefreshStep
      return offer
    end
  end
end

function Stop.Step()
  local D = ns.Deliveries
  if not D.Ready() then progress = nil return pouchStep() end
  local s, r = D.Next()
  currentProgress(s, (QuestFrameProgressPanel:IsVisible() or QuestFrameRewardPanel:IsVisible()) and GetQuestID())
  if s.refused then progress = nil return end
  if r and r.by.vendor then return ns.Merchant.Delivery(s, r) end
  if asked and asked.step == s then
    return ns.Waiting("delivery", asked.targets and "Waiting for the game to confirm the item use" or "Waiting for the game's quest window")
  end
  if r and r.by.use then
    local costs = counts(r.takes and r.takes[s.alt])
    if not (costs and costs[r.by.use]) then return step("The cost of this item use is not known") end
    if not held(costs, ns.PaymentStock, s) then return end
    for i, alt in ipairs(r.takes) do
      if i ~= s.alt then
        local other = counts(alt)
        if not other then return step("The cost of another item use is not known") end
        if held(other, ns.Bags) then
          local names = {}
          for id, n in pairs(other) do if n > (costs[id] or 0) then names[#names + 1] = ns.Name(id) end end
          table.sort(names)
          if #names > 0 then return step("Put away excess " .. table.concat(names, ", ")) end
          for id in pairs(other) do names[#names + 1] = ns.Name(id) end
          table.sort(names)
          return step("The game could use a different quantity of " .. table.concat(names, ", "))
        end
      end
    end
    return itemStep(s, r)
  end
  if not (r and r.by.quest) then return end
  if not (QuestFrameProgressPanel:IsVisible() or QuestFrameRewardPanel:IsVisible() or QuestFrameDetailPanel:IsVisible())
    or GetQuestID() ~= r.by.quest then
    if not (r.by.starter and not C_QuestLog.IsOnQuest(r.by.quest)) then return end
    local costs = counts(r.takes and r.takes[s.alt])
    if not (costs and costs[r.by.starter]) then return end
    if not held(costs, ns.PaymentStock, s) then return end
    return useStep(r.by.starter, " to start the quest", function()
      if not (QuestFrameDetailPanel:IsVisible() and GetQuestID() == r.by.quest) and not C_QuestLog.IsOnQuest(r.by.quest) then
        ask(s, "QUEST_DETAIL")()
      end
    end)
  end
  local title = GetTitleText()
  if QuestFrameDetailPanel:IsVisible() then
    return step(ACCEPT .. " " .. title, ask(s, "QUEST_ACCEPTED", QuestDetailAcceptButton_OnClick))
  end
  if QuestFrameRewardPanel:IsVisible() then
    if GetNumQuestChoices() ~= 0 then return step("Choose your reward for " .. title) end
    if not noRewardDecision(s, r) then return step("Review the cost of " .. title .. " in the quest window") end
    return step(COMPLETE_QUEST .. " " .. title, function()
      if D.Next() == s and not s.refused and noRewardDecision(s, r) and canTurnIn(s, r) then
        ask(s, "QUEST_TURNED_IN", QuestRewardCompleteButton_OnClick)()
      end
    end)
  end
  if not IsQuestCompletable() then progress = nil return step("The game is not ready to complete " .. title) end
  if not rememberProgress(s, r) then return step("Review the cost of " .. title .. " in the quest window") end
  return step(CONTINUE .. " " .. title, function()
    if D.Next() == s and not s.refused and QuestFrameProgressPanel:IsVisible() and GetQuestID() == r.by.quest
      and rememberProgress(s, r) and canTurnIn(s, r) then
      ask(s, "QUEST_COMPLETE", QuestProgressCompleteButton_OnClick)()
    end
  end)
end

function Stop.Away()
  local D = ns.Deliveries
  if not D.Ready() then return end
  local s, r = D.Next()
  local _, why = D.Shortages()
  if why or s.refused or not (r and r.place) then return end
  local near = ns.Nearest(r.place)
  if not near then return end
  if r.by.quest then return ns.Core.Go("delivery", "Deliver your goods to " .. near.name, near, nil, D.SkipItem()) end
  if r.by.vendor and not (ns.at.merchant and ns.AtStopNPC(near)) then
    return ns.Core.Go("vendor", "Buy " .. ns.Name(r.by.item) .. " from " .. near.name, near, nil, D.SkipItem())
  end
end

function Stop.Refused()
  local D = ns.Deliveries
  if not D.Ready() then return end
  local s, r = D.Next()
  local phase = r and r.by.vendor and "vendor" or nil
  if s and s.refused then return step(s.refused, ns.Core.NewPlan, "Delivery waits for the next scan. Click to look for other work now", phase) end
  local _, why = D.Shortages()
  if why then return step(why, ns.Core.NewPlan, "Delivery waits for a price. Click to look for other work now", phase) end
  local away = r and r.place and not ns.at.merchant and ns.AllAway(r.place) and ns.Nearest(r.place, nil, nil, nil, true)
  if away then return step(away.name .. " is not there now", ns.Core.NewPlan, "Click to look for other work now", phase) end
end

local function answered(event, id)
  local D = ns.Deliveries
  local s, r = D.Next()
  if not (r and r.by.quest == id) then return end
  if asked and asked.step == s and asked.event == event then
    if event == "QUEST_COMPLETE" and D.Ready() and not s.refused and noRewardDecision(s, r) and canTurnIn(s, r) then
      asked.event = "QUEST_TURNED_IN"
      QuestRewardCompleteButton_OnClick()
    else asked = nil end
  end
  ns.RefreshStep()
end
ns.On("QUEST_ACCEPTED", function(id)
  ns.Deliveries.Accepted(id)
  if ns.Exchanges.OfQuest(id) then ns.Refresh() end
  answered("QUEST_ACCEPTED", id)
end)
ns.On("QUEST_REMOVED", function(id)
  ns.Deliveries.Removed(id)
  if ns.Exchanges.OfQuest(id) then ns.Refresh() end
end)
ns.On("QUEST_DETAIL", function() progress = nil answered("QUEST_DETAIL", GetQuestID()) end)
ns.On("QUEST_PROGRESS QUEST_ITEM_UPDATE", function()
  if not QuestFrameProgressPanel:IsVisible() then return end
  local D = ns.Deliveries
  local s, r = D.Next()
  progress = nil
  if r and r.by.quest == GetQuestID() and D.Ready() and not s.refused and IsQuestCompletable() then rememberProgress(s, r) end
end)
ns.On("QUEST_COMPLETE", function() answered("QUEST_COMPLETE", GetQuestID()) end)
ns.On("QUEST_FINISHED QUEST_GREETING", function() progress = nil end)
ns.On("QUEST_TURNED_IN", function(id, xp, copper)
  local D = ns.Deliveries
  if progress and progress.id == id then progress = nil end
  if asked and D.Quest(asked.step) == id then asked = nil end
  D.TurnedIn(id, xp, copper)
end)
ns.On("UI_ERROR_MESSAGE", function(_, reason)
  if asked then asked.reason = reason end
end)
ns.On("QUEST_LOG_UPDATE QUEST_PROGRESS QUEST_FINISHED QUEST_ITEM_UPDATE", function()
  if ns.Deliveries.Active() then ns.RefreshStep() end
end)
ns.On("BAG_UPDATE_DELAYED", checkUse)
