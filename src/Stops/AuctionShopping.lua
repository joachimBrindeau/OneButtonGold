-- Shows planned materials in Auctionator Shopping.
local _, ns = ...
local A = ns.Auction

-- All materials still to buy, in Auctionator's Shopping tab: exact names, quantities and our price limits.
-- What the player buys there is counted by the purchase hooks.
function A.Shop()
  local terms = {}
  for _, s in ipairs(A.Shortages()) do
    local name = C_Item.GetItemNameByID(s.id)
    if not name then return ns.Say("Item names are still loading. Click again in a moment.") end
    local seen, limit = ns.Sources.Price(s.id), ns.BuyLimit(s)
    if ns.at.ah and seen and seen.now > limit then
      ns.Say(("%s cost %s in the last scan, above my limit of %s, so Auctionator may show none. Click the gear at the top of the window for a new plan."):format(
        name, ns.Money(seen.now), ns.Money(limit)))
    end
    terms[#terms + 1] = { searchString = name, isExact = true, quantity = s.qty,
      maxPrice = limit + 0.5 } -- half a copper: Auctionator's conversion to gold rounds down
  end
  if ns.at.ah and #terms > 0 then Auctionator.API.v1.MultiSearchAdvanced("One Button Gold", terms) end
end
