-- Describes the contents of a row under the mouse.
local _, ns = ...

local LESSONS = { vendor = "a vendor", ah = "the Auction House", trainer = "a trainer", bags = "the recipe you have" }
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
  GameTooltip_AddDisabledLine(GameTooltip, "Mailbox and auctions are as you last saw them.")
  GameTooltip:Show()
end

function ns.UI.RowTooltip(row)
  local d = row.data
  local item, e = d.item, d.item and d.item.logged
  if not (d.id or e or item and item.learn) then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if d.id then GameTooltip:SetItemByID(d.id) else GameTooltip:SetText(d.text) end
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
  if learn then
    if learn.ask then addValue("Worth paying up to", ns.Rounded(learn.worth))
    else addValue(learn.from == "bags" and "Would sell for" or "Costs", (learn.about and "about " or "") .. ns.Money(learn.cost)) end
    if learn.skill then addValue("Needs", learn.prof .. " " .. learn.skill) end
    if not learn.cap then addValue("Adds to each plan", ns.Signed(learn.gain, ns.Rounded)) end
    if learn.cap then addValue("Makes possible", ("+%d %s"):format(learn.room, learn.prof))
    elseif learn.points then addValue("Skill from each plan", ("about +%.0f %s"):format(math.max(1, learn.points), learn.prof))
    elseif not learn.ask then
      local plans = math.ceil(learn.cost / learn.gain)
      addValue("Pays back after", plans == 1 and "1 plan" or plans .. " plans")
    end
    addValue("Learn from", type(learn.who) == "string" and learn.who or LESSONS[learn.from])
    GameTooltip_AddDisabledLine(GameTooltip, "Estimated from today's listings, less what your time and the trip are worth. Joins your plans once learned.")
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
