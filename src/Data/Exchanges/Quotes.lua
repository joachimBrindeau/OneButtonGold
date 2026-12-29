-- Prices exchanges using the facts we have today.
local _, ns = ...
local X, S, P = ns.Exchanges, ns.Sources, ns.Planner

function X.Open(r, earnStanding)
  local l = r.limits or {}
  for _, gate in ipairs({ "min", "max" }) do
    local limit = l[gate]
    if limit then
      local key = "f" .. limit[1]
      local held = S.Have(key)
      if held == nil or limit[2] == nil then return false, "Unknown standing for " .. key end
      if gate == "min" and held < limit[2] and not earnStanding or gate == "max" and held >= limit[2] then
        return false, "Standing requirement for " .. key
      end
    end
  end
  if l.level and UnitLevel("player") < l.level then return false, "Needs level " .. l.level end
  local some, all = false, true
  for _, id in ipairs(l.before or {}) do
    local done = C_QuestLog.IsQuestFlaggedCompleted(id)
    some, all = some or done, all and done
  end
  if not (all or l.any and some) then return false, "Earlier quest required" end
  return true
end

local function left(r)
  local l = r.limits or {}
  if l.once or l.daily or l.weekly then return C_QuestLog.IsQuestFlaggedCompleted(r.by.quest) and 0 or 1 end
  return math.huge
end

local function room(key)
  local id = tonumber(key:match("^c(%d+)$"))
  if not id then return math.huge end
  local info = C_CurrencyInfo.GetCurrencyInfo(id)
  if not info or not info.maxQuantity then return 0 end
  if info.maxQuantity == 0 then return math.huge end
  return math.max(0, info.maxQuantity - (info.useTotalEarnedForMaxQty and info.totalEarned or info.quantity))
end

local function price(id)
  local vendor, auction = S.VendorPrice(id), S.Price(id)
  if vendor and (not auction or vendor <= auction.now) then return vendor end
  return auction and auction.now
end

function X.Seconds(r, place)
  if r.by.use then return ns.Time.Pace("vendor") end
  place = place or r.place and ns.Nearest(r.place)
  local pace = ns.Time.Pace(r.by.vendor and "vendor" or "delivery")
  if place and pace then return pace + ns.Time.Rough(ns.Here(), place) end
end

function X.Quote(wage, owned)
  local cache, held = {}, {}
  local function have(key)
    if held[key] == nil then
      local id = tonumber(key:match("^i(%d+)$"))
      local count = id and owned and owned(id) or S.Have(key, true)
      held[key] = count or false
    end
    if held[key] ~= false then return held[key] end
  end
  local env = { giving = X.Giving, have = function(key) return have(key) or 0 end, price = price, open = X.Open, left = left, room = room,
    seconds = X.Seconds, wage = wage, depth = P.MAX_DEPTH, pause = ns.Pause }
  return function(targets)
    local missing = X.Missing()
    if missing then return nil, "Needs " .. missing end
    if not X.Ready() then return nil, "Exchange facts are loading" end
    local keys = {}
    for i, t in ipairs(targets) do keys[i] = t.key .. ":" .. t.qty .. ":" .. t.held end
    local key = table.concat(keys, ",")
    if not cache[key] then cache[key] = { P.Earn(targets, env) } end
    return unpack(cache[key], 1, 2)
  end, have
end
