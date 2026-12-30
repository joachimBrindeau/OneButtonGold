-- Measures how long each click takes until the button no longer waits. Kept until a /reload, told by /gold times.
local _, ns = ...

local times = {} -- by kind of step: a list of { ours, game, throttle, total }, in seconds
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
  click.total = click.ours + click.game + click.throttle
  times[click.kind] = times[click.kind] or {}
  table.insert(times[click.kind], click)
  click = nil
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

local function split(t)
  return ("%.2f s (ours %.2f, game %.2f, throttle %.2f)"):format(t.total, t.ours, t.game, t.throttle)
end
-- The typical one is a real click, the middle one, so that its parts add up.
function ns.UI.SayTimes()
  local kinds = {}
  for kind in pairs(times) do kinds[#kinds + 1] = kind end
  table.sort(kinds)
  if not kinds[1] then return ns.Say("No clicks timed yet.") end
  for _, kind in ipairs(kinds) do
    local list = {}
    for i, t in ipairs(times[kind]) do list[i] = t end
    table.sort(list, function(a, b) return a.total < b.total end)
    ns.Say(("%s: %s, typical %s, slowest %s"):format(kind, ns.Many(#list, "click"), split(list[math.ceil(#list / 2)]), split(list[#list])))
  end
end
