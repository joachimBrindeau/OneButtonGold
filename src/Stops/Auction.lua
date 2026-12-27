-- Coordinates the Auction House visit.
local _, ns = ...
local A = ns.Auction

function A.Step()
  local pending = A.PurchaseStep()
  if pending then return pending end
  if ns.Core.Scanning() then
    A.checkingSince = nil -- the wait for a price starts again after it
    return ns.Core.ScanStep()
  end
  return A.PostStep() or ns.Core.ArrivalStep() or A.RepriceStep() or A.BuyStep()
end

-- The Auction House opened or closed: nothing asked before still counts.
local function forget()
  A.live = nil
  A.ForgetPosts()
  A.ForgetOwned()
  A.ForgetPurchase()
end

ns.On("AUCTION_HOUSE_SHOW", function()
  forget()
  -- The neutral Auction House takes a bigger cut and has its own prices. Keep ns.at.ah unset there.
  if UnitExists("npc") and UnitFactionGroup("npc") ~= UnitFactionGroup("player") then
    return ns.Say("I do not buy or post at the neutral Auction House. Do not scan here: Auctionator would mix its prices with your faction's.")
  end
  A.Reset()
  A.Recount(true)
  for _, l in ipairs(ns.Lines()) do ns.Planner.Recheck(l, ns.Bags(l.output) + ns.Bank(l.output)) end
  ns.Core.arrived = "new"
  ns.Opened("ah", AuctionHouseFrame)
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
  forget()
  ns.Closed("ah")
end)

-- Requests can be throttled, and lookups can be lost: try again while the Auction House is open.
C_Timer.NewTicker(1, function()
  if not ns.at.ah then return end
  A.CountListed()
  ns.Core.Arrive()
  if ns.Core.Scanning() then
    if ns.UI then ns.UI.ShowStep() end
  elseif A.WaitingForPostData() or not (A.live and A.live.tiers) then ns.Refresh() end
  if not ns.Core.Scanning() then A.Replan() end
end)
