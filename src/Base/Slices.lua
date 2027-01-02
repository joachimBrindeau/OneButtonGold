-- Spreads long work over many frames.
local _, ns = ...

-- Runs a part each frame, up to each coroutine.yield, which may give the seconds to wait. done(ok): whether it worked. An error is shown after it.
-- kind: a name for its time, which is announced at the end as OneButtonGold.Run. Nil when there is nothing to do.
-- In seconds: work, loading (the waits it asked for), frames (waiting for the next one), and longest, its longest part.
-- stale: optional, tells that nobody needs the work any more. It then stops, without done.
-- ms of a frame for all work together, so that the game never freezes. Least in a fight, most while the player stands still:
-- a frame that takes longer shows less then, and a plan is there much sooner.
local FIGHT, MOVING, STILL = 5, 10, 15
local frame, began, share -- the frame that last did some work, when it began to, and what it may take
local function usedUp() return debugprofilestop() - began > share end
function ns.Sliced(kind, run, done, stale)
  local work = coroutine.create(run)
  local time = { kind = kind, work = 0, loading = 0, frames = 0, parts = 0, longest = 0 }
  local at, waits = GetTimePreciseSec(), "frames"
  local function count(what)
    local now = GetTimePreciseSec()
    local spent = now - at
    time[what], at = time[what] + spent, now
    return spent
  end
  local function part()
    if stale and stale() then return end
    count(waits)
    if frame ~= GetTime() then
      frame, began, share = GetTime(), debugprofilestop(), InCombatLockdown() and FIGHT or IsPlayerMoving() and MOVING or STILL
    elseif usedUp() then -- by other work: it is our turn in a later frame
      waits = "frames"
      return C_Timer.After(0, part)
    end
    local ok, why = coroutine.resume(work)
    time.longest, time.parts = math.max(time.longest, count("work")), time.parts + 1
    if ok and coroutine.status(work) ~= "dead" then
      waits = tonumber(why) and "loading" or "frames"
      return C_Timer.After(tonumber(why) or 0, part)
    end
    time.total = time.work + time.loading + time.frames
    if kind then EventRegistry:TriggerEvent("OneButtonGold.Run", time) end
    done(ok)
    if not ok then CallErrorHandler(why) end
  end
  part()
end
-- For long work: goes on in the next frame once the share of this one is used up.
function ns.Pause() if coroutine.running() and usedUp() then coroutine.yield() end end
