-- Carries out the next exchange with the game's own controls.
local _, ns = ...
local D, Stop = ns.Deliveries, {}
ns.Delivery = Stop
local pending, questAction

local function step(text, run, about) return ns.Step("delivery", text, run, about) end

local function visible(panel) return panel and panel:IsVisible() end

local function noRewardDecision()
  return visible(QuestFrameRewardPanel) and GetNumQuestChoices() == 0 and GetQuestMoneyToGet() == 0
end

local function ask(s, event, action)
  return function()
    local request = { step = s, event = event }
    questAction = request
    if action then action() end
    ns.RefreshStep()
    C_Timer.After(ns.ANSWER, function()
      if questAction ~= request then return end
      questAction = nil
      D.Refuse(s, "The game did not confirm the quest action")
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

local function itemStep(s, r, costs)
  local gains = counts(r.gives)
  if not gains or not next(gains) then return step("The result of this item use is not known") end
  local targets = {}
  for id, n in pairs(costs) do targets[id] = ns.Bags(id) - n end
  for id, n in pairs(gains) do targets[id] = (targets[id] or ns.Bags(id)) + n end
  local offer = step("Use " .. ns.Name(r.by.use))
  offer.item = r.by.use
  offer.used = function()
    local use = { step = s, targets = targets, gains = gains }
    pending = use
    ns.RefreshStep()
    Stop.CheckUse()
    C_Timer.After(ns.ANSWER, function()
      if pending ~= use then return end
      pending = nil
      D.Refuse(s, "The game did not confirm the item use")
    end)
  end
  return offer
end

function Stop.CheckUse()
  local use = pending
  if not use then return end
  for id, n in pairs(use.targets) do
    local have = ns.Bags(id)
    if use.gains[id] and have < n or not use.gains[id] and have > n then return end
  end
  pending = nil
  D.Finish(use.step)
end

function Stop.Step()
  if not D.Ready() then return end
  local s, r = D.Next()
  if s and s.refused then return step(s.refused, nil, "Try again after the next scan") end
  if pending and pending.step == s then return step("Waiting for the game to confirm the item use...") end
  if questAction and questAction.step == s then return step("Waiting for the game's quest window...") end
  if r and r.by.use then
    local costs = counts(r.takes and r.takes[s.alt])
    if not (costs and costs[r.by.use]) then return step("The cost of this item use is not known") end
    if not held(costs) then return end
    for i, alt in ipairs(r.takes) do
      if i ~= s.alt then
        local other = counts(alt)
        if not other or held(other) then return step("The game could use a different set of goods") end
      end
    end
    return itemStep(s, r, costs)
  end
  if not (r and r.by.quest) then return end
  if not (visible(QuestFrameProgressPanel) or visible(QuestFrameRewardPanel) or visible(QuestFrameDetailPanel))
    or GetQuestID() ~= r.by.quest then
    if not (r.by.starter and not C_QuestLog.IsOnQuest(r.by.quest)) then return end
    local costs = counts(r.takes and r.takes[s.alt])
    if not (costs and costs[r.by.starter]) then return end
    if not held(costs) then return end
    local offer = step("Use " .. ns.Name(r.by.starter) .. " to start the quest")
    local wait = ask(s, "QUEST_DETAIL")
    offer.item = r.by.starter
    offer.used = function()
      if not (visible(QuestFrameDetailPanel) and GetQuestID() == r.by.quest) and not C_QuestLog.IsOnQuest(r.by.quest) then wait() end
    end
    return offer
  end
  local title = GetTitleText()
  if visible(QuestFrameDetailPanel) then
    return step("Accept " .. title, ask(s, "QUEST_ACCEPTED", QuestDetailAcceptButton_OnClick))
  end
  if visible(QuestFrameRewardPanel) then
    if GetNumQuestChoices() ~= 0 then return step("Choose your reward for " .. title) end
    if not noRewardDecision() then return step("Review the cost of " .. title .. " in the quest window") end
    return step("Finish " .. title, ask(s, "QUEST_TURNED_IN", QuestRewardCompleteButton_OnClick))
  end
  if not IsQuestCompletable() then return step("The game is not ready to complete " .. title) end
  return step("Turn in " .. title, ask(s, "QUEST_COMPLETE", QuestProgressCompleteButton_OnClick))
end

function Stop.Away()
  if not D.Ready() then return end
  local _, r = D.Next()
  if not (r and r.by.quest and r.place) then return end
  local near = ns.Nearest(r.place)
  if near then return ns.Core.Go("delivery", "Deliver your goods to " .. near.name, near) end
end

local function answered(event, id)
  local s, r = D.Next()
  if not (r and r.by.quest == id) then return end
  if questAction and questAction.step == s and questAction.event == event then
    if event == "QUEST_COMPLETE" and D.Ready() and noRewardDecision() then
      questAction.event = "QUEST_TURNED_IN"
      QuestRewardCompleteButton_OnClick()
    else questAction = nil end
  end
  ns.Refresh()
end
ns.On("QUEST_ACCEPTED", function(id) answered("QUEST_ACCEPTED", id) end)
ns.On("QUEST_DETAIL", function() answered("QUEST_DETAIL", GetQuestID()) end)
ns.On("QUEST_COMPLETE", function() answered("QUEST_COMPLETE", GetQuestID()) end)
ns.On("QUEST_TURNED_IN", function(id)
  local r = questAction and questAction.step.record
  if r and r.by.quest == id then questAction = nil end
  D.TurnedIn(id)
  ns.Refresh()
end)
ns.On("UI_ERROR_MESSAGE", function(_, reason)
  local request = questAction or pending
  if not request then return end
  questAction, pending = nil, nil
  D.Refuse(request.step, reason)
end)
ns.On("QUEST_LOG_UPDATE QUEST_PROGRESS QUEST_FINISHED QUEST_ITEM_UPDATE", ns.Refresh)
ns.On("BAG_UPDATE_DELAYED", Stop.CheckUse)
