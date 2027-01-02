-- Describes the contents of a row under the mouse.
local _, ns = ...

local LEAVE_OUT = "Right-click or click its gear to skip it or never suggest it"

local function addValue(label, value) GameTooltip:AddDoubleLine(label, value, nil, nil, nil, HIGHLIGHT_FONT_COLOR:GetRGB()) end
ns.UI.TooltipValue = addValue

-- How each way to get a recipe or a bag is called, and who has it when nobody is named.
local SOURCES = { vendor = { "Sold by", "a vendor" }, trainer = { "Taught by", "a trainer" }, ah = { "Sold at the", "Auction House" },
  quest = { "Quest" }, drop = { "Drops from" }, bags = { "You have it", "in your bags" }, craft = { "Made by", "your plan" } }
local function sourceOf(way)
  local label, unnamed = unpack(SOURCES[way.from], 1, 2)
  local title = (way.place or way.from ~= "trainer") and way.title -- without a place, the title of a trainer is no name
  return label, way.from ~= "bags" and (title or type(way.who) == "string" and way.who) or unnamed
end
-- What a way costs, for the list and the tooltip. Nil when it costs nothing. have: also what we have of it.
function ns.UI.CostOf(way, have)
  if way.ask then return ns.Sources.PriceUnknown(way) end
  if way.costs and way.costs[1] or (way.cost or 0) > 0 then return ns.Sources.CostText(way.cost or 0, way.costs, have) end
end

local function earning(way)
  local targets = way and way.earns
  if not (targets and targets[1]) then return end
  local chain, points = way.chain, targets[1].qty
  local label = "To earn each missing point"
  if targets[2] then label, points = "To earn these balances together", 1 end
  local seconds = chain.seconds / points
  if seconds <= 0 then return addValue(label, ns.Money(chain.gold / points)) end
  addValue(label, ("%s and %s"):format(ns.Money(chain.gold / points), ns.Duration(seconds, "exact")))
end
-- A recipe, rank or bag to get: who has it, what it takes, and what it brings. On a route nothing tells what it earns.
local function lesson(item)
  local l, route = item.learn, ns.UI.OnRoute(item.learn)
  if not l.from then
    GameTooltip_AddNormalLine(GameTooltip, C_TradeSkillUI.GetRecipeSourceText(l.recipe) or "No addon you have knows where it comes from.")
    return
  end
  addValue(sourceOf(l))
  if l.from == "bags" or l.from == "craft" then
    if not route then addValue("Would bring after the cut", ns.Money(l.cost)) end
  else
    local cost = ns.UI.CostOf(l, true)
    if cost then addValue("Costs", cost) end
  end
  earning(l)
  if l.from == "drop" then addValue("Drops", ns.Collector.Chance(l)) end
  if type(item.short) == "string" then addValue("Needs", item.short) end
  for _, need in ipairs(l.needs or {}) do addValue("Needs", need) end
  if item.other then
    addValue("Next best", table.concat({ sourceOf(item.other) }, " "))
    if item.other.seconds and not (l.ask or item.other.ask) and (item.gap or 0) > 0 then addValue("Costs more", ns.Money(item.gap)) end
  end
  if l.slots then addValue("Bag slots", "+" .. l.slots) end
  if l.cap then addValue("Makes possible", ("+%d %s"):format(l.room, l.prof))
  elseif l.gain then
    addValue("Adds to each plan", ns.Signed(l.gain, ns.Rounded))
    if l.points then addValue("Skill from each plan", ns.UI.Skill(l.points, l.prof)) end
  end
  if l.farm then GameTooltip_AddDisabledLine(GameTooltip, "The time to farm it is not counted.") end
  if route then return end
  if l.ask then addValue("Worth paying up to", ns.Rounded(l.worth))
  elseif not (l.cap or l.points) then addValue("Pays back after", ns.Many(math.max(1, math.ceil(l.cost / l.gain)), "plan")) end
  GameTooltip_AddDisabledLine(GameTooltip, "Estimated from today's listings. "
    .. (l.slots and "More room saves trips." or "Joins your plans once learned."))
  if l.skill then GameTooltip_AddDisabledLine(GameTooltip, "What it costs to raise your skill is not counted.") end
end
-- What the mouse does here: the left click, then the menu.
local function clicks(item)
  local _, _, hint = ns.UI.ActionOf(item)
  if hint then GameTooltip_AddInstructionLine(GameTooltip, hint) end
  if item.line or item.learn or item.pass then GameTooltip_AddInstructionLine(GameTooltip, LEAVE_OUT) end
end

function ns.UI.RowTooltip(row)
  local d = row.data
  local item, e = d.item, d.item and d.item.logged
  local details = d.id or e or item and (item.learn or item.craft)
  local labelCut, noteCut, leadCut = row:GetFontString():IsTruncated(), row.note:IsTruncated(), row.lead:IsTruncated()
  if not (details or labelCut or noteCut or leadCut) then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if d.id then GameTooltip:SetItemByID(d.id) else GameTooltip_SetTitle(GameTooltip, d.text) end
  if d.id and labelCut then GameTooltip_AddNormalLine(GameTooltip, d.text) end
  if leadCut and not (item and item.seller) then GameTooltip_AddNormalLine(GameTooltip, d.lead) end -- a seller is named below
  if noteCut then GameTooltip_AddNormalLine(GameTooltip, d.note) end
  if not (details and item) then GameTooltip:Show() return end
  GameTooltip_AddBlankLineToTooltip(GameTooltip)
  if item.bags then
    if item.seller then addValue("Buy from", item.seller) end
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
    if l.output then
      addValue("Planned asking price", ns.Money(l.price))
      addValue(l.days and "Usual asking price" or "Lowest price without a loss", ns.Money(l.usual)) -- see ns.GoodsLine
    end
    if l.output and l.unitCost > 0 then
      GameTooltip_AddNormalLine(GameTooltip, ("A %s return after the auction cut."):format(FormatPercentageRounded(ns.Planner.Net(l.price) / l.unitCost - 1)))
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
  local today = item.today
  if today then
    addValue("Lowest price now", ns.Money(today.now))
    addValue("Price a plan counts on", ns.Money(today.ask))
    addValue("Costs to make", ns.Money(today.cost))
    GameTooltip_AddDisabledLine(GameTooltip, "Left out: today's price is higher than usual and may not last.")
  end
  if item.learn then lesson(item) end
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
  clicks(item)
  GameTooltip:Show()
end
