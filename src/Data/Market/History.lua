-- Keeps the prices our scans found, per market.
local _, ns = ...

local KEEP = 21 -- days of prices to keep
local FIRST = time({ year = 2020, month = 1, day = 1, hour = 0 }) -- days start at midnight. Saved prices count from here
local function today() return math.floor((time() - FIRST) / 86400) end

ns.On("PLAYER_LOGIN", function()
  local prices = ns.db.prices
  prices[ns.market] = prices[ns.market] or {}
end)

-- The lowest price in a scan, and how many were listed.
function ns.Sources.Seen(id, price, listed)
  local prices, day = ns.db.prices[ns.market], today()
  local seen = prices[id] or { lows = {} }
  prices[id] = seen
  seen.listed = math.max(seen.day == day and seen.listed or 0, listed)
  seen.now, seen.day, seen.lows[day], seen.gone = price, day, math.min(seen.lows[day] or price, price), nil
  for old in pairs(seen.lows) do if old <= day - KEEP then seen.lows[old] = nil end end
end

-- A scan found none on sale. Its last price still tells what it sells for, but there is none to buy.
function ns.Sources.Gone(id)
  local seen = ns.db.prices[ns.market][id]
  if seen then seen.gone = true end
end
function ns.Sources.IsGone(id) return (ns.db.prices[ns.market][id] or {}).gone or false end

-- The last price, how many were listed, and the lowest price of each day. Nil when not seen since yesterday: then it means nothing.
function ns.Sources.History(id)
  local seen, day = ns.db.prices[ns.market][id], today()
  if not seen or day - seen.day > 1 then return end
  local lows = {}
  for old, low in pairs(seen.lows) do if old > day - KEEP then lows[#lows + 1] = low end end
  return seen.now, seen.listed, lows
end

-- Goods that nobody has sold for a while only take space.
function ns.Sources.Prune()
  local prices = ns.db.prices[ns.market]
  for id, seen in pairs(prices) do if seen.day <= today() - KEEP then prices[id] = nil end end
end
