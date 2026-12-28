-- Buys Auction House materials at the plan limit.
local _, ns = ...
local A = ns.Auction

local purchase -- commodity purchase waiting for an answer or a confirmation: { id, qty, limit, sent, total, confirmed }
local paid -- the newest confirmed purchase until its answer, which can come after the button stopped waiting
local unanswered = 0 -- quotes and payments the server still has to answer. Its answers do not say which one they are for

-- Cancel only quotes. When the wait expires, drop the local order, not its awaited mail.
function A.DropQuote(expired)
  A.live = nil
  if purchase and not purchase.confirmed then
    C_AuctionHouse.CancelCommoditiesPurchase()
  elseif not expired then return end
  purchase = nil
end
function A.ForgetPurchase() purchase, paid, unanswered = nil, nil, 0 end

-- What to say when the gold does not pay for these goods. Nil when it does.
local function tooDear(goods, total)
  return total > GetMoney() and ns.Step("ah", "Not enough gold for " .. goods .. ", " .. ns.Money(total)) or nil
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
  local shortage = A.Shortages(purchase.id)
  if not shortage or shortage.qty < purchase.qty then return A.DropQuote() end
  local poor = tooDear(goods, purchase.total)
  if poor then return poor end
  return ns.Step("ah", "Confirm " .. goods .. ", " .. ns.Money(purchase.total),
    function() C_AuctionHouse.ConfirmCommoditiesPurchase(purchase.id, purchase.qty) end, "Final price. Your limit is " .. ns.Money(purchase.limit))
end

local function bought(id, qty, total, commodity)
  if total then ns.Pay(id, total / qty) end -- before its mail tells, which may wait for long
  ns.Mail.Bought()
  A.ForgetPrices(id)
  if A.Shortages(id) then
    if commodity then
      A.Paying(id)
      ns.char.plan.bought = true
    end
    ns.Core.Began()
    ns.Log("bought", { id = id, qty = qty, copper = total and -total })
  end
  ns.Count("mail", id, qty)
  ns.Refresh()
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
  local total = asked and asked.id == id and asked.qty == qty and asked.total or nil
  purchase = { id = id, qty = qty, sent = time(), confirmed = true, unit = total and total / qty, before = ns.char.paid[id] }
  paid = purchase
  bought(id, qty, total, true) -- now, because the answer can be lost when the Auction House closes
end)

function A.OrderStep(id, qty, total, limit)
  local goods = ns.Goods(qty, id)
  local poor = tooDear(goods, total)
  if poor then return poor end
  -- A late answer could be taken for this price.
  if unanswered > 0 then return ns.Step("ah", "No answer yet. Reopen the Auction House to buy") end
  return ns.Step("ah", "Buy " .. goods .. ", " .. ns.Money(total), function()
    C_AuctionHouse.StartCommoditiesPurchase(id, qty)
    A.live, purchase = nil, { id = id, qty = qty, limit = limit * qty, sent = time() }
  end, ("%s each now, your limit is %s"):format(ns.Money(total / qty), ns.Money(limit)))
end

---------------------------------------------------------------- events

local function answered() unanswered = math.max(0, unanswered - 1) end

ns.On("COMMODITY_PRICE_UPDATED", function(_, total)
  answered()
  if unanswered == 0 then paid = nil end -- its own answer came before: a later failure is about something else
  if asked then asked.total = total end
  if purchase and not purchase.confirmed then
    if total > purchase.limit then
      A.DropQuote()
      ns.Say("The price just went up, so I cancelled that purchase.")
    else
      purchase.total = total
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

ns.On("COMMODITY_PRICE_UNAVAILABLE COMMODITY_PURCHASE_FAILED", function()
  answered()
  -- When it may be about another purchase, keep waiting: that is better than buying twice.
  local failed = unanswered == 0 and paid or nil
  if failed then
    paid = nil
    ns.Count("mail", failed.id, -failed.qty)
    if failed.unit then ns.Unpay(failed.id, failed.unit, failed.before) end
    ns.Log("failed", { id = failed.id, qty = failed.qty })
  end
  if not (purchase or failed) then return ns.Refresh() end
  purchase = nil
  ns.Say("That purchase did not go through. Checking the price again.")
  ns.Refresh()
end)

ns.On("COMMODITY_PURCHASE_SUCCEEDED", function()
  answered()
  paid = nil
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
