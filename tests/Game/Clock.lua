-- Simulates time progression through the game timer queue.
local G = ...

-- One turn of the mailbox timers.
function G.tick()
  local due = {}
  for _, t in ipairs(G.tickers) do if not t.dead and t.every < 1 then due[#due + 1] = t end end
  for _, t in ipairs(due) do t.f(t) end
  return #due
end
-- One second passes: the Auction House looks again.
function G.second()
  local due = {} -- not the timers these start: those wait their own second
  for _, t in ipairs(G.tickers) do if not t.dead and (t.every == 0 or t.every >= 1) then due[#due + 1] = t end end
  for _, t in ipairs(due) do t.f(t) end
end
-- The plan looks again whether its items are loaded.
function G.retry()
  local due = {}
  for _, t in ipairs(G.tickers) do if not t.dead and t.every == 0.25 then due[#due + 1] = t end end
  for _, t in ipairs(due) do t.f(t) end
end
-- The next frame begins.
function G.frameEnds()
  local due = {}
  for _, t in ipairs(G.tickers) do if not t.dead and t.every == 0 then due[#due + 1] = t end end
  for _, t in ipairs(due) do t.f(t) end
end

return function()
  C_Timer = { NewTicker = function(every, f)
    local t = { f = f, every = every }
    t.Cancel = function() t.dead = true end
    G.tickers[#G.tickers + 1] = t
    return t
  end, After = function(delay, f) G.tickers[#G.tickers + 1] = { every = delay, f = function(t) t.dead = true f() end } end }
end
