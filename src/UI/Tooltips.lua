-- Describes the contents of a row under the mouse.
local _, ns = ...

local LESSONS = { vendor = "a vendor", ah = "the Auction House", trainer = "a trainer", bags = "the recipe you have", craft = "your plan" }
local LEAVE_OUT = "Click the gear or right-click to leave it out"

local function addValue(label, value) GameTooltip:AddDoubleLine(label, value, nil, nil, nil, 1, 1, 1) end
ns.UI.TooltipValue = addValue

local WHERE = { vendor = "Sold by", trainer = "Taught by", ah = "Sold at the", quest = "Quest", drop = "Drops from", bags = "Recipe" }
local function earning(way)
  local targets = way and way.earns
  if not (targets and targets[1]) then return end
  local chain, points = way.chain, targets[1].qty
  local label = "To earn each missing point"
  if targets[2] then label, points = "To earn these balances together", 1 end
  local seconds = chain.seconds / points
  if seconds <= 0 then return addValue(label, ns.Money(chain.gold / points)) end
  local duration = seconds < 60 and SecondsToTime(seconds, false, false, 2, true) or ns.Duration(seconds)
  addValue(label, ("%s and %s"):format(ns.Money(chain.gold / points), duration))
end
-- A recipe on the route of a collector.
local function collected(item)
  local l = item.learn
  if not l.from then
    GameTooltip_AddNormalLine(GameTooltip, C_TradeSkillUI.GetRecipeSourceText(l.recipe) or "No addon you have knows where it comes from.")
    return
  end
  addValue(WHERE[l.from], l.title)
  if l.ask then addValue("Costs", l.from == "trainer" and "Only the trainer tells" or "Unknown until you visit") end
  if (not l.ask or l.farm) and (l.costs or (l.cost or 0) > 0) then
    addValue("Costs", ns.Sources.CostText(l.ask and 0 or l.cost or 0, l.costs, true))
  end
  earning(l)
  if l.from == "drop" then addValue("Drops", ns.Collector.Chance(l)) end
  if type(item.short) == "string" then addValue("Needs", item.short) end
  for _, need in ipairs(l.needs or {}) do addValue("Needs", need) end
  if item.other then
    addValue("Next best", WHERE[item.other.from] .. " " .. item.other.title)
    if ns.Core.Wage() > 0 and item.other.seconds and not (l.ask or item.other.ask) then addValue("Takes more", ns.Duration(item.gap)) end
  end
  if l.farm then
    addValue("Adds to each plan", ns.Signed(l.gain, ns.Rounded))
    if l.points then addValue("Skill from each plan", ns.UI.Skill(l.points, l.prof)) end
    GameTooltip_AddDisabledLine(GameTooltip, "The time to farm it is not counted.")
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
  if item.asked then addValue("You ask", ns.Money(item.asked)) end
  if item.tool then GameTooltip_AddDisabledLine(GameTooltip, "A tool to craft with. You keep it.") end
  local l = item.line
  if l then
    addValue("Costs you", ns.Money(l.unitCost))
    if l.loss then addValue("You accept to lose", ns.Money(l.loss)) end
    addValue("Planned asking price", ns.Money(l.price))
    addValue("Usual asking price", ns.Money(l.usual))
    if l.unitCost > 0 then
      GameTooltip_AddNormalLine(GameTooltip, ("A %.0f%% return after the auction cut."):format((ns.Planner.Net(l.price) / l.unitCost - 1) * 100))
    end
    earning(l.exchange)
    if l.days then GameTooltip_AddDisabledLine(GameTooltip, ("From %d days of listings, not sales."):format(l.days)) end -- nil: never seen in a scan
    if l.held then
      addValue("Brings now, after the cut", ns.Money(l.unitCost - l.held))
      GameTooltip_AddErrorLine(GameTooltip, l.unitCost > 0 and "On hold: others ask less than it cost you." or "On hold: a vendor pays more.")
    end
  end
  if item.advice then
    if ns.char.paid[d.id] then addValue("Costs you", ns.Money(ns.char.paid[d.id])) end
    addValue("Not used because", item.why)
  end
  if item.craft then
    GameTooltip_AddInstructionLine(GameTooltip, item.spell and "Click to open " .. item.spell .. " and find it" or "Click to find it in the recipe list")
  end
  local learn = item.learn
  if ns.UI.OnRoute(learn) then collected(item) GameTooltip:Show() return end
  if learn then
    if learn.ask then addValue("Worth paying up to", ns.Rounded(learn.worth))
    elseif learn.from == "bags" or learn.from == "craft" then addValue("Would bring after the cut", ns.Money(learn.cost))
    else addValue("Costs", learn.costs and ns.Sources.CostText(learn.cost, learn.costs) or ns.Money(learn.cost)) end
    earning(learn)
    if learn.from == "drop" then addValue("Drops", ns.Collector.Chance(learn)) end
    if learn.skill then addValue("Needs", learn.prof .. " " .. learn.skill) end
    if learn.slots then addValue("Bag slots", "+" .. learn.slots) end
    if not learn.cap then addValue("Adds to each plan", ns.Signed(learn.gain, ns.Rounded)) end
    if learn.cap then addValue("Makes possible", ("+%d %s"):format(learn.room, learn.prof))
    elseif learn.points then addValue("Skill from each plan", ns.UI.Skill(learn.points, learn.prof))
    elseif not learn.ask then
      local plans = math.max(1, math.ceil(learn.cost / learn.gain))
      addValue("Pays back after", ns.Many(plans, "plan"))
    end
    local from = learn.slots and learn.from == "bags" and "your bags" or LESSONS[learn.from]
    addValue(learn.slots and "Get it from" or "Learn from", learn.place and learn.title or type(learn.who) == "string" and learn.who or from)
    GameTooltip_AddDisabledLine(GameTooltip, "Estimated from today's listings, less what your time and the trip are worth. "
      .. (learn.slots and "More room saves trips." or "Joins your plans once learned."))
    if learn.skill then GameTooltip_AddDisabledLine(GameTooltip, "What it costs to raise your skill is not counted.") end
    if learn.ask then GameTooltip_AddDisabledLine(GameTooltip, "Only the trainer tells his price. A visit is enough to know it.") end
    if learn.from == "vendor" or learn.from == "trainer" then
      GameTooltip_AddInstructionLine(GameTooltip, "Click to mark the nearest " .. learn.from .. " on your map")
    end
  end
  if l or learn or item.pass then GameTooltip_AddInstructionLine(GameTooltip, LEAVE_OUT) end
  if e then
    local at, t = e.at and date("*t", e.at), e.total
    if at or e.qty then addValue(d.lead, at and GameTime_GetFormattedTime(at.hour, at.min, true) or e.qty) end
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
