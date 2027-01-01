local P = ...
local function price(now, listed, lows)
  local low, median = P.History(lows)
  return { now = now, listed = listed, low = low, median = median, days = #lows }
end
local function read(input)
  local reported = {}
  local all, moments, breaks = dofile("tests/Rounds/SnapshotPrices.lua")((input .. "\n"):gmatch("([^\n]+)"), price,
    function(msg) reported[#reported + 1] = msg end)
  return all, moments, breaks, reported
end
local all, moments, breaks, reported = read([[
hour	86400
5	40:3 90:8
hour	90000
5	30:2
gap	One or more snapshots missed
hour	259200
5	80:15
hour	262800
end]])
assert(#moments == 4 and #reported == 1 and breaks[3] and not breaks[4])
local first = all[moments[1]][5]
assert(first.now == 40 and first.listed == 8 and first.low == 40 and first.days == 1)
assert(first:listedUpTo(39) == 0 and first:listedUpTo(40) == 3 and first:listedUpTo(89) == 3 and first:listedUpTo(90) == 8)
local second, third = all[moments[2]][5], all[moments[3]][5]
assert(second.now == 30 and second.low == 30 and second.days == 1)
assert(third.now == 80 and third.low == 30 and third.days == 2, "missed days must not add to price history")
assert(next(all[moments[4]]) == nil, "empty snapshots remain observed, without stale offers")
assert(not pcall(read, "hour\t86400\n5\t40:3"), "an interrupted reader must not be replayed")
