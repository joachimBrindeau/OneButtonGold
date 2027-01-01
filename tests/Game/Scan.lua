-- Simulates the search for many items at once, and the prices known from earlier scans.
local G = ...

-- Answers the search that is waiting. rows: other listings than those of G.scan. more: the rest is still to ask.
function G.answer(rows, more)
  local asked = assert(G.wanted, "nothing was searched for")
  if not rows then
    rows = {}
    for _, key in ipairs(asked) do
      local price = G.scan[tostring(key.itemID)]
      if price then rows[#rows + 1] = { itemKey = key, minPrice = price, totalQuantity = 5000 } end
    end
  end
  for _, row in ipairs(rows) do -- the game always fills in the whole key
    local k = row.itemKey
    row.itemKey = { itemID = k.itemID, itemLevel = k.itemLevel or 0, itemSuffix = k.itemSuffix or 0, battlePetSpeciesID = k.battlePetSpeciesID or 0 }
  end
  local added = G.more
  G.wanted, G.found, G.more = more and asked or nil, rows, more
  if added then G.fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", rows) else G.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
end
-- Answers until the scan is done.
function G.finish()
  for _ = 1, 50 do
    if not G.ns.Core.Scanning() then return end
    if not G.wanted then G.ns.Core.ScanOn() end
    G.answer()
  end
  error("the scan never ends")
end
-- A finished scan that read every item there is.
function G.scannedAll(at)
  return { at = at, ended = "done", found = 0, lost = 0, took = 0, done = setmetatable({}, { __index = function() return true end }) }
end
-- old: the last scan is old enough for a visit to scan again.
function G.lastScan(old)
  local at = G.clock - (old and G.ns.Sources.NEW or 0)
  OneButtonGoldCharDB.scanned, OneButtonGoldCharDB.scan = at, G.scannedAll(at)
end
-- From now on a visit scans and plans by itself. Most tests are about something else, and start without that.
function G.scanner(old) G.arrives = true G.lastScan(old) end
function G.quietVisits(ns)
  local opened = ns.Opened
  ns.Opened = function(where, host)
    if where == "ah" and not G.arrives then ns.Core.arrived = nil end
    opened(where, host)
  end
end

-- Most tests only say what things cost: every known day had the price of G.scan. Data/History tests the real one.
function G.knownPrices(sources)
  G.realHistory = sources.History
  sources.History = function(id)
    local price, lows = G.scan[tostring(id)], {}
    if not price or not G.age or G.age > 1 then return end
    for i = 1, G.days do lows[i] = price end
    return price, 5000, lows
  end
end

return function()
  G.wanted, G.found, G.more, G.scans, G.pages, G.arrives = nil, {}, false, 0, 0, false
  G.rules = { PvPRuleset = true }
  Enum.GameRule = { PvPRuleset = "PvPRuleset", RPRuleset = "RPRuleset", HardcoreRuleset = "HardcoreRuleset" }
  Enum.ItemClass.Weapon, Enum.ItemClass.Armor = 2, 4
  C_GameRules = { IsGameRuleActive = function(rule) return G.rules[assert(rule, "no such rule")] or false end }
  AuctionHouseFrameDisplayMode = { Buy = "buy" }
end
