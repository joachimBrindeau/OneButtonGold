-- Buys Auction House materials at the plan limit.
local _, ns = ...
local A = ns.Auction

local purchase -- commodity purchase waiting for an answer or a confirmation: { id, qty, limit, sent, unit, total, confirmed }
-- Replies can come after the button stopped waiting. The native events distinguish quotes from payments, not individual orders.
local quotes, payments = 0, {} -- payments: { id, qty, unit, before, own, arrived } each, oldest first, until all is answered
local succeeded, failures = 0, 0 -- answers to payments only
local function unpaid() return #payments - succeeded - failures end
local function unanswered() return quotes + unpaid() end
local function forget() quotes, payments, succeeded, failures = 0, {}, 0, 0 end

-- Cancel only quotes. When the wait expires, drop the local order, not its awaited mail.
function A.DropQuote(expired)
  if not purchase then return end
  A.DropLookup()
  if not purchase.confirmed then
    C_AuctionHouse.CancelCommoditiesPurchase()
  elseif not expired then return end
  purchase = nil
end
-- closed: the Auction House just closed. A payment can still be refused then, until the next visit could mix up the answers.
function A.ForgetPurchase(closed)
  purchase, quotes = nil, 0
  if not closed then forget() end
end

-- What to say when the gold does not pay for these goods. Nil when it does.
local function tooDear(id, qty, goods, total)
  local short = ns.Core.Short(id, qty, total)
  if short == "gold" then
    local money = GetMoney()
    return ns.Step("ah", "Not enough gold for " .. goods .. ", " .. ns.Money(total), nil,
      ("You have %s. You need %s more."):format(ns.Money(money), ns.Money(total - money)), { goods = id })
  end
  if short then return ns.Core.CapStep("ah", id) end
end

-- Whether the final price is above this limit.
local function over(limit) return purchase.unit > limit or purchase.total > limit * purchase.qty end

-- The purchase in progress, if any.
function A.PurchaseStep()
  -- No answer: a quote is asked again, a confirmed purchase stays awaited by mail.
  -- The server only holds a quoted price for a short time: look at the listings again once it expires.
  if purchase and (purchase.total and C_AuctionHouse.GetQuoteDurationRemaining() <= 0
    or not purchase.total and not ns.Recent(purchase.sent)) then
    A.DropQuote(true)
  end
  if not purchase then return end
  local goods = ns.Goods(purchase.qty, purchase.id)
  if purchase.confirmed then return ns.Buying("ah", goods) end
  if not purchase.total then return ns.Waiting("ah", "Getting final price for " .. goods) end
  local shortage = A.Shortages(purchase.id)
  if not shortage or shortage.qty < purchase.qty or not ns.CanBuy(shortage) then return A.DropQuote() end
  local limit = math.min(purchase.limit, ns.BuyLimit(shortage))
  if over(limit) then return A.DropQuote() end
  local poor = tooDear(purchase.id, purchase.qty, goods, purchase.total)
  if poor then return poor end
  return ns.Step("ah", "Confirm " .. goods .. ", " .. ns.Money(purchase.total),
    function() C_AuctionHouse.ConfirmCommoditiesPurchase(purchase.id, purchase.qty) end, "Final price. Your limit is " .. ns.Money(limit * purchase.qty),
    { goods = purchase.id })
end

-- Returns how many the player bought for himself: more than the plan needs, and nothing it suggests to learn.
local function bought(id, qty, total, commodity, needed)
  local own = ns.Worthwhile.Teaches(id) and 0 or math.max(0, qty - (needed and needed.qty or 0))
  if total then ns.Pay(id, total / qty) end -- before its mail tells, which may wait for long
  ns.Mail.Bought()
  A.ForgetPrices(id)
  if needed then
    if commodity then
      A.Paying(id)
      ns.char.plan.bought = true
    end
    ns.Core.Began()
  end
  if needed or ns.Worthwhile.Teaches(id) then ns.Log("bought", { id = id, qty = qty, copper = total and -total }) end
  ns.BoughtOwn(id, own)
  ns.Count("mail", id, qty)
  ns.Refresh()
  return own
end

-- These run after every purchase: ours, and those made by hand in another window.
local asked -- what the newest quote is for: { id, qty }, then its total
hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function(id, qty)
  quotes, asked = quotes + 1, { id = id, qty = qty }
  if purchase and not purchase.confirmed then purchase = nil end -- the server keeps only the newest quote
end)
hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(id, qty)
  if not ns.char then return end
  if unanswered() == 0 then forget() end -- an unresolved older batch must not hide this payment's reply
  local total = asked and asked.id == id and asked.qty == qty and asked.total or nil
  purchase = { id = id, qty = qty, sent = time(), confirmed = true, unit = total and total / qty, before = ns.char.paid[id] }
  local s = A.Shortages(id)
  if s and s.delivery then purchase.restore = ns.Deliveries.Bought(id, math.min(qty, s.delivery), "ah") end
  local payment = purchase
  payments[#payments + 1] = payment
  payment.own = bought(id, qty, total, true, s) -- now, because the answer can be lost when the Auction House closes
end)

function A.OrderStep(id, qty, total, limit)
  local goods = ns.Goods(qty, id)
  local poor = tooDear(id, qty, goods, total)
  if poor then return poor end
  -- A late answer could be taken for this price.
  if unanswered() > 0 then
    return ns.Step("ah", "No answer yet. Reopen the Auction House to buy", nil,
      "A late reply could be mistaken for the next order. If it arrives, you can buy without reopening.")
  end
  return ns.BuyStep("ah", goods, ns.Money(total), function()
    C_AuctionHouse.StartCommoditiesPurchase(id, qty)
    A.DropLookup()
    purchase = { id = id, qty = qty, limit = limit, sent = time() }
  end, ("%s each now, your limit is %s"):format(ns.Money(total / qty), ns.Money(limit)), { goods = id })
