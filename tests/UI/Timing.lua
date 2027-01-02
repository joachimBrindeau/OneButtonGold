-- Exercises how the time from a click to the next clickable step is measured.
local G, S = ...
local eq, has = G.eq, G.has

local function told()
  G.said = {}
  SlashCmdList.ONEBUTTONGOLD("times")
  return table.concat(G.said, "\n")
end
local function click() G.click(OneButtonGoldFrame.go) end
-- The lists are drawn on the next frame, and the player sees them on the one after.
local function frames() G.frameEnds(2) end
local function pass(ms) G.ms = G.ms + ms end
local step
local function open()
  local C = G.start(true)
  C.NextStep = function() return step() end
  OneButtonGoldFrame:Show()
  return G.ns
end

do -- A direct step: its own work, until the frame in which the player sees the next one.
  local work = 50
  step = function() return G.ns.Step("sell", "Sell", function() pass(work) end) end
  open()
  has(told(), "No clicks timed yet")
  click() pass(10) frames()
  has(told(), "sell: 1 click, typical 0.06 s (ours 0.06, game 0.00, throttle 0.00)")
  pass(5000) G.ns.Refresh() frames()
  has(told(), "slowest 0.06 s") -- the pause of the player does not count
  for _, ms in ipairs({ 990, 190 }) do work = ms click() pass(10) frames() end
  has(told(), "sell: 3 clicks, typical 0.20 s") has(told(), "slowest 1.00 s")
  eq(#G.searches, 0, "measuring asks the game nothing")
end

do -- A real purchase waits for the game to answer with its final price.
  G.start(true) S.planCraft() G.bag[2] = 100
  OneButtonGoldCharDB.plan.bought = true
  OneButtonGoldFrame:Show() S.arrive(1) G.ns.UI.ShowStep()
  has(OneButtonGoldFrame.go.text, "Buy 200 Item1")
  click() frames()
  has(told(), "No clicks timed yet") -- still waits
  pass(1500) G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) frames()
  has(OneButtonGoldFrame.go.text, "Confirm")
  has(told(), "ah: 1 click, typical 1.50 s (ours 0.00, game 1.50, throttle 0.00)")
end

do -- The next step is known, but the throttle holds back its click.
  step = function() return G.ns.Auction.WhenReady(G.ns.Step("post", "Post", function() G.throttled = true end)) end
  open().at.ah = true
  click() frames()
  eq(OneButtonGoldFrame.go.enabled, false, "busy")
  pass(700) G.throttled = false G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") frames()
  eq(OneButtonGoldFrame.go.enabled, true, "ready")
  has(told(), "post: 1 click, typical 0.70 s (ours 0.00, game 0.00, throttle 0.70)")
end

do -- Our own fixed wait after a craft is ours, not the game's.
  step = function() return G.ns.Step("craft", "Craft", function() G.ns.Settle() end) end
  open()
  click() frames() has(told(), "No clicks timed yet")
  pass(500) G.tick() frames()
  has(told(), "craft: 1 click, typical 0.50 s (ours 0.50, game 0.00, throttle 0.00)")
end

do -- What did nothing, led somewhere, or ended with the window is not counted.
  local text, waits = "Sell", false
  step = function() return waits and G.ns.Waiting("sell", "Selling...") or G.ns.Step("sell", text, function() waits = true end) end
  open()
  text = "Sell more" click() frames() has(told(), "No clicks timed yet")
  click() OneButtonGoldFrame:Hide() waits = false OneButtonGoldFrame:Show() frames() has(told(), "No clicks timed yet")
  step = function()
    local s = G.ns.Step("bank", "Go to the bank", function() end)
    s.near = { name = "Banker", map = 11, x = 0.5, y = 0.5, continent = 1, at = { x = 0, y = 0 } }
    return s
  end
  G.ns.UI.ShowStep() click() frames() has(told(), "No clicks timed yet")
end

