-- The plan and the next step: decides what to do, and does it when the player clicks.
local _, ns = ...
local P = ns.Planner
local C = {}
ns.Core = C

---------------------------------------------------------------- plan

function C.Budget() return math.min(ns.char.budget or math.floor(GetMoney() / 2), GetMoney()) end
function C.SetBudget(copper) ns.char.budget = copper end

-- Why a plan is empty, counted per product, so that the player knows what would help.
local function whyEmpty(opps, price)
  local unseen, young = 0, 0
  for _, o in ipairs(opps) do
    local sale = price(o.output)
    if not sale then unseen = unseen + 1 elseif sale.days < P.MIN_DAYS then young = young + 1 end
  end
  return ("Nothing to make or resell now. Of %d products, %d were not in the last scan, %d have under %d days of prices in Auctionator, and %d cannot be made at a good enough profit."):format(
    #opps, unseen, young, P.MIN_DAYS, #opps - unseen - young)
end

local tries = 0 -- how often we waited for the game to load items, which it does after it starts
local scanning -- or Auctionator is still reading the prices

-- Auctionator's scan, which exists once the Auction House was open.
local function scanner() return Auctionator.State.IncrementalScanFrameRef end
function C.Scanning() return scanner() and scanner().doingFullScan or false end
function C.CanScan() return ns.at.ah and scanner() and not C.Scanning() or false end
function C.Scan()
  if C.CanScan() then scanner():InitiateScan() end
  ns.Refresh()
end

function C.MakePlan()
  scanning = C.Scanning()
  if scanning or ns.Sources.UnreadProfession() then return ns.Refresh() end
  local opps, cache = ns.Sources.Opportunities(), {}
  local lessons = ns.Sources.Learnable()
  if ns.Sources.loading and tries < 5 then
    if tries == 0 then ns.Say("Loading your items, the plan follows in a moment.") end
    tries = tries + 1
    local try = tries
    return C_Timer.After(1, function() if tries == try then C.MakePlan() end end)
  end
  tries = 0
  local function price(id)
    if cache[id] == nil then cache[id] = ns.Sources.Price(id) or false end
    return cache[id] or nil
  end
  local env = {
    recipes = ns.Sources.Recipes(), skip = ns.db.never, sales = function(id) return ns.Sources.Sales(ns.Name(id)) end,
    have = function(id) return ns.Bags(id) + (ns.char.listed[id] or 0) end, free = ns.Incoming, vendor = ns.Sources.VendorPrice,
    deposit = function(id) return ns.db.deposit[id] or 0 end, price = price,
  }
  local plan = P.Plan(opps, env, C.Budget())
  if ns.Sources.changed then return ns.Say("Auctionator has changed and I cannot read its price history. I need an update to make a new plan.") end
  ns.char.learn = P.Learn(opps, lessons, env, C.Budget(), plan.profit)
  local paid = ns.char.paid
  for id in pairs(paid) do
    if ns.Bags(id) + ns.Bank(id) + (ns.char.mail[id] or 0) + (ns.char.listed[id] or 0) == 0 then paid[id] = nil end
  end
  for _, l in ipairs(plan.lines) do l.unitCost = math.max(l.unitCost, paid[l.output] or 0) end
  -- Goods made earlier but not posted yet stay in the new plan.
  local before = ns.Lines()
  ns.char.plan = plan
  for _, old in ipairs(before) do
    if old.toPost > 0 then
      local same = ns.Line(old.output)
      if same then same.toPost, same.unitCost = old.toPost, math.max(same.unitCost, old.unitCost)
      else old.left, old.profit = 0, 0 table.insert(plan.lines, old) end
    end
  end
  ns.Auction.Reset()
  if #plan.lines == 0 then
    local age = ns.Sources.ScanAge()
    ns.Say(not next(ns.char.recipes) and "Open each of your professions once so I can learn your recipes."
      or (not age or age > 86400) and "I need prices from the last day. Scan with Auctionator at the Auction House, then plan again."
      or ns.Sources.loading and #opps == 0 and "The game has not loaded your items yet. Click Plan again in a moment."
      or whyEmpty(opps, price))
  end
  ns.Refresh()
end

Auctionator.API.v1.RegisterForDBUpdate("NextGold", function() if scanning then C.MakePlan() else ns.Refresh() end end)
ns.On("AUCTION_HOUSE_CLOSED", function() scanning = nil ns.Refresh() end) -- Auctionator says that its scan failed

function C.Skip(line, forever)
  if forever then ns.db.never[line.key] = true end
  for i, l in ipairs(ns.Lines()) do if l == line then table.remove(ns.char.plan.lines, i) break end end
  ns.Auction.Reset()
  ns.Refresh()
end

---------------------------------------------------------------- next step

-- Marks the nearest vendor of an item on the map. Nil when there is none to mark.
local function pin(near)
  if not near or not C_Map.CanSetUserWaypointOnMap(near.map) then return end
  return function()
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(near.map, near.x, near.y))
    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    ns.Say(("%s is marked on your map."):format(near.name))
  end
end
function C.PinLesson(learn)
  local run = learn.from == "vendor" and pin(ns.NearestVendor(learn.item))
  if run then run() end
end

