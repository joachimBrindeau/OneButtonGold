-- Measures how long each click takes until the button no longer waits. /gold times tells it, with the time of work in the
-- background (ns.Sliced) and what the game measured itself. Kept until a /reload.
local addon, ns = ...

-- By kind, each a list of times in seconds. They are announced, so that another addon can hear them too.
local clicks = {} -- by kind of step: { ours, game, throttle, total }
local runs = {} -- by kind of work, see ns.Sliced
local answers = {} -- by kind of request: { total, together }. together: how many of its kind were on their way when it was sent
local function keep(times, time)
  times[time.kind] = times[time.kind] or {}
  table.insert(times[time.kind], time)
end
EventRegistry:RegisterCallback("OneButtonGold.Click", keep, clicks)
EventRegistry:RegisterCallback("OneButtonGold.Run", keep, runs)
EventRegistry:RegisterCallback("OneButtonGold.Answer", keep, answers)

local click -- the one being timed: { kind, ours, game, throttle, at, why }. why: what the time since at is spent on
local shown -- the step on the button

-- What we wait for now: our own code and timers, the Auction House throttle, or else the game's answer.
local function reason()
  if not (shown and shown.waits) then return "ours" end
  local ours = shown.ours
  if type(ours) == "function" then ours = ours() end
  return ours and "ours" or ns.at.ah and ns.Auction.HeldUp() and "throttle" or "game"
end

local function turn(why)
  if not click then return end
  local now = GetTimePreciseSec()
  click[click.why] = click[click.why] + now - click.at
  click.at, click.why = now, why
end

local function finish()
  if not click or shown and shown.waits or ns.Settling() or ns.Redrawing() then return end
  turn("ours")
  local done = click
  click = nil
  done.total = done.ours + done.game + done.throttle
  EventRegistry:TriggerEvent("OneButtonGold.Click", done)
end
-- On the next frame: only then the player sees the button, with the lists drawn too.
local finishSoon = ns.Once(finish)

-- Before a click does its work. A step that waits is no click, and its time goes on.
function ns.UI.TimeClick(step)
  finish() -- a click before the next frame
  click = { kind = step.phase, ours = 0, game = 0, throttle = 0, at = GetTimePreciseSec(), why = "ours" }
  finishSoon()
end
-- The click did nothing, or the window closed.
function ns.UI.DropClick() click = nil end
-- Our code runs from here, until the button is drawn.
function ns.UI.TimeWork() turn("ours") end
function ns.UI.TimeStep(step)
  shown = step or shown
  turn(reason())
  if click and not shown.waits then finishSoon() end
end

-- These can change what we wait for without a redraw.
ns.On("AUCTION_HOUSE_THROTTLED_MESSAGE_SENT AUCTION_HOUSE_THROTTLED_SYSTEM_READY OWNED_AUCTIONS_UPDATED", function() turn(reason()) end)

