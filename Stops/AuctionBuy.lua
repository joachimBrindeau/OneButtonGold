-- The Auction House, third part: checks the plan, then buys its materials. This file spends real gold.
local _, ns = ...
local A = ns.Auction

local purchase -- commodity purchase waiting for an answer or a confirmation: { id, qty, limit, sent, total, confirmed }
local unanswered = 0 -- quotes and payments the server still has to answer. Its answers do not say which one they are for
local failed -- a check took something off the plan since it was made, or since we came here
local checked = {} -- plan lines and materials whose price was checked before the first purchase

-- Drop a quote nobody confirmed. A confirmed purchase is already paid for.
local function dropQuote()
  A.live = nil
  if purchase and not purchase.confirmed then
    C_AuctionHouse.CancelCommoditiesPurchase()
    purchase = nil
  end
end
function A.ForgetPurchase() purchase, unanswered = nil, 0 end

-- The plan changed.
function A.Reset()
  checked, A.checkingSince, failed = {}, nil, nil
  dropQuote()
end

-- The purchase in progress, if any.
function A.PurchaseStep()
  -- No answer: a quote is asked again, a confirmed purchase stays awaited by mail.
  -- The server only holds a quoted price for a short time: look at the listings again once it expires.
  if purchase and (purchase.total and C_AuctionHouse.GetQuoteDurationRemaining() <= 0
    or not purchase.total and time() - purchase.sent >= ns.ANSWER) then
    dropQuote()
    purchase = nil
  end
  if not purchase then return end
  local goods = ("%d %s"):format(purchase.qty, ns.Name(purchase.id))
  if purchase.confirmed then return ns.Step("ah", "Buying " .. goods .. "...") end
  if not purchase.total then return ns.Step("ah", "Getting final price for " .. goods .. "...") end
  return ns.Step("ah", "Confirm " .. goods .. ", " .. ns.Money(purchase.total),
    function()
      ns.Pay(purchase.id, purchase.total / purchase.qty)
      C_AuctionHouse.ConfirmCommoditiesPurchase(purchase.id, purchase.qty)
    end, "Final price. Your limit is " .. ns.Money(purchase.limit))
end

local function shortages()
  local out = {}
  for _, s in ipairs(ns.Shortages()) do if s.source == "ah" then out[#out + 1] = s end end
  return out
end

local function shortage(id)
  for _, s in ipairs(shortages()) do if s.id == id then return s end end
end

-- These run after every purchase: ours, and those made by hand in another window.
local asked -- what the newest quote is for: { id, qty }, then its total
hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function(id, qty)
  unanswered, asked = unanswered + 1, { id = id, qty = qty }
  if purchase and not purchase.confirmed then purchase = nil end -- the server keeps only the newest quote
end)
hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(id, qty)
  if not ns.char then return end
  unanswered = unanswered + 1
  purchase = { id = id, qty = qty, sent = time(), confirmed = true }
  ns.Mail.Bought()
  if shortage(id) then -- by hand too
    ns.char.plan.bought = true
    local total = asked and asked.id == id and asked.qty == qty and asked.total
    ns.Log("bought", { id = id, qty = qty, copper = total and -total or nil })
  end
  ns.Await(id, qty) -- now, because the answer can be lost when the Auction House closes
  ns.Refresh()
end)

-- The most we pay for one of a material.
local function limitOf(s) return math.floor(s.limit) end

-- What the listings offer of a material: quantity, total price, and our unit limit.
local function offer(s)
  if not A.live.commodity then return 0 end
  local limit, qty, total = limitOf(s), 0, 0
  for _, tier in ipairs(A.live.tiers) do
    if tier.price > limit or qty >= s.qty then break end
    local take = math.min(tier.qty, s.qty - qty)
    qty, total = qty + take, total + take * tier.price
  end
  return qty, total, limit
end

-- Plan only what we can make with this many more of a material.
local function shrink(s, qty)
  ns.db.single[s.id] = not A.live.commodity or nil
  ns.Changed(s.id, A.live.commodity and ("%d of %d at %s or less"):format(qty, s.qty, ns.Money(limitOf(s))) or "Not sold in bulk")
  ns.Planner.Shrink(ns.Lines(), s.id, ns.Incoming(s.id) + qty)
  ns.Sources.live[s.id], failed = { supply = qty }, true
end

-- All materials still to buy, in Auctionator's Shopping tab: exact names, quantities and our price limits.
-- What the player buys there is counted by the hooks above.
function A.Shop()
  local terms = {}
  for _, s in ipairs(shortages()) do
    local name = C_Item.GetItemNameByID(s.id)
    if not name then return ns.Say("Item names are still loading. Click again in a moment.") end
    local seen, limit = ns.Sources.Price(s.id), limitOf(s)
    if ns.at.ah and seen and seen.now > limit then
      ns.Say(("%s cost %s in the last scan, above my limit of %s, so Auctionator may show none. Click the gear at the top of the window for a new plan."):format(
        name, ns.Money(seen.now), ns.Money(limit)))
    end
    terms[#terms + 1] = { searchString = name, isExact = true, quantity = s.qty,
      maxPrice = limit + 0.5 } -- half a copper: Auctionator's conversion to gold rounds down
  end
  if ns.at.ah and #terms > 0 then Auctionator.API.v1.MultiSearchAdvanced("Next Gold", terms) end
end

local function uncheckedProduct(line)
  return line.kind == "craft" and not line.part and line.left > 0 and not checked[line]
end