end

---------------------------------------------------------------- events

local function tookBack()
  purchase = nil
  ns.Say("That purchase did not go through." .. (ns.at.ah and " Checking the price again." or ""))
end
-- Once all is answered, the payments without a success were refused. When only some were, the game must have named the others:
-- until then all stay awaited, as that is better than buying twice.
local function settle()
  if unanswered() > 0 then return end
  local refused, kept = {}, {}
  for _, p in ipairs(payments) do
    local list = succeeded > 0 and p.arrived and kept or refused
    list[#list + 1] = p
  end
  if succeeded == #payments then return forget() end
  if #refused ~= #payments - succeeded then return end
  for i = #refused, 1, -1 do -- newest first, as each knows the price before it
    local p = refused[i]
    if p.restore then p.restore() end
    ns.Count("mail", p.id, -p.qty)
    ns.Count("own", p.id, -p.own)
    if p.unit then ns.Unpay(p.id, p.unit, p.before) end
    ns.Log("failed", { id = p.id, qty = p.qty })
  end
  for _, p in ipairs(kept) do if p.unit then ns.Pay(p.id, p.unit) end end
  forget()
  tookBack()
end

ns.On("COMMODITY_PRICE_UPDATED", function(unit, total)
  quotes = math.max(0, quotes - 1)
  settle()
  if asked then asked.total = total end
  if purchase and not purchase.confirmed then
    purchase.unit, purchase.total = unit, total
    if over(purchase.limit) then
      A.DropQuote()
      ns.Say("Final price was over your limit. No gold spent. Checking prices again.")
    end
  elseif not purchase and asked then -- bought by hand: only a warning
    local s = A.Shortages(asked.id)
    local limit = s and ns.BuyLimit(s) * asked.qty
    if limit and total > limit then
      ns.Say(("Careful: %s for %s is above your limit of %s."):format(ns.Money(total), ns.Goods(asked.qty, s.id), ns.Money(limit)))
    end
  end
  ns.Refresh()
end)

ns.On("COMMODITY_PRICE_UNAVAILABLE", function()
  if quotes == 0 then return end
  quotes = quotes - 1
  settle()
  if purchase and not purchase.confirmed then tookBack() end
  ns.Refresh()
end)

ns.On("COMMODITY_PURCHASE_FAILED", function()
  if unpaid() == 0 then return end
  failures = failures + 1
  settle()
  ns.Refresh()
end)

ns.On("COMMODITY_PURCHASE_SUCCEEDED", function()
  if unpaid() == 0 then return end
  succeeded = succeeded + 1
  if purchase and purchase.confirmed then purchase = nil end
  settle()
  ns.Refresh()
end)
-- Names what was bought. It can come before or after the success.
ns.On("COMMODITY_PURCHASED", function(id, qty)
  for _, p in ipairs(payments) do
    if not p.arrived and p.id == id and p.qty == qty then p.arrived = true break end
  end
  if succeeded > 0 then settle() end
  ns.Refresh()
end)

-- Items sold one by one. A bid is not a purchase, so wait until it completes.
local buyouts = {} -- auction -> { id, copper, sent, chain }, chain: the deliveries that asked for the item then
-- Offers the cheapest one. Blizzard's own window then asks for the second click, for this auction at this price only.
-- phase, about: of a lesson. It is one thing that we named with its price, so our click pays for it.
function A.BuyoutStep(id, tiers, limit, phase, about)
  local goods = ns.Goods(1, id)
  for _, b in pairs(buyouts) do if b.id == id and ns.Recent(b.sent) then return ns.Buying(phase or "ah", goods) end end
  for _, tier in ipairs(tiers) do
    if tier.price > limit then return end
    if tier.qty > 0 then -- the game shows equal listings as one, and its auction is one of them. None when ours is among them
      return tooDear(id, 1, goods, tier.price) or ns.BuyStep(phase or "ah", goods, ns.Money(tier.price), function()
        if phase then C_AuctionHouse.PlaceBid(tier.auction, tier.price)
        else AuctionHouseFrame:StartItemBuyout(tier.auction, tier.price) end
      end, about or "Your limit is " .. ns.Money(limit), { goods = id })
    end
  end
end
-- Refused, or closed: the button waits no longer. The order stays known, as its answer can still come.
local function stopWaiting()
  local waited = false
  for _, b in pairs(buyouts) do waited, b.sent = waited or b.sent ~= nil, nil end
  return waited
end
ns.On("AUCTION_HOUSE_SHOW_ERROR", function() if stopWaiting() then ns.Refresh() end end)
ns.On("AUCTION_HOUSE_CLOSED", stopWaiting) -- Visit.lua refreshes after clearing ns.at.ah
hooksecurefunc(C_AuctionHouse, "PlaceBid", function(auction, copper)
  local info = C_AuctionHouse.GetAuctionInfoByID(auction) -- nil when already sold
  if not info then buyouts[auction] = nil return end
  local id = info.itemKey.itemID
  local shortage = ns.char and A.Shortages(id)
  buyouts[auction] = { id = id, copper = copper, sent = ns.Asked(), chain = shortage and shortage.delivery and ns.Deliveries.List() }
end)
ns.On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auction)
  local order = buyouts[auction]
  if not order then return end
  buyouts[auction] = nil
  local shortage = A.Shortages(order.id)
  if order.chain and ns.Deliveries.List() == order.chain then ns.Deliveries.Bought(order.id, 1, "ah") end
  bought(order.id, 1, order.copper, nil, shortage)
end)
