-- Buys Auction House materials at the plan limit.
local _, ns = ...
local A = ns.Auction

local purchase -- commodity purchase waiting for an answer or a confirmation: { id, qty, limit, sent, total, confirmed }
local unanswered = 0 -- quotes and payments the server still has to answer. Its answers do not say which one they are for

-- Cancel only quotes. When the wait expires, drop the local order, not its awaited mail.
function A.DropQuote(expired)
  A.live = nil
  if purchase and not purchase.confirmed then
    C_AuctionHouse.CancelCommoditiesPurchase()
  elseif not expired then return end
  purchase = nil
end
function A.ForgetPurchase() purchase, unanswered = nil, 0 end

local manual -- the game refused a payment without a click: from then on the player confirms
local paying, refused -- true during our own call, and when the game refused it
local function confirm()
  local p = purchase
  paying, refused = true, nil
  C_AuctionHouse.ConfirmCommoditiesPurchase(p.id, p.qty)
  if not refused then ns.Pay(p.id, p.total / p.qty) end
  paying, refused = nil, nil
end

-- The purchase in progress, if any.
function A.PurchaseStep()
  -- No answer: a quote is asked again, a confirmed purchase stays awaited by mail.
  -- The server only holds a quoted price for a short time: look at the listings again once it expires.
  if purchase and (purchase.total and C_AuctionHouse.GetQuoteDurationRemaining() <= 0
    or not purchase.total and time() - purchase.sent >= ns.ANSWER) then
    A.DropQuote(true)
  end
  if not purchase then return end
  local goods = ns.Goods(purchase.qty, purchase.id)
  if purchase.confirmed then return ns.Step("ah", "Buying " .. goods .. "...") end
  if not purchase.total then return ns.Step("ah", "Getting final price for " .. goods .. "...") end
  return ns.Step("ah", "Confirm " .. goods .. ", " .. ns.Money(purchase.total),
    confirm, "Final price. Your limit is " .. ns.Money(purchase.limit))
end

local function bought(id, qty, total, commodity)
  ns.Mail.Bought()
  if A.Shortages(id) then
    if commodity then ns.char.plan.bought = true end
    ns.Log("bought", { id = id, qty = qty, copper = total and -total })
  end
  ns.Await(id, qty)
  ns.Refresh()
end

-- These run after every purchase: ours, and those made by hand in another window.
local asked -- what the newest quote is for: { id, qty }, then its total
hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function(id, qty)
  unanswered, asked = unanswered + 1, { id = id, qty = qty }
  if purchase and not purchase.confirmed then purchase = nil end -- the server keeps only the newest quote
end)
hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(id, qty)
  if not ns.char or refused then return end
  unanswered = unanswered + 1
  purchase = { id = id, qty = qty, sent = time(), confirmed = true }
  local total = asked and asked.id == id and asked.qty == qty and asked.total or nil
  bought(id, qty, total, true) -- now, because the answer can be lost when the Auction House closes
end)

function A.OrderStep(id, qty, total, limit)
  local affordable = total <= GetMoney()
  -- A late answer could be taken for this price.
  if affordable and unanswered > 0 then return ns.Step("ah", "No answer yet. Reopen the Auction House to buy") end
  local goods = ns.Goods(qty, id) .. ", " .. ns.Money(total)
  if not affordable then return ns.Step("ah", "Not enough gold for " .. goods) end
  return ns.Step("ah", "Buy " .. goods, function()
    C_AuctionHouse.StartCommoditiesPurchase(id, qty)
    A.live, purchase = nil, { id = id, qty = qty, limit = limit * qty, sent = time() }
  end, ("%s each now. Buys at once when the final price is within your limit of %s each"):format(ns.Money(total / qty), ns.Money(limit)))
end

---------------------------------------------------------------- events

local function answered() unanswered = math.max(0, unanswered - 1) end

ns.On("COMMODITY_PRICE_UPDATED", function(_, total)
  answered()
  if asked then asked.total = total end
  if purchase and not purchase.confirmed then
    if total > purchase.limit then
      A.DropQuote()
      ns.Say("The price just went up, so I cancelled that purchase.")
    else
      purchase.total = total
      -- Pays by itself, but only when this can be no answer to another quote.
      if not manual and unanswered == 0 and total <= GetMoney() then confirm() end
    end
  elseif not purchase and asked then -- bought by hand: only a warning
    local s = A.Shortages(asked.id)
    local limit = s and ns.BuyLimit(s) * asked.qty
    if limit and total > limit then
      ns.Say(("Careful: %s for %s is above my limit of %s."):format(ns.Money(total), ns.Goods(asked.qty, s.id), ns.Money(limit)))
    end
  end
  ns.Refresh()
end)

-- The game may tell during our call, or just after it: then what we noted as paid is taken back.
ns.On("ADDON_ACTION_BLOCKED ADDON_ACTION_FORBIDDEN", function(addon, action)
  if addon ~= "OneButtonGold" then return end
  if paying then
    manual, refused = true, true
  elseif purchase and purchase.confirmed and (action or ""):find("ConfirmCommoditiesPurchase", 1, true) then
    manual = true
    answered()
    ns.Await(purchase.id, -purchase.qty)
    ns.Log("failed", { id = purchase.id, qty = purchase.qty })
    purchase = nil
    ns.Refresh()
  end
end)

ns.On("COMMODITY_PRICE_UNAVAILABLE COMMODITY_PURCHASE_FAILED", function()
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
end)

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
  local order = buyouts[auction]
  if not order then return end
  buyouts[auction] = nil
  bought(order.id, 1, order.copper)
end)
