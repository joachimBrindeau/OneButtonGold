-- Spreads long work over many frames.
local _, ns = ...

-- Runs a part each frame, up to each coroutine.yield, which may give the seconds to wait. done(ok, why): why it failed.
local began -- when the part of this frame did
function ns.Sliced(run, done)
  local work = coroutine.create(run)
  local function part()
    began = debugprofilestop()
    local ok, why = coroutine.resume(work)
    if ok and coroutine.status(work) ~= "dead" then return C_Timer.After(tonumber(why) or 0, part) end
    done(ok, why)
  end
  part()
end
-- For long work: goes on in the next frame once it took 5 ms of this one, so that the game never freezes.
function ns.Pause() if coroutine.running() and debugprofilestop() - began > 5 then coroutine.yield() end end