-- The window lets the player cast the spell: addon code may not open a profession.
local function openProfession(prof)
  return { phase = "craft", text = "Open " .. prof, spell = ns.Sources.OpeningSpell(prof) }
end

-- Nothing to do right here: say where to go.
local function directions()
  local function buy(id, qty)
    local seen = ns.db.vendor[id]
    -- With few in stock, only the vendor we saw is known to have them.
    local near = not (seen and seen.stock) and ns.NearestVendor(id)
    local step = ns.Step("vendor", ("Buy %d %s from %s"):format(qty, ns.Name(id), near and near.name or seen and seen.who or "a vendor"))
    step.run = pin(near)
    step.away = step.run and true
    return step
  end
  if next(ns.char.mail) then return ns.Step("collect", "Collect your purchases at a mailbox") end
  for _, s in ipairs(ns.Shortages(function(id) return ns.Incoming(id) - ns.Bank(id) end)) do
    local n = math.min(s.qty, ns.Bank(s.id))
    if n > 0 then return ns.Step(s.source, ("Get %d %s from your bank"):format(n, ns.Name(s.id))) end
  end
  for _, line in ipairs(ns.Lines()) do
    if line.kind == "craft" and ns.Craft.Craftable(line) > 0 then return openProfession(line.prof) end
  end
  local ah
  for _, s in ipairs(ns.Shortages()) do
    if s.source == "vendor" then return buy(s.id, s.qty) end
    ah = true
  end
  for _, line in ipairs(ns.Lines()) do
    if line.kind == "vendor" and line.left > 0 then return buy(line.output, line.left) end
  end
  if ah then return ns.Step("ah", "Go to the Auction House to buy") end
  for _, line in ipairs(ns.Lines()) do
    if line.toPost > 0 and not line.held then return ns.Step("post", "Go to the Auction House to post") end
  end
end

function C.NextStep()
  local at = ns.at
  -- Nothing else before all recipes are known. With professions, the window is locked and lists them.
  local unread = ns.Sources.UnreadProfession()
  if unread then
    local step = openProfession(unread)
    step.professions = ns.Sources.Professions()
    return step
  end
  P.Parts(ns.Lines(), ns.Incoming)
  if scanning then return ns.Step("plan", "Scanning prices...") end
  return (at.mail and ns.Mail.Step())
    or (at.merchant and ns.Merchant.Step())
    or (at.ah and ns.Auction.Step())
    or ns.Craft.Step()
    or directions()
    or ns.Step("plan", "Make a plan", C.MakePlan)
end

function C.Run()
  local step = C.NextStep()
  if step.run then step.run() end
  ns.Refresh()
end

ns.On("SKILL_LINES_CHANGED", ns.Refresh) -- a profession was learned

-- The rows of the window, one for each place to buy. qty is what is left to do, done what is behind us.
-- Items to buy also tell what is already in the bags and in the mail.
function C.Phases()
  local buy, cost, craft, post, mail = { vendor = {}, ah = {} }, { vendor = 0, ah = 0 }, {}, {}, {}
  local function add(from, item, unit)
    table.insert(buy[from], item)
    cost[from] = cost[from] + item.qty * unit
  end
  local shown = ns.Sources.OpenProfession()
  for _, s in ipairs(ns.Shortages()) do
    add(s.source, { id = s.id, qty = s.qty, bags = ns.Free(s.id), mail = ns.char.mail[s.id] or 0,
      shop = s.source == "ah" and ns.at.ah or nil }, s.unit) -- shop: can be shown in Auctionator
  end
  for _, l in ipairs(ns.Lines()) do
    if l.kind == "vendor" and l.left > 0 then
      add("vendor", { id = l.output, qty = l.left, bags = l.toPost, mail = 0, line = l }, l.unitCost)
    elseif l.left > 0 then
      -- A part has no price and cannot be skipped. spell opens the profession, or would close it when it is open.
      craft[#craft + 1] = { id = l.output, qty = l.left * l.yield, done = not l.part and (l.runs - l.left) * l.yield or nil, line = not l.part and l or nil, craft = l,
        spell = l.prof ~= shown and ns.Sources.OpeningSpell(l.prof) or nil }
    end
    if l.toPost > 0 then post[#post + 1] = { id = l.output, qty = l.toPost, line = l } end
  end
  for id, qty in pairs(ns.char.mail) do mail[#mail + 1] = { id = id, qty = qty } end
  local phases = {
    { key = "vendor", label = "Buy from vendor", items = buy.vendor, note = cost.vendor > 0 and ns.Money(cost.vendor) or nil },
    { key = "ah", label = "Buy from Auction House", items = buy.ah, note = cost.ah > 0 and ns.Money(cost.ah) or nil },
    { key = "collect", label = "Collect", items = mail },
    { key = "craft", label = "Craft", items = craft },
    { key = "post", label = "Post", items = post },
  }
  local learn = {}
  for _, l in ipairs(ns.char.learn or {}) do
    if not ns.Sources.Knows(l.recipe) then learn[#learn + 1] = { id = l.item or l.output, qty = 1, learn = l } end
  end
  if #learn > 0 then phases[#phases + 1] = { key = "learn", label = "Worth learning", items = learn } end
  return phases
end
