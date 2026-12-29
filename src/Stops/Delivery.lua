-- Carries out the next exchange with the game's own controls.
local _, ns = ...
local Stop = {}
ns.Delivery = Stop
local pending, questAction, progress

local function step(text, run, about) return ns.Step("delivery", text, run, about, run and ns.Deliveries.SkipItem() or nil) end

local function visible(panel) return panel and panel:IsVisible() end

local function knownCost(s, r)
  if GetQuestMoneyToGet() ~= 0 then return false end
  local live = {}
  local function add(kind, id, qty)
    if not id or not qty or qty <= 0 then return false end
    local key = kind .. id
    live[key] = (live[key] or 0) + qty
    return true
  end
  local items, currencies = GetNumQuestItems(), GetNumQuestCurrencies()
  if not (items and currencies) then return false end
  for i = 1, items do
    local link = GetQuestItemLink("required", i)
    local _, _, qty = GetQuestItemInfo("required", i)
    if not add("i", link and tonumber(link:match("item:(%d+)")), qty) then return false end
  end
  for i = 1, currencies do
    local c = C_QuestOffer.GetQuestRequiredCurrencyInfo(i)
    if not c or not add("c", c.currencyID, c.requiredAmount) then return false end
  end
  local starter = r.by.starter and "i" .. r.by.starter
  for key, qty in pairs(s.kept) do
    -- A starter already used to accept the quest need not be paid again.
    if live[key] ~= qty and not (key == starter and qty == 1 and not live[key]) then return false end
    live[key] = nil
  end
  return not next(live)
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
  return visible(QuestFrameRewardPanel) and GetQuestID() == r.by.quest and GetNumQuestChoices() == 0
    and (currentProgress(s, r.by.quest) or knownCost(s, r))
end

local function ask(s, event, action)
  return function()
    local request = { step = s, event = event }
    questAction = request
    if action then action() end
    ns.RefreshStep()
    C_Timer.After(ns.ANSWER, function()
      if questAction ~= request then return end
      questAction, progress = nil, nil
      ns.Deliveries.Refuse(s, request.reason or "The game did not confirm the quest action")
    end)
  end
end

local function counts(costs)
  if not costs then return end
  local out = {}
  for _, cost in ipairs(costs) do
    local id = tonumber(cost.key:match("^i(%d+)$"))
    if not (id and cost.qty) then return end
    out[id] = (out[id] or 0) + cost.qty
  end
  return out
end

local function held(costs)
  for id, n in pairs(costs) do if ns.Bags(id) < n then return false end end
  return true
end

local function itemStep(s, r)
  local gains = counts(r.gives)
  if not gains or not next(gains) then return step("The result of this item use is not known") end
  local offer = step("Use " .. ns.Name(r.by.use))
  offer.skip = ns.Deliveries.SkipItem()
  offer.item = r.by.use
  offer.used = function()
    local targets = {}
    for id, n in pairs(gains) do targets[id] = ns.Bags(id) + n end
    local use = { step = s, targets = targets }
    pending = use
    ns.RefreshStep()
    Stop.CheckUse()
    C_Timer.After(ns.ANSWER, function()
      if pending ~= use then return end
      pending = nil
      ns.Deliveries.Refuse(s, use.reason or "The game did not confirm the item use")
    end)
  end
  return offer
end

function Stop.CheckUse()
  local use = pending
  if not use then return end
  for id, n in pairs(use.targets) do
    if ns.Bags(id) < n then return end
  end
  pending = nil
  ns.Deliveries.Finish(use.step)
end