-- Work in the background: what each run spent on working, loading and waiting for a frame.
local function runs() -- those announced from now on
  local list = {}
  EventRegistry:RegisterCallback("OneButtonGold.Run", function(_, run) list[#list + 1] = run end, list)
  return list
end
local function quiet() step = function() return G.ns.Step("sell", "Sell", function() end) end return open() end

do -- One that takes several frames, loads, and once does not pause for long.
  local ns = quiet() local seen = runs()
  ns.Sliced("test", function()
    pass(10) coroutine.yield()
    pass(80) coroutine.yield(0.25)
    pass(10)
  end, function() end)
  pass(30) G.frameEnds() eq(#seen, 0, "still going on")
  pass(300) G.retry()
  has(told(), "test: 1 run, typical 0.43 s (work 0.10, loading 0.30, frames 0.03; 3 parts, longest 80 ms)")
  eq(#seen, 1, "announced once") local r = seen[1]
  eq(r.kind, "test", "by its kind") eq(math.abs(r.work + r.loading + r.frames - r.total) < 1e-6, true, "the parts add up")
  eq(#G.searches, 0, "asks the game nothing") eq(G.ns.Core.NextStep().text, "Sell", "the same step")
end

do -- Two at once do not share their times.
  local ns = quiet() local seen = runs()
  ns.Sliced("one", function() pass(10) coroutine.yield() pass(10) end, function() end)
  ns.Sliced("two", function() pass(40) coroutine.yield() pass(40) end, function() end)
  G.frameEnds()
  eq(#seen, 2, "both") eq(("%.2f %.2f"):format(seen[1].work, seen[2].work), "0.02 0.08", "each its own work")
end

do -- One that fails still counts, and its error is shown once, after its end.
  local ns = quiet() local seen, shown, handler = runs(), {}, CallErrorHandler
  CallErrorHandler = function(why) shown[#shown + 1] = why end
  ns.Sliced("broken", function() pass(20) error("boom") end, function(ok) eq(ok, false, "told") eq(#shown, 0, "not shown yet") end)
  CallErrorHandler = handler
  eq(#shown, 1, "shown once") has(shown[1], "boom") eq(#seen, 1, "counted")
end

do -- A plan is a run, but not a request that only waits for a scan.
  local ns = quiet() local seen = runs()
  local function plans() local n = 0 for _, r in ipairs(seen) do if r.kind == "plan" then n = n + 1 end end return n end
  ns.Core.MakePlan() G.settle(50)
  eq(plans(), 1, "one plan")
  ns.Core.Scanning = function() return true end
  ns.Core.MakePlan() G.frameEnds() eq(plans(), 1, "nothing was made")
end

do -- A click is announced too, once.
  step = function() return G.ns.Step("sell", "Sell", function() pass(50) end) end
  open() local seen = {}
  EventRegistry:RegisterCallback("OneButtonGold.Click", function(_, c) seen[#seen + 1] = c end, seen)
  click() pass(10) frames()
  eq(#seen, 1, "once") eq(seen[1].kind, "sell", "by its kind") eq(("%.2f"):format(seen[1].total), "0.06", "as told")
end

do -- What the game measured itself.
  quiet()
  local M = Enum.AddOnProfilerMetric
  G.metrics = { [M.RecentAverageTime] = 0.12, [M.SessionAverageTime] = 0.05, [M.PeakTime] = 212.4,
    [M.CountTimeOver50Ms] = 7, [M.CountTimeOver100Ms] = 3, [M.CountTimeOver500Ms] = 0 }
  G.memoryNow = 20480
  has(told(), "Per frame: 0.12 ms lately, 0.05 ms on average, 212 ms at most") has(told(), "Slow frames: 7 over 50 ms, 3 over 100 ms, 0 over 500 ms")
  has(told(), "Memory: 20.0 MB")
  G.profiling = false
  has(told(), "The game's profiler is off") has(told(), "Memory: 20.0 MB") eq(told():find("Per frame", 1, true), nil, "no zeros")
end

do -- All work in the background shares the time of a frame, and what was replaced stops.
  local ns = quiet()
  local worked, ended = 0, {}
  local function job(name, stale)
    ns.Sliced(name, function() for _ = 1, 20 do worked, G.spent = worked + 2, G.spent + 2 ns.Pause() end end, function() ended[#ended + 1] = name end, stale)
  end
  G.frameEnds()
  for i = 1, 4 do job("job" .. i) end
  local most, all = worked, worked
  for _ = 1, 60 do worked = 0 G.frameEnds() most, all = math.max(most, worked), all + worked end
  eq(most <= 12, true, "one share for all: " .. most .. " ms") eq(all, 160, "nothing is lost") eq(table.concat(ended, " "), "job1 job2 job3 job4", "first come, first served")
  worked, ended = 0, {} local replaced = false
  job("old", function() return replaced end) replaced = true
  G.frameEnds(20)
  eq(worked <= 12, true, "it stopped") eq(#ended, 0, "without an end")
end

do -- A frame may take longest while standing still, and least in a fight. It is looked at again in each frame.
  local ns = quiet()
  local worked = 0
  ns.Sliced("job", function() for _ = 1, 100 do worked, G.spent = worked + 2, G.spent + 2 ns.Pause() end end, function() end)
  local function most() local top = 0 for _ = 1, 3 do worked = 0 G.frameEnds() top = math.max(top, worked) end return top end
  local moving = most() eq(moving > 6 and moving <= 12, true, "some while moving: " .. moving .. " ms")
  G.still = true local more = most() eq(more > 12 and more <= 16, true, "more while standing still: " .. more .. " ms")
  G.combat = true eq(most() <= 6, true, "little in a fight") G.combat, G.still = false, nil
  moving = most() eq(moving > 6 and moving <= 12, true, "and some again on the way: " .. moving .. " ms")
end

do -- A plan that is asked for again takes the place of the one being made.
  local ns = quiet() local seen = runs()
  G.lag = 6
  for _ = 1, 5 do ns.Core.MakePlan() end
  G.settle(500)
  G.lag = 0
  local plans = 0 for _, r in ipairs(seen) do if r.kind == "plan" then plans = plans + 1 end end
  eq(plans, 1, "only the last one is made") eq(ns.Core.Planning(), false, "and it is ready")
end

do -- How long the game takes to answer each kind of request.
  G.start(true) S.planCraft() G.bag[2] = 100
  OneButtonGoldCharDB.plan.bought = true
  local seen = {}
  EventRegistry:RegisterCallback("OneButtonGold.Answer", function(_, r) seen[#seen + 1] = r end, seen)
  local function newest(kind, total, what)
    local r = seen[#seen]
    eq(r and r.kind, kind, what) eq(("%.2f"):format(r.total), total, what)
  end
  G.fire("AUCTION_HOUSE_SHOW") G.ns.UI.ShowStep() pass(300) G.results(1) newest("price", "0.30", "a price")
  C_AuctionHouse.StartCommoditiesPurchase(1, 200) pass(1500) G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) newest("quote", "1.50", "the final price")
  C_AuctionHouse.ConfirmCommoditiesPurchase(1, 200) pass(12000) G.fire("COMMODITY_PURCHASE_SUCCEEDED") newest("purchase", "12.00", "also one that came late")
  local n = #seen G.fire("COMMODITY_PURCHASE_SUCCEEDED") eq(#seen, n, "an answer to nothing")
  G.bag[5], G.asks = 10, true
  C_AuctionHouse.PostCommodity({ id = 5 }, 2, 10, 900) AuctionHouseFrame.CommoditiesSellFrame:CachePendingPost({ id = 5 }, 2, 10, 900)
  pass(8000) C_AuctionHouse.ConfirmPostCommodity(unpack(AuctionHouseFrame.CommoditiesSellFrame.pendingPost, 1, 4))
  pass(400) G.fire("AUCTION_HOUSE_AUCTION_CREATED", 1) newest("post", "0.40", "without the time the player took to confirm")
  C_AuctionHouse.CancelAuction(1) pass(700) G.fire("AUCTION_CANCELED", 0) newest("cancel", "0.70", "a cancel")
  C_AuctionHouse.CancelAuction(2) G.fire("AUCTION_HOUSE_SHOW_ERROR", 4) n = #seen G.fire("AUCTION_CANCELED", 0) eq(#seen, n, "a refusal is no time")
  C_AuctionHouse.CancelAuction(3) has(told(), "cancel: 1 without an answer until now")
  G.fire("AUCTION_HOUSE_CLOSED") eq(told():find("without an answer", 1, true), nil, "nobody would tell any more")
  has(told(), "purchase: 1 answer, typical 12.00 s (alone)")
end

do -- Vendor goods, several at once and in any order.
  G.start(true) G.slow = true
  G.goods = { { id = 5, price = 1, stock = -1 }, { id = 6, price = 1, stock = -1 } }
  G.fire("MERCHANT_SHOW")
  BuyMerchantItem(1, 20) BuyMerchantItem(1, 5) BuyMerchantItem(2, 3)
  pass(200) G.add(6, 3) has(told(), "vendor: 1 answer, typical 0.20 s (3 at once)") has(told(), "vendor: 2 without an answer until now")
  pass(200) G.add(5, 20) has(told(), "vendor: 2 answers") pass(200) G.add(5, 5)
  has(told(), "slowest 0.60 s (2 at once)") has(told(), "vendor: up to 3 at once were answered") eq(told():find("without an answer", 1, true), nil, "all came")
end
