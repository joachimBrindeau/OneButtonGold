-- Presents the gold bar under the main window and under the log, and its tooltip.
local _, ns = ...

-- The gold bar at the bottom of a window: the box of the bags, with our own amounts in it.
function ns.UI.CreateGoldBar(frame)
  local bar = CreateFrame("Frame", nil, frame, "ContainerMoneyFrameTemplate")
  MoneyFrame_SetType(bar, "STATIC") -- or it would show the player's gold
  for _, coin in ipairs({ bar.GoldButton, bar.SilverButton, bar.CopperButton }) do coin:Hide() end
  bar:SetPoint("BOTTOMLEFT", 20, 8)
  bar:SetPoint("BOTTOMRIGHT", -22, 8) -- leaves room for the grip
  bar.rate = ns.UI.Text(bar.Border, "NumberFontNormal", "LEFT", 8, 0) -- on the border, or it would cover them
  bar.earned = ns.UI.Text(bar.Border, "NumberFontNormal", "RIGHT", -8, 0)
  bar:EnableMouse(true)
  bar:SetScript("OnEnter", ns.UI.GoldTooltip)
  bar:SetScript("OnLeave", GameTooltip_Hide)
  frame.gold = bar
end

-- What the route takes. The tooltip counts the recipes nobody can estimate.
local function routeText(found)
  if not found or #found.stops == 0 then return "" end
  local about = found.guesses + found.asks > 0 and "At least" or "About"
  return ("%s %s, %s"):format(about, ns.Duration(found.seconds), ns.Rounded(found.gold))
end
-- What the plan is for: skill when it gives any, else gold.
local function planText(plan, rate, left)
  if not (plan and plan.points and left > 0) then return rate and "Expect " .. ns.Signed(rate, ns.Rounded) .. " per hour" or "" end
  local points = 0
  for _, n in pairs(plan.points) do points = points + n end
  return "Expect " .. ns.UI.Skill(points)
end

function ns.UI.EarnedText(earned)
  return earned and "Earned " .. ns.Signed(earned, ns.Rounded)
end

-- The best plan found so far, while the planner still looks for a better one. It counts trips roughly, so it is not yet what to expect.
function ns.UI.ShowBestRate(rate) ns.UI.frame.gold.rate:SetText("Best so far " .. ns.Signed(rate, ns.Rounded) .. " per hour") end

-- What a gold bar says: at the left what its window is about, at the right what was earned. left: nil keeps what is there.
function ns.UI.ShowEarned(bar, left)
  if left then bar.rate:SetText(left) end
  bar.earned:SetText(ns.UI.EarnedText(ns.Ledger.Earned()) or "Nothing earned yet")
end

function ns.UI.ShowGoldBar(rate, left)
  local totals = ns.Collector.Totals()
  local told = (ns.UI.ShownStep() or {}).rate -- then the button tells
  ns.UI.ShowEarned(ns.UI.frame.gold, not told and (totals and routeText(totals.route) or planText(ns.char.plan, rate, left)) or nil)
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