function Stop.Step()
  local D = ns.Deliveries
  if not D.Ready() then progress = nil return end
  local s, r = D.Next()
  currentProgress(s, (visible(QuestFrameProgressPanel) or visible(QuestFrameRewardPanel)) and GetQuestID())
  if s.refused then progress = nil return end
  if r and r.by.vendor then return ns.Merchant.Delivery(s, r) end
  if pending and pending.step == s then return step("Waiting for the game to confirm the item use...") end
  if questAction and questAction.step == s then return step("Waiting for the game's quest window...") end
  if r and r.by.use then
    local costs = counts(r.takes and r.takes[s.alt])
    if not (costs and costs[r.by.use]) then return step("The cost of this item use is not known") end
    if not held(costs) then return end
    for i, alt in ipairs(r.takes) do
      if i ~= s.alt then
        local other = counts(alt)
        if not other then return step("The cost of another item use is not known") end
        if held(other) then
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
  if not (visible(QuestFrameProgressPanel) or visible(QuestFrameRewardPanel) or visible(QuestFrameDetailPanel))
    or GetQuestID() ~= r.by.quest then
    if not (r.by.starter and not C_QuestLog.IsOnQuest(r.by.quest)) then return end
    local costs = counts(r.takes and r.takes[s.alt])
    if not (costs and costs[r.by.starter]) then return end
    if not held(costs) then return end
    local offer = step("Use " .. ns.Name(r.by.starter) .. " to start the quest")
    offer.skip = D.SkipItem()
    local wait = ask(s, "QUEST_DETAIL")
    offer.item = r.by.starter
    offer.used = function()
      if not (visible(QuestFrameDetailPanel) and GetQuestID() == r.by.quest) and not C_QuestLog.IsOnQuest(r.by.quest) then wait() end
    end
    return offer
  end
  local title = GetTitleText()
  if visible(QuestFrameDetailPanel) then
    return step(ACCEPT .. " " .. title, ask(s, "QUEST_ACCEPTED", QuestDetailAcceptButton_OnClick))
  end
  if visible(QuestFrameRewardPanel) then
    if GetNumQuestChoices() ~= 0 then return step("Choose your reward for " .. title) end
    if not noRewardDecision(s, r) then return step("Review the cost of " .. title .. " in the quest window") end
    return step(COMPLETE_QUEST .. " " .. title, ask(s, "QUEST_TURNED_IN", QuestRewardCompleteButton_OnClick))
  end
  if not IsQuestCompletable() then progress = nil return step("The game is not ready to complete " .. title) end
  if not rememberProgress(s, r) then return step("Review the cost of " .. title .. " in the quest window") end
  return step(CONTINUE .. " " .. title, function()
    if visible(QuestFrameProgressPanel) and GetQuestID() == r.by.quest and rememberProgress(s, r) then
      ask(s, "QUEST_COMPLETE", QuestProgressCompleteButton_OnClick)()
    end
  end)
end

function Stop.Away()
  local D = ns.Deliveries
  if not D.Ready() then return end
  local s, r = D.Next()
  local _, why = D.Shortages(ns.Owned)
  if why then return end
  if not s.refused and r and r.by.vendor and r.place then
    local near = ns.Nearest(r.place)
    if near and not (ns.at.merchant and ns.AtStopNPC(near)) then
      return ns.Merchant.Go("delivery", "Buy " .. ns.Name(r.by.item) .. " from " .. near.name, near, nil, D.SkipItem())
    end
  end
  if s.refused or not (r and r.by.quest and r.place) then return end
  local near = ns.Nearest(r.place)
  if near then return ns.Core.Go("delivery", "Deliver your goods to " .. near.name, near, nil, D.SkipItem()) end
end

function Stop.Refused()
  local D = ns.Deliveries
  if not D.Ready() then return end
  local s = D.Next()
  if s and s.refused then return step(s.refused, ns.Core.NewPlan, "Delivery waits for the next scan. Click to look for other work now") end
  local _, why = D.Shortages(ns.Owned)
  if why then return step(why, ns.Core.NewPlan, "Delivery waits for a price. Click to look for other work now") end
end

local function answered(event, id)
  local D = ns.Deliveries
  local s, r = D.Next()
  if not (r and r.by.quest == id) then return end
  if questAction and questAction.step == s and questAction.event == event then
    if event == "QUEST_COMPLETE" and D.Ready() and noRewardDecision(s, r) then
      questAction.event = "QUEST_TURNED_IN"
      QuestRewardCompleteButton_OnClick()
    else questAction = nil end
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
  if not visible(QuestFrameProgressPanel) then return end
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
  if questAction and D.Quest(questAction.step) == id then questAction = nil end
  D.TurnedIn(id, xp, copper)
end)
ns.On("UI_ERROR_MESSAGE", function(_, reason)
  local request = questAction or pending
  if request then request.reason = reason end
end)
ns.On("QUEST_LOG_UPDATE QUEST_PROGRESS QUEST_FINISHED QUEST_ITEM_UPDATE", function()
  if ns.Deliveries.Active() then ns.RefreshStep() end
end)
ns.On("BAG_UPDATE_DELAYED", Stop.CheckUse)
