-- Measures how long each click takes until the button no longer waits. /gold times tells it, with the time of work in the
-- background (ns.Sliced) and what the game measured itself. Kept until a /reload.
local addon, ns = ...

-- By kind, each a list of times in seconds. They are announced, so that another addon can hear them too.
local clicks = {} -- by kind of step: { ours, game, throttle, total }
local runs = {} -- by kind of work, see ns.Sliced
local function keep(times, time)
  times[time.kind] = times[time.kind] or {}
  table.insert(times[time.kind], time)
end
EventRegistry:RegisterCallback("OneButtonGold.Click", keep, clicks)
EventRegistry:RegisterCallback("OneButtonGold.Run", keep, runs)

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
  tellGame()
end
