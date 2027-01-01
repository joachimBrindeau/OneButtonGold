-- Simulates time progression through the game timer queue.
local G = ...

-- A turn uses a snapshot: timers started by callbacks wait for the next turn.
local function advance(matches)
  G.turn = G.turn + 1
  local due = {}
  for _, t in ipairs(G.tickers) do if not t.dead and matches(t.every) then due[#due + 1] = t end end
  for _, t in ipairs(due) do t.f(t) end
  if G.draw then G.draw() end
  return #due
end

local function mail(every) return every < 1 end
local function auction(every) return every == 0 or every >= 1 end
local function items(every) return every == 0.25 end
local function frame(every) return every == 0 end
function G.tick() return advance(mail) end
function G.second() advance(auction) end
function G.retry() advance(items) end
function G.frameEnds(times) for _ = 1, times or 1 do advance(frame) end end
-- Long work goes on: a frame, then another look at what still loads, so many times.
function G.settle(times) for _ = 1, times do G.frameEnds() G.retry() end end

return function()
  G.turn = 0
  GetTime = function() return G.clock + G.turn / 1000 end -- the game keeps it the same during a frame
  G.lag, G.spent = 0, 0 -- lag: the ms that pass each time the addon looks at the clock
  debugprofilestop = function() G.spent = G.spent + G.lag return G.spent end
  G.ms = 0 -- since the last whole second of G.clock
  GetTimePreciseSec = function() return G.clock + G.ms / 1000 end
  local heard = {} -- by event: what listens, by owner
  EventRegistry = {
    RegisterCallback = function(_, event, fn, owner) heard[event] = heard[event] or {} heard[event][owner] = fn end,
    TriggerEvent = function(_, event, ...) for owner, fn in pairs(heard[event] or {}) do fn(owner, ...) end end,
  }
  G.profiling, G.metrics = true, {} -- by metric: what the game measured for the addon
  C_AddOnProfiler = {
    IsEnabled = function() return G.profiling end,
    GetAddOnMetric = function(name, metric) assert(name == "OneButtonGold") return G.metrics[metric] or 0 end,
  }
  UpdateAddOnMemoryUsage = function() G.memory = G.memoryNow end
  GetAddOnMemoryUsage = function(name) assert(name == "OneButtonGold") return G.memory or 0 end
  C_Timer = { NewTicker = function(every, f)
    local t = { f = f, every = every }
    t.Cancel = function() t.dead = true end
    G.tickers[#G.tickers + 1] = t
    return t
  end, NewTimer = function(delay, f) return C_Timer.NewTicker(delay, function(t) t.dead = true f() end) end }
  C_Timer.After = function(delay, f) C_Timer.NewTimer(delay, f) end
end
