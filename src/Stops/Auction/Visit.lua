-- Coordinates the Auction House visit.
local _, ns = ...
local A = ns.Auction

-- What comes before all else here: a purchase that has begun, then goods to post.
function A.BeforeScan()
  local purchase = A.PurchaseStep()
  if purchase then return purchase, true end
  return A.PostStep()
end

function A.First()
  local step, buying = A.BeforeScan()
  if buying then return A.Offer(step) end
  return A.WhenReady(step)
end

function A.Step()
  local step, buying = A.BeforeScan()
  if buying then return A.Offer(step) end
  local scanning = ns.Core.Scanning()
  if scanning and not step then
    A.ResetPriceWait() -- the wait for a price starts again after it
    return ns.Core.ScanStep()
  end
  local arrival = ns.Core.ArrivalStep()
  -- The game can answer a cancel without naming the auction.
  step = step or A.CancelStep() or not arrival and A.RepriceStep() or arrival
    or ns.Core.Unbegun() and ns.Lesson.Here() or not ns.Lesson.Urgent() and A.BuyStep() or ns.Lesson.Here()
  if not (A.MustCount() or A.InRun()) and not (step and step.run) then -- only while the player waits anyway
    A.Ahead("post", A.PostsSoon())
    if not (ns.Core.arrived or scanning) then -- a new visit may still change the plan
      A.Ahead("post", A.RepricesSoon())
      A.Ahead("ah", A.ChecksSoon())
    end
  end
  return A.WhenReady(step)
end

-- The Auction House opened or closed: nothing asked before still counts, but a payment can be refused after closing.
local function forget(closed)
  A.ForgetPrices()
  A.ForgetPosts()
  A.FinishCancels()
  A.ForgetPurchase(closed)
end

ns.On("AUCTION_HOUSE_SHOW", function()
  forget()
  -- The neutral Auction House takes a bigger cut and has its own prices. Keep ns.at.ah unset there.
  if UnitExists("npc") and UnitFactionGroup("npc") ~= UnitFactionGroup("player") then
    return ns.Say("The neutral Auction House has different prices. Use your faction's Auction House for this plan.")
  end
  A.Reset()
  A.Recount(true)
  ns.Core.Recheck()
  ns.Core.arrived = "new"
  ns.Opened("ah", AuctionHouseFrame)
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
  forget(true)
  ns.Closed("ah")
end)

-- Moves the visit on: counts our auctions, scans and plans, each as soon as it can.
-- An error in one of these must not hold up the others at each look.
local function look()
  if not ns.at.ah then return end
  for _, f in ipairs({ A.CountListed, ns.Core.ScanOn, ns.Core.Arrive }) do securecallfunction(f) end
  if not ns.Core.Scanning() then A.Replan() end
end
A.Look = ns.Once(look)
-- What these waited for may have come: the count, a free throttle, or posted goods that left the bags.
ns.On("AUCTION_HOUSE_SHOW OWNED_AUCTIONS_UPDATED AUCTION_HOUSE_THROTTLED_SYSTEM_READY BAG_UPDATE_DELAYED AUCTION_CANCELED", function()
  if ns.at.ah and not ns.Core.Scanning() then A.Look() end -- a scan goes on by its own events
end)

-- Requests can be throttled, and lookups and events can be lost: try again while the Auction House is open.
C_Timer.NewTicker(1, function()
  if not ns.at.ah then return end
  look()
  if ns.Core.Scanning() then
    ns.RefreshStep()
  elseif A.Waits() or A.WaitingForPostData() or not A.HasListings() then ns.Refresh() end
end)

-- Another addon can load Blizzard's window before it is ever shown. Its list is only built once shown, and until then a search that
-- fails, such as one sent before a /reload, is an error there. So it hears of failures from its first show on.
EventUtil.ContinueOnAddOnLoaded("Blizzard_AuctionHouseUI", function()
  local results, failed = AuctionHouseFrame.BrowseResultsFrame, "AUCTION_HOUSE_BROWSE_FAILURE"
  if results.ItemList:IsVisible() then return end
  results:UnregisterEvent(failed)
  results.ItemList:HookScript("OnShow", function() results:RegisterEvent(failed) end)
end)
