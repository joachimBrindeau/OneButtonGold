-- Turns the snapshot reader's hourly prices into planner inputs. Only the replay uses this.
local function listedUpTo(self, limit)
  for i = #self.tiers - 1, 1, -2 do
    if self.tiers[i] <= limit then return self.tiers[i + 1] end
  end
  return 0
end

return function(rows, price, report)
  local all, moments, breaks, history = {}, {}, {}, {}
  local at, day, prices, ended
  for row in rows do
    local kind, value = row:match("^([^\t]+)\t(.+)$")
    if kind == "hour" then
      at, prices = assert(tonumber(value)), {}
      day = math.floor(at / 86400) -- Blizzard timestamps are UTC
      moments[#moments + 1], all[at] = at, prices
    elseif kind == "gap" then
      report(value)
      breaks[#moments + 1] = true
    elseif row == "end" then
      ended = true
    else
      local id, tiers = assert(tonumber(kind), "invalid snapshot price row"), {}
      for p, q in value:gmatch("(%d+):(%d+)") do
        tiers[#tiers + 1], tiers[#tiers + 2] = tonumber(p), tonumber(q)
      end
      local low, total = assert(tiers[1], "snapshot item has no offers"), tiers[#tiers]
      local byDay = history[id] or {}
      history[id], byDay[day] = byDay, math.min(low, byDay[day] or low)
      local lows = {}
      for date, p in pairs(byDay) do
        if date > day - 21 then lows[#lows + 1] = p else byDay[date] = nil end
      end
      local offer = price(low, total, lows)
      offer.tiers, offer.listedUpTo = tiers, listedUpTo
      prices[id] = offer
    end
  end
  assert(ended and #moments > 0, "could not read complete snapshots")
  return all, moments, breaks
end