---------------------------------------------------------------- how long the game takes to answer
-- Every request counts, also those made by hand. An answer that names nothing is for the oldest one.
local sent = {} -- by kind, oldest first: { kind, key, at, together } each
local function ask(kind, key)
  local list = sent[kind] or {}
  sent[kind] = list
  for _, r in ipairs(list) do if key and r.key == key then return end end -- asked again: the wait began with the first
  list[#list + 1] = { kind = kind, key = key, at = GetTimePreciseSec(), together = #list + 1 }
  return list[#list]
end
local function done(list, i)
  local r = table.remove(list, i)
  r.total = GetTimePreciseSec() - r.at
  EventRegistry:TriggerEvent("OneButtonGold.Answer", r)
end
local function answered(kind, key)
  for i, r in ipairs(sent[kind] or {}) do
    if not key or r.key == key then return done(sent[kind], i) end
  end
end
local function follow(kind, calls, events)
  for call in calls:gmatch("%S+") do hooksecurefunc(C_AuctionHouse, call, function() ask(kind) end) end
  ns.On(events, function() answered(kind) end)
end
follow("quote", "StartCommoditiesPurchase", "COMMODITY_PRICE_UPDATED COMMODITY_PRICE_UNAVAILABLE")
follow("purchase", "ConfirmCommoditiesPurchase", "COMMODITY_PURCHASE_SUCCEEDED COMMODITY_PURCHASE_FAILED")
follow("post", "PostCommodity PostItem", "AUCTION_HOUSE_AUCTION_CREATED AUCTION_HOUSE_POST_ERROR")
follow("cancel", "CancelAuction", "AUCTION_CANCELED")
follow("count", "QueryOwnedAuctions", "OWNED_AUCTIONS_UPDATED")
for _, call in ipairs({ "SendSearchQuery", "SendSellSearchQuery" }) do
  hooksecurefunc(C_AuctionHouse, call, function(key) ask("price", key.itemID) end)
end
ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(id) answered("price", id) end)
ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(key) answered("price", key.itemID) end)
-- The player had to confirm a post first: that time is his.
for _, call in ipairs({ "ConfirmPostCommodity", "ConfirmPostItem" }) do
  hooksecurefunc(C_AuctionHouse, call, function()
    local list = sent.post or {}
    if list[1] then list[#list].at = GetTimePreciseSec() end
  end)
end
ns.On("AUCTION_HOUSE_SHOW_ERROR", function() sent.cancel = nil end) -- maybe a refusal, and it does not say of which
ns.On("AUCTION_HOUSE_CLOSED", function() sent = { vendor = sent.vendor } end) -- these answers may never be told

-- Vendor goods are answered by the bags: only once all of a purchase came. bags: how many there are by then.
hooksecurefunc("BuyMerchantItem", function(slot, qty)
  local id = ns.at.merchant and GetMerchantItemID(slot)
  if not id then return end
  local before = ns.Bags(id)
  for _, r in ipairs(sent.vendor or {}) do if r.id == id then before = math.max(before, r.bags) end end
  local r = ask("vendor")
  r.id, r.bags = id, before + (qty or C_MerchantFrame.GetItemInfo(slot).stackCount)
end)
ns.On("BAG_UPDATE_DELAYED", function()
  local list = sent.vendor or {}
  for i = #list, 1, -1 do
    if ns.Bags(list[i].id) >= list[i].bags then done(list, i) end
  end
end)

local function answerParts(t) return t.together > 1 and ("%d at once"):format(t.together) or "alone" end
-- How many were on their way at once, and what got no answer: told apart, as these are in no time above.
local function tellRequests()
  for kind, list in pairs(answers) do
    local most = 0
    for _, r in ipairs(list) do most = math.max(most, r.together) end
    if most > 1 then ns.Say(("%s: up to %d at once were answered."):format(kind, most)) end
  end
  for kind, list in pairs(sent) do
    if list[1] then ns.Say(("%s: %d without an answer until now."):format(kind, #list)) end
  end
end

local function clickParts(t) return ("ours %.2f, game %.2f, throttle %.2f"):format(t.ours, t.game, t.throttle) end
local function runParts(t)
  return ("work %.2f, loading %.2f, frames %.2f; %s, longest %d ms"):format(t.work, t.loading, t.frames, ns.Many(t.parts, "part"), t.longest * 1000 + 0.5)
end
-- The typical one is a real one, the middle one, so that its parts add up.
local function tell(times, what, parts)
  local kinds = {}
  for kind in pairs(times) do kinds[#kinds + 1] = kind end
  table.sort(kinds)
  if not kinds[1] then return ns.Say("No " .. what .. "s timed yet.") end
  local function split(t) return ("%.2f s (%s)"):format(t.total, parts(t)) end
  for _, kind in ipairs(kinds) do
    local list = {}
    for i, t in ipairs(times[kind]) do list[i] = t end
    table.sort(list, function(a, b) return a.total < b.total end)
    ns.Say(("%s: %s, typical %s, slowest %s"):format(kind, ns.Many(#list, what), split(list[math.ceil(#list / 2)]), split(list[#list])))
  end
end
-- What the game measured. Its averages, peak and counts are its own: they do not start again with ours.
local function tellGame()
  local M = Enum.AddOnProfilerMetric
  local function metric(which) return C_AddOnProfiler.GetAddOnMetric(addon, which) end
  if C_AddOnProfiler.IsEnabled() then
    ns.Say(("Per frame: %.2f ms lately, %.2f ms on average, %d ms at most since the game started."):format(
      metric(M.RecentAverageTime), metric(M.SessionAverageTime), metric(M.PeakTime)))
    ns.Say(("Slow frames: %d over 50 ms, %d over 100 ms, %d over 500 ms."):format(
      metric(M.CountTimeOver50Ms), metric(M.CountTimeOver100Ms), metric(M.CountTimeOver500Ms)))
  else ns.Say("The game's profiler is off, so the time per frame is unknown.") end
  UpdateAddOnMemoryUsage()
  ns.Say(("Memory: %.1f MB."):format(GetAddOnMemoryUsage(addon) / 1024))
end
function ns.UI.SayTimes()
  tell(clicks, "click", clickParts)
  tell(runs, "run", runParts)
  tell(answers, "answer", answerParts)
  tellRequests()
  tellGame()
end
