-- Describes the contents of a row under the mouse.
local _, ns = ...

local LESSONS = { vendor = "a vendor", ah = "the Auction House", trainer = "a trainer", bags = "the recipe you have", craft = "your plan" }
local LEAVE_OUT = "Click the gear or right-click to leave it out"

local function addValue(label, value) GameTooltip:AddDoubleLine(label, value, nil, nil, nil, 1, 1, 1) end

-- The gold bar: where the gold is and its sum, then what was earned, which is profit.
function ns.UI.GoldTooltip(bar)
  local mailbox, auctions, sales = ns.Mail.Coming()
  local tied, limit = ns.AtWork(), ns.char.limit
  GameTooltip:SetOwner(bar, "ANCHOR_TOP")
  GameTooltip:SetText("Your gold")
  addValue("In your bags", ns.Money(GetMoney()))
  addValue("In your mailbox", ns.Money(mailbox))
  addValue("Sold, not delivered yet", ns.Money(sales.copper))
  for _, s in ipairs(sales) do GameTooltip:AddDoubleLine("   " .. s.name .. " x" .. s.qty, ns.Money(s.copper), 1, 1, 1, 1, 1, 1) end
  addValue("Still on sale, if all sell", ns.Money(auctions))
  addValue("Together", ns.Money(GetMoney() + mailbox + sales.copper + auctions))
  GameTooltip_AddBlankLineToTooltip(GameTooltip)
  addValue("Profit so far", ns.Signed(ns.Mail.Earned() or 0, ns.Money))
  if tied > 0 or limit then addValue("Paid for goods you still have", ns.Rounded(tied) .. (limit and " of " .. ns.Rounded(limit) or "")) end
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

local WHERE = { vendor = "Sold by", trainer = "Taught by", ah = "Sold at the", quest = "Quest", drop = "Drops from", bags = "Recipe" }
-- A recipe on the route of a collector.
local function collected(item)
  local l = item.learn
  if not l.from then
    GameTooltip_AddNormalLine(GameTooltip, C_TradeSkillUI.GetRecipeSourceText(l.recipe) or "No addon you have knows where it comes from.")
    return
  end
  addValue(WHERE[l.from], l.title)
  if l.ask then addValue("Costs", l.from == "trainer" and "Only the trainer tells" or "Unknown until you visit")
  elseif l.cost + #(l.costs or {}) > 0 then addValue("Costs", ns.Sources.CostText(l.cost, l.costs, true)) end
  if l.from == "drop" then addValue("Drops", ns.Collector.Chance(l)) end
  for _, need in ipairs(l.needs or {}) do addValue("Needs", need) end
  if item.other then
    addValue("Next best", WHERE[item.other.from] .. " " .. item.other.title)
    if ns.Core.Wage() > 0 and item.other.seconds and not (l.ask or item.other.ask) then addValue("Takes more", SecondsToTime(math.max(60, item.gap), true, false, 2)) end
  end
  if l.place then GameTooltip_AddInstructionLine(GameTooltip, "Click to mark it on your map") end
  GameTooltip_AddInstructionLine(GameTooltip, LEAVE_OUT)
end

