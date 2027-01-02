-- Presents the gold bar under the log, and its tooltip. The plan window has none: it would repeat the log.
local _, ns = ...

-- The gold bar at the bottom of the log: the box of the bags, with our own amounts in it.
function ns.UI.CreateGoldBar(frame)
  local bar = CreateFrame("Frame", nil, frame, "ContainerMoneyFrameTemplate")
  MoneyFrame_SetType(bar, "STATIC") -- or it would show the player's gold
  for _, coin in ipairs({ bar.GoldButton, bar.SilverButton, bar.CopperButton }) do coin:Hide() end
  bar:SetPoint("BOTTOMLEFT", 20, 8)
  bar:SetPoint("BOTTOMRIGHT", -22, 8) -- leaves room for the grip
  bar.work = ns.UI.Text(bar.Border, "NumberFontNormal", "LEFT", 8, 0) -- on the border, or it would cover them
  bar.earned = ns.UI.Text(bar.Border, "NumberFontNormal", "RIGHT", -8, 0)
  bar:EnableMouse(true)
  bar:SetScript("OnEnter", ns.UI.GoldTooltip)
  bar:SetScript("OnLeave", GameTooltip_Hide)
  frame.gold = bar
end

function ns.UI.EarnedText(earned)
  return earned and "Earned " .. ns.Signed(earned, ns.Rounded)
end

-- What the bar says: the gold at work at the left, what was earned at the right.
function ns.UI.ShowGoldBar(tied)
  local bar = ns.UI.log.gold
  bar.work:SetText(tied > 0 and "Gold at work " .. ns.Rounded(tied) or "")
  bar.earned:SetText(ns.UI.EarnedText(ns.Ledger.Earned()) or "Nothing earned yet")
end

-- The gold bar: where the gold is and its sum, then what was earned, which is profit, and what of it no product tells.
function ns.UI.GoldTooltip(bar)
  local addValue = ns.UI.TooltipValue
  local mailbox, auctions, sales = ns.Ledger.Coming()
  local tied, limit, earned = ns.AtWork(), ns.char.limit, ns.Ledger.Earned()
  GameTooltip:SetOwner(bar, "ANCHOR_TOP")
  ns.UI.Describe(GameTooltip, "Your gold")
  addValue("In your bags", ns.Money(GetMoney()))
  addValue("In your mailbox", ns.Money(mailbox))
  addValue("Sold, not delivered yet", ns.Money(sales.copper))
  for _, s in ipairs(sales) do GameTooltip:AddDoubleLine("   " .. s.name .. " x" .. s.qty, ns.Money(s.copper), 1, 1, 1, 1, 1, 1) end
  addValue("Still on sale after the cut, if all sell", ns.Money(auctions))
  addValue("Together", ns.Money(GetMoney() + mailbox + sales.copper + auctions))
  GameTooltip_AddBlankLineToTooltip(GameTooltip)
  if earned then addValue("Earned", ns.Signed(earned, ns.Money)) end
  local enchants = ns.char.enchantCost or 0
  local before = (earned or 0) - ns.TotalProfit() + enchants -- earned before products were counted
  if enchants > 0 then addValue("Enchants for skill", ns.Signed(-enchants, ns.Money)) end
  if math.abs(before) > 1 then addValue("Earlier sales", ns.Signed(before, ns.Money)) end
  if tied > 0 or limit then addValue("Gold at work", ns.Rounded(tied) .. (limit and " of " .. ns.Rounded(limit) or "")) end
  local totals = ns.Collector.Totals()
  local route = totals and totals.route
  if route and #route.stops > 0 then
    GameTooltip_AddBlankLineToTooltip(GameTooltip)
    addValue("Your route costs", ns.Sources.CostText(route.gold, route.costs[1] and route.costs, true))
    if route.guesses > 0 then addValue("Recipes without an estimate", route.guesses) end
    if route.asks > 0 then addValue("Prices not known yet", route.asks) end
  end
  GameTooltip_AddDisabledLine(GameTooltip, "Mailbox and auctions are as you last saw them.")
  GameTooltip:Show()
end
