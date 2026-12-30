-- Exercises how the time from a click to the next clickable step is measured.
local G, S = ...
local eq, has = G.eq, G.has

local function told()
  G.said = {}
  SlashCmdList.ONEBUTTONGOLD("times")
  return table.concat(G.said, "\n")
end
local function click() OneButtonGoldFrame.go.scripts.OnClick(OneButtonGoldFrame.go, "LeftButton") end
-- The lists are drawn on the next frame, and the player sees them on the one after.
local function frames() G.frameEnds() G.frameEnds() end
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
