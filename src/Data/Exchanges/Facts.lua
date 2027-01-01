-- Builds the exchange store from the sources that own each fact.
local _, ns = ...
local X = ns.Exchanges
local started, ready
local listeners = {}

function X.Missing()
  if not ns.HasAllTheThings() then return "AllTheThings" end
  if not ns.HasQuestie() then return "QuestieDB" end
end

function X.Ready() return ready == true end
function X.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed()
  for _, fn in ipairs(listeners) do fn() end
  ns.Refresh()
end

local function join(r)
  local q = ns.QuestieExchange(r.by.quest)
  if not q then return end
  for field, value in pairs(q.limits) do r.limits[field] = value end
  r.place, r.gives = q.place, q.gives
  return true
end

local function built()
  local ids = {}
  X.Each(function(r) if r.by.quest then ids[#ids + 1] = r.by.quest end end)
  table.sort(ids)
  changed()
  ns.ReadQuestRewards(ids, function(id, rewards)
    local r = X.OfQuest(id)
    if not r or not rewards[1] then return end
    r.gives = r.gives or {}
    tAppendAll(r.gives, rewards)
    X.Add(r) -- lists it under the new balances too
  end, function() ready = true changed() end)
end

local function start()
  if started or not ns.db or X.Missing() or not ns.ATTExchangesReady() then return end
  started = true
  ns.Sliced("exchanges", function()
    ns.EachATTExchange(function(r)
      if r.by.quest and not join(r) then return end
      if r.by.use then
        r.takes = X.UseTakes(r.by.use)
        if not r.takes then return end
      end
      X.Add(r)
    end)
  end, function(ok, why)
    if ok then built() else X.Clear() error(why) end
  end)
end

ns.ATTExchangesCached = start
ns.On("PLAYER_LOGIN", start)
