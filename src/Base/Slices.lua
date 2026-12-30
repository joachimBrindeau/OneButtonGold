-- Spreads long work over many frames.
local _, ns = ...

-- Runs a part each frame, up to each coroutine.yield, which may give the seconds to wait. done(ok, why): why it failed.
-- kind: a name for its time, which is announced at the end as OneButtonGold.Run. Nil when there is nothing to do.
-- In seconds: work, loading (the waits it asked for), frames (waiting for the next one), and longest, its longest part.
local began -- when the part of this frame did
function ns.Sliced(kind, run, done)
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
    count(waits)
    began = debugprofilestop()
    local ok, why = coroutine.resume(work)
    time.longest, time.parts = math.max(time.longest, count("work")), time.parts + 1
    if ok and coroutine.status(work) ~= "dead" then
      waits = tonumber(why) and "loading" or "frames"
      return C_Timer.After(tonumber(why) or 0, part)
    end
    time.total = time.work + time.loading + time.frames
    if kind then EventRegistry:TriggerEvent("OneButtonGold.Run", time) end
    done(ok, why)
  end
  part()
end
-- For long work: goes on in the next frame once it took 5 ms of this one, so that the game never freezes.
function ns.Pause() if coroutine.running() and debugprofilestop() - began > 5 then coroutine.yield() end end
