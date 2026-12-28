-- Keeps the prices our scans found, per market.
local _, ns = ...

local KEEP = 21 -- days of prices to keep
local FIRST = time({ year = 2020, month = 1, day = 1, hour = 0 }) -- days start at midnight. Saved prices count from here
local function today() return math.floor((time() - FIRST) / 86400) end

-- The Auction House is shared by all realms with the same rules, one for each faction. The game has no name for it.
local function marketName()
  local function rule(name) return C_GameRules.IsGameRuleActive(Enum.GameRule[name]) end
  local pvp, rp = rule("PvPRuleset"), rule("RPRuleset")
  local rules = pvp and rp and "RPPvP" or pvp and "PvP" or rp and "RP" or rule("HardcoreRuleset") and "HC" or "PvE"
  return rules .. " " .. UnitFactionGroup("player")
end

ns.On("PLAYER_LOGIN", function()
  local db = ns.db
  ns.market = marketName()
  db.sales[ns.market] = db.sales[ns.market] or {}
  db.prices[ns.market] = db.prices[ns.market] or {}
end)

-- The lowest price in a scan, and how many were listed.
function ns.Sources.Seen(id, price, listed)
  local prices, day = ns.db.prices[ns.market], today()
  local seen = prices[id] or { lows = {} }
  prices[id] = seen
  seen.listed = math.max(seen.day == day and seen.listed or 0, listed)
  seen.now, seen.day, seen.lows[day] = price, day, math.min(seen.lows[day] or price, price)
  for old in pairs(seen.lows) do if old <= day - KEEP then seen.lows[old] = nil end end
end

-- The last price, how many were listed, and the lowest price of each day. Nil when not seen since yesterday: then it means nothing.
function ns.Sources.History(id)
  local seen = ns.db.prices[ns.market][id]
  if not seen or today() - seen.day > 1 then return end
  local lows = {}
  for _, low in pairs(seen.lows) do lows[#lows + 1] = low end
  return seen.now, seen.listed, lows
end

-- Goods that nobody has sold for a while only take space.
function ns.Sources.Prune()
  local prices = ns.db.prices[ns.market]
  for id, seen in pairs(prices) do if seen.day <= today() - KEEP then prices[id] = nil end end
end
