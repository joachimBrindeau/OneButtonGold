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
  return buying and step or A.WhenReady(step)
end

function A.Step()
  local step, buying = A.BeforeScan()
  if buying then return step end
  local scanning = ns.Core.Scanning()
  if scanning and not step then
    A.checkingSince = nil -- the wait for a price starts again after it
    return ns.Core.ScanStep()
  end
  local arrival = ns.Core.ArrivalStep()
  -- The next cancel does not wait for the answer to the one before. All else does, as a new plan counts those goods.
  step = step or not arrival and A.RepriceStep() or A.CancelStep() or arrival
    or ns.Core.Unbegun() and ns.Lesson.Here() or A.BuyStep() or ns.Lesson.Here()
  if not A.MustCount() and not (step and step.run) then -- only while the player waits anyway
    A.Ahead("post", A.PostsSoon())
    if not (ns.Core.arrived or scanning) then -- a new visit may still change the plan
      A.Ahead("post", A.RepricesSoon())
      A.Ahead("ah", A.ChecksSoon())
    end
  end
  return A.WhenReady(step)
end

-- The Auction House opened or closed: nothing asked before still counts.
local function forget()
  A.live = nil
  A.ForgetPrices()
  A.ForgetPosts()
  A.ForgetOwned()
  A.ForgetPurchase()
end

ns.On("AUCTION_HOUSE_SHOW", function()
  forget()
  -- The neutral Auction House takes a bigger cut and has its own prices. Keep ns.at.ah unset there.
  if UnitExists("npc") and UnitFactionGroup("npc") ~= UnitFactionGroup("player") then
    return ns.Say("I do not buy or post at the neutral Auction House.")
  end
  A.Reset()
  A.Recount(true)
  ns.Core.Recheck()
  ns.Core.arrived = "new"
  ns.Opened("ah", AuctionHouseFrame)
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
  forget()
  ns.Closed("ah")
end)

-- Requests can be throttled, and lookups can be lost: try again while the Auction House is open.
-- An error in one of these must not hold up the others at each look.
C_Timer.NewTicker(1, function()
  if not ns.at.ah then return end
  for _, look in ipairs({ A.CountListed, ns.Core.ScanOn, ns.Core.Arrive }) do securecallfunction(look) end
  if ns.Core.Scanning() then
    if ns.UI then ns.UI.ShowStep() end
  elseif A.Waits() or A.WaitingForPostData() or not (A.live and A.live.tiers) then ns.Refresh() end
  if not ns.Core.Scanning() then A.Replan() end
end)
