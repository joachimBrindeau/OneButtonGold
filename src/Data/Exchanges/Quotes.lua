-- Prices exchanges using the facts we have today.
local _, ns = ...
local X, P = ns.Exchanges, ns.Planner

function X.Open(r, earnStanding)
  local l = r.limits or {}
  for _, gate in ipairs({ "min", "max" }) do
    local limit = l[gate]
    if limit then
      local key = "f" .. limit[1]
      local held = ns.Sources.Have(key)
      if held == nil or limit[2] == nil then return false, "Unknown standing for " .. ns.Sources.BalanceName(key) end
      if gate == "min" and held < limit[2] and not earnStanding or gate == "max" and held >= limit[2] then
        return false, "Standing requirement for " .. ns.Sources.BalanceName(key)
      end
    end
  end
  local level = ns.Sources.LacksLevel(l.level)
  if level then return false, "Needs " .. level:lower() end
  local some, all = false, true
  for _, id in ipairs(l.before or {}) do
    local done = C_QuestLog.IsQuestFlaggedCompleted(id)
    some, all = some or done, all and done
  end
  if not (all or l.any and some) then return false, "Earlier quest required" end
  return true
end

function X.Left(r)
  local l = r.limits or {}
  if l.once or l.daily or l.weekly then return C_QuestLog.IsQuestFlaggedCompleted(r.by.quest) and 0 or 1 end
  return math.huge
end

function X.Room(key)
  local id = tonumber(key:match("^c(%d+)$"))
  if not id then return math.huge end
  local info = C_CurrencyInfo.GetCurrencyInfo(id)
  if not info or not info.maxQuantity then return 0, "Unknown cap for " .. ns.Sources.BalanceName(key) end
  if info.maxQuantity == 0 then return math.huge end
  local used = info.quantity
  if info.useTotalEarnedForMaxQty then used = info.totalEarned end
  if used == nil then return 0, "Unknown cap for " .. ns.Sources.BalanceName(key) end
  return math.max(0, info.maxQuantity - used), nil, info.useTotalEarnedForMaxQty
end

function X.Seconds(r, place)
  if r.by.use then return ns.Time.Pace("vendor") end
  place = place or r.place and ns.Nearest(r.place)
  local pace = ns.Time.Pace(r.by.vendor and "vendor" or "delivery")
  if place and pace then return pace + ns.Time.Rough(ns.Here(), place) end
end

function X.Quote(wage, owned, profile)
  local cache, held = {}, {}
  local function have(key)
    if held[key] == nil then
      local id = tonumber(key:match("^i(%d+)$"))
      local count
      if id and owned then count = owned(id) else count = ns.Sources.Have(key) end
      held[key] = count or false
    end
    if held[key] ~= false then return held[key] end
  end
  local pricing
  local env = { giving = X.Giving, open = X.Open, left = X.Left, room = X.Room,
    exchangeTime = X.Seconds, wage = wage, profile = profile, depth = P.MAX_DEPTH, pause = ns.Pause,
    name = function(key) return ns.Sources.BalanceName(key) end }
  return function(targets, available)
    local missing = X.Missing()
    if missing then return nil, "Needs " .. missing end
    if not X.Ready() then return nil, "Exchange facts are loading" end
    if not pricing then
      local S = ns.Sources
      env.vendor, env.price, env.seconds = S.VendorPrice, S.Price, S.CastTime
      env.recipes, env.skip = S.Recipes(), ns.db.never
      env.missingTools = S.MissingTools
      pricing = true
    end
    available = available or have
    local keys = {}
    for i, t in ipairs(targets) do keys[i] = t.key .. ":" .. t.qty .. ":" .. (t.held or 0) end
    local key = table.concat(keys, ",")
    local saved = cache[key]
    if saved then
      local same = true
      for k, n in pairs(saved.balances) do
        if (available(k) or false) ~= n then same = false break end
      end
      if same then return saved.chain, saved.why end
    end
    local balances = {}
    local function read(k)
      if balances[k] == nil then balances[k] = available(k) or false end
      if balances[k] ~= false then return balances[k] end
    end
    local chain, why = P.Earn(targets, setmetatable({ have = read }, { __index = env }))
    cache[key] = { balances = balances, chain = chain, why = why }
    return chain, why
  end, have
end