function ns.UI.RowTooltip(row)
  local d = row.data
  local item, e = d.item, d.item and d.item.logged
  local details = d.id or e or item and item.learn
  local labelCut, noteCut = row:GetFontString():IsTruncated(), row.note:IsTruncated()
  if not (details or labelCut or noteCut) then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if d.id then GameTooltip:SetItemByID(d.id) else GameTooltip_SetTitle(GameTooltip, d.text) end
  if d.id and labelCut then GameTooltip_AddNormalLine(GameTooltip, d.text) end
  if noteCut then GameTooltip_AddNormalLine(GameTooltip, d.note) end
  if not (details and item) then GameTooltip:Show() return end
  GameTooltip_AddBlankLineToTooltip(GameTooltip)
  if item.bags then
    addValue("In bags", item.bags)
    addValue("In mail", item.mail)
    addValue("To buy", item.qty)
    if item.limit then addValue("Pay at most", ns.Money(item.limit)) end
  end
  if item.tool then GameTooltip_AddDisabledLine(GameTooltip, "A tool to craft with. You keep it.") end
  local l = item.line
  if l then
    addValue("Costs you", ns.Money(l.unitCost))
    if l.loss then addValue("You accept to lose", ns.Money(l.loss)) end
    addValue("Planned at", ns.Money(l.price))
    addValue("Usual price", ns.Money(l.usual))
    GameTooltip_AddNormalLine(GameTooltip, ("A %.0f%% return after the auction cut."):format((ns.Planner.Net(l.price) / l.unitCost - 1) * 100))
    if l.days then GameTooltip_AddDisabledLine(GameTooltip, ("From %d days of listings, not sales."):format(l.days)) end -- nil: never seen in a scan
    if l.held then
      addValue("Brings now, after the cut", ns.Money(l.unitCost - l.held))
      GameTooltip_AddErrorLine(GameTooltip, "On hold: others ask less than it cost you.")
    end
  end
  if item.advice then
    addValue("Costs you", ns.Money(ns.char.paid[d.id]))
    addValue("Left over because", item.why)
  end
  if item.craft then
    GameTooltip_AddInstructionLine(GameTooltip, item.spell and "Click to open " .. item.spell .. " and find it" or "Click to find it in the recipe list")
  end
  local learn = item.learn
  if learn and learn.stop then collected(item) GameTooltip:Show() return end
  if learn then
    if learn.ask then addValue("Worth paying up to", ns.Rounded(learn.worth))
    else addValue((learn.from == "bags" or learn.from == "craft") and "Would sell for" or "Costs", ns.Money(learn.cost)) end
    if learn.skill then addValue("Needs", learn.prof .. " " .. learn.skill) end
    if learn.slots then addValue("Bag slots", "+" .. learn.slots) end
    if not learn.cap then addValue("Adds to each plan", ns.Signed(learn.gain, ns.Rounded)) end
    if learn.cap then addValue("Makes possible", ("+%d %s"):format(learn.room, learn.prof))
    elseif learn.points then addValue("Skill from each plan", ("about +%.0f %s"):format(math.max(1, learn.points), learn.prof))
    elseif not learn.ask then
      local plans = math.ceil(learn.cost / learn.gain)
      addValue("Pays back after", plans == 1 and "1 plan" or plans .. " plans")
    end
    local from = learn.slots and learn.from == "bags" and "your bags" or LESSONS[learn.from]
    addValue(learn.slots and "Get it from" or "Learn from", type(learn.who) == "string" and learn.who or from)
    GameTooltip_AddDisabledLine(GameTooltip, "Estimated from today's listings, less what your time and the trip are worth. "
      .. (learn.slots and "More room saves trips." or "Joins your plans once learned."))
    if learn.skill then GameTooltip_AddDisabledLine(GameTooltip, "What it costs to raise your skill is not counted.") end
    if learn.ask then GameTooltip_AddDisabledLine(GameTooltip, "Only the trainer tells his price. A visit is enough to know it.") end
    if learn.from == "vendor" or learn.from == "trainer" then
      GameTooltip_AddInstructionLine(GameTooltip, "Click to mark the nearest " .. learn.from .. " on your map")
    end
  end
  if l or learn then GameTooltip_AddInstructionLine(GameTooltip, LEAVE_OUT) end
  if e then
    local at, t = e.at and date("*t", e.at), e.total
    addValue(d.lead, at and GameTime_GetFormattedTime(at.hour, at.min, true) or e.qty)
    if e.copper then addValue(e.copper < 0 and "Cost" or "Received", ns.Money(math.abs(e.copper))) end
    if e.copper and e.qty then addValue("For each", ns.Money(math.abs(e.copper) / e.qty)) end
    if e.profit then addValue("Profit", ns.Signed(e.profit, ns.Money)) end
    if e.profit and e.qty and e.kind == "sold" then addValue("Profit for each sold", ns.Signed(e.profit / e.qty, ns.Money)) end
    if t and t.sold > 0 then addValue("Expired", t.unsold) end
    if t and t.gap then addValue("Sales against the plan", ns.Signed(t.gap, ns.Money)) end
  end
  if item.never then GameTooltip_AddInstructionLine(GameTooltip, "Click to allow it in your next plan") end
  if item.shop then GameTooltip_AddInstructionLine(GameTooltip, "Click to show all materials in the Auction House") end
  GameTooltip:Show()
end