-- How far the checks below are. Everything checked, and what still has to be.
local function progress(id, about)
  local done, total = 0, 0
  for _ in pairs(checked) do done = done + 1 end
  for _, l in ipairs(ns.Lines()) do if uncheckedProduct(l) then total = total + 1 end end
  for _, s in ipairs(shortages()) do if not checked[s.id] then total = total + 1 end end
  return ns.Step("ah", ("Checking %s (%d of %d)..."):format(ns.Name(id), done + 1, done + total), nil, about)
end

-- Before the first purchase: does each product still sell for enough, and can we get all its materials?
-- Not after it: giving up then would strand what is already paid for. Nil when all is checked.
local function checkStep()
  if ns.char.plan.bought then return end
  local P = ns.Planner
  for _, l in ipairs(ns.Lines()) do
    if uncheckedProduct(l) then
      local ready = A.Lookup("ah", l.output)
      if not A.Settled(ready) then return progress(l.output, "Does it still sell for enough?") end
      checked[l] = true
      local price, cheapest = A.MatchPrice(l, l.left * l.yield, ready and A.live.tiers or {})
      if not ready then
        ns.Say("I could not check the price of " .. ns.Name(l.output) .. ", so I trust the last scan.")
      elseif not price or P.Net(price) < l.unitCost * P.SLIPPAGE then
        P.Cut(l, 0)
        ns.Changed(l.output, "Sells too low")
        ns.Sources.live[l.output], failed = { price = price or cheapest }, true
      else
        P.Reprice(l, math.min(l.price, price)) -- sells for less: its materials may cost less too
      end
    end
  end
  local short = shortages()
  for i = #short, 1, -1 do -- the first one last: we buy it next, from the same listings
    local s = short[i]
    if not checked[s.id] then
      if not A.Lookup("ah", s.id) then return progress(s.id, "Are enough on sale at a good price?") end
      checked[s.id] = true
      local qty = offer(s)
      if qty < s.qty then
        shrink(s, qty)
        return checkStep()
      end
    end
  end
  -- One click plans again with what we found. When no plan can be made, we go on with what is left of this one.
  return failed and ns.Step("plan", "Make a new plan", function() failed = nil ns.Core.MakePlan() end,
    "Prices or stock changed. Uses your gold for what pays now") or nil
end

function A.BuyStep()
  if not shortages()[1] and not failed then return end
  local checking = checkStep()
  if checking then return checking end
  local s = shortages()[1] -- the check may have shrunk the plan
  if not s then return end
  if not A.Lookup("ah", s.id) then return A.CheckingStep("ah", s.id, "Looking up its price again before you buy") end
  local qty, total, limit = offer(s)
  if qty == 0 then
    shrink(s, 0)
    return A.BuyStep()
  end
  local affordable = total <= GetMoney()
  -- A late answer could be taken for this price.
  if affordable and unanswered > 0 then return ns.Step("ah", "No answer yet. Reopen the Auction House to buy") end
  local goods = ("%d %s, %s"):format(qty, ns.Name(s.id), ns.Money(total))
  if not affordable then return ns.Step("ah", "Not enough gold for " .. goods) end
  return ns.Step("ah", "Buy " .. goods, function()
    C_AuctionHouse.StartCommoditiesPurchase(s.id, qty)
    A.live, purchase = nil, { id = s.id, qty = qty, limit = limit * qty, sent = time() }
  end, ("%s each now, your limit is %s"):format(ns.Money(total / qty), ns.Money(limit)))
end

---------------------------------------------------------------- events

local function answered() unanswered = math.max(0, unanswered - 1) end

ns.On("COMMODITY_PRICE_UPDATED", function(_, total)
  answered()
  if asked then asked.total = total end
  if purchase and not purchase.confirmed then
    if total > purchase.limit then
      dropQuote()
      ns.Say("The price just went up, so I cancelled that purchase.")
    else
      purchase.total = total
    end
  elseif not purchase and asked then -- bought by hand: only a warning
    local s = shortage(asked.id)
    local limit = s and limitOf(s) * asked.qty
    if limit and total > limit then
      ns.Say(("Careful: %s for %d %s is above my limit of %s."):format(ns.Money(total), asked.qty, ns.Name(s.id), ns.Money(limit)))
    end
  end
  ns.Refresh()
end)

local function purchaseFailed()
  answered()
  if not purchase then return ns.Refresh() end
  -- When it may be about another purchase, keep waiting: that is better than buying twice.
  if purchase.confirmed and unanswered == 0 then
    ns.Await(purchase.id, -purchase.qty)
    ns.Log("failed", { id = purchase.id, qty = purchase.qty })
  end
  purchase = nil
  ns.Say("That purchase did not go through. Checking the price again.")
  ns.Refresh()
end
ns.On("COMMODITY_PRICE_UNAVAILABLE", purchaseFailed)
ns.On("COMMODITY_PURCHASE_FAILED", purchaseFailed)

ns.On("COMMODITY_PURCHASE_SUCCEEDED", function()
  answered()
  if purchase and purchase.confirmed then purchase = nil end
  ns.Refresh()
end)

-- Items sold one by one, only ever bought by hand. A bid is not a purchase, so wait until it completes.
local buyouts = {} -- auction -> { id, copper }
hooksecurefunc(C_AuctionHouse, "PlaceBid", function(auction, copper)
  local info = C_AuctionHouse.GetAuctionInfoByID(auction) -- nil when already sold
  buyouts[auction] = info and { id = info.itemKey.itemID, copper = copper }
end)
ns.On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auction)
  local bought = buyouts[auction]
  if not bought then return end
  buyouts[auction] = nil
  ns.Mail.Bought()
  if shortage(bought.id) then ns.Log("bought", { id = bought.id, qty = 1, copper = bought.copper and -bought.copper }) end
  ns.Await(bought.id, 1)
  ns.Refresh()
end)
