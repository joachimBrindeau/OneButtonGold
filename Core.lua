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
local wanted -- the player asked for a plan, but some professions must be opened first
local scanning -- or Auctionator is still reading the prices

function C.MakePlan()
  local unread = ns.Sources.UnreadProfession()
  wanted = unread ~= nil
  if unread then
    ns.Say(("Open %s first, so that the plan can use its recipes. The button does it."):format(unread))
    return ns.Refresh()
  end
  local scan = Auctionator.State.IncrementalScanFrameRef
  scanning = scan and scan.doingFullScan
  if scanning then return ns.Refresh() end
  local opps, cache = ns.Sources.Opportunities(), {}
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
  local plan = P.Plan(opps, {
    recipes = ns.Sources.Recipes(), skip = ns.db.never, sales = function(id) return ns.Sources.Sales(ns.Name(id)) end,
    have = function(id) return ns.Bags(id) + (ns.char.listed[id] or 0) end, free = ns.Incoming, vendor = ns.Sources.VendorPrice,
    deposit = function(id) return ns.db.deposit[id] or 0 end, price = price,
  }, C.Budget())
  if ns.Sources.changed then return ns.Say("Auctionator has changed and I cannot read its price history. I need an update to make a new plan.") end
  local paid = ns.char.paid
  for id in pairs(paid) do
    if ns.Bags(id) + ns.Bank(id) + (ns.char.mail[id] or 0) + (ns.char.listed[id] or 0) == 0 then paid[id] = nil end
  end
  for _, l in ipairs(plan.lines) do l.unitCost = math.max(l.unitCost, paid[l.output] or 0) end
  -- Goods made earlier but not posted yet stay in the new plan.
  for _, old in ipairs(ns.Lines()) do
    if old.toPost > 0 then
      local same
      for _, l in ipairs(plan.lines) do if l.output == old.output and not l.part then same = l end end
      if same then same.toPost, same.unitCost = old.toPost, math.max(same.unitCost, old.unitCost)
      else old.left, old.profit = 0, 0 table.insert(plan.lines, old) end
    end
  end
  ns.char.plan = plan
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

Auctionator.API.v1.RegisterForDBUpdate("NextGold", function() if scanning then C.MakePlan() end end)
ns.On("AUCTION_HOUSE_CLOSED", function() scanning = nil ns.Refresh() end) -- Auctionator says that its scan failed

function C.Skip(line, forever)
  if forever then ns.db.never[line.key] = true end
  for i, l in ipairs(ns.Lines()) do if l == line then table.remove(ns.char.plan.lines, i) break end end
  ns.Auction.Reset()
  ns.Refresh()
end

---------------------------------------------------------------- next step

-- The window lets the player cast the spell: addon code may not open a profession.
local function openProfession(prof)
  return { phase = "craft", text = "Open " .. prof, spell = ns.Sources.OpeningSpell(prof), wait = true }
end

-- Nothing to do right here: say where to go.
local function directions()
  local function go(phase, text) return { phase = phase, text = text, wait = true } end
  local function buy(id, qty)
    local seen = ns.db.vendor[id]
    -- With few in stock, only the vendor we saw is known to have them.
    local near = not (seen and seen.stock) and ns.Sources.NearestVendor(id)
    local step = go("buy", ("Buy %d %s from %s"):format(qty, ns.Name(id), near and near.name or seen and seen.who or "a vendor"))
    if near and C_Map.CanSetUserWaypointOnMap(near.map) then
      step.wait, step.away = nil, true
      step.run = function()
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(near.map, near.x, near.y))
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        ns.Say(("%s is marked on your map."):format(near.name))
      end
    end
    return step
  end
  if next(ns.char.mail) then return go("collect", "Collect your purchases at a mailbox") end
  for _, s in ipairs(P.Shortages(ns.Lines(), function(id) return ns.Incoming(id) - ns.Bank(id) end)) do
    local n = math.min(s.qty, ns.Bank(s.id))
    if n > 0 then return go("buy", ("Get %d %s from your bank"):format(n, ns.Name(s.id))) end
  end
  for _, line in ipairs(ns.Lines()) do
    if line.kind == "craft" and ns.Craft.Craftable(line) > 0 then return openProfession(line.prof) end
  end
  local ah
  for _, s in ipairs(P.Shortages(ns.Lines(), ns.Incoming)) do
    if s.source == "vendor" then return buy(s.id, s.qty) end
    ah = true
  end
  for _, line in ipairs(ns.Lines()) do
    if line.kind == "vendor" and line.left > 0 then return buy(line.output, line.left) end
  end
  if ah then return go("buy", "Go to the Auction House to buy") end
  for _, line in ipairs(ns.Lines()) do
    if line.toPost > 0 and not line.held then return go("post", "Go to the Auction House to post") end
  end
  local unread = ns.Sources.UnreadProfession()
  if unread then return openProfession(unread) end
end

function C.NextStep()
  local at = ns.at
  P.Parts(ns.Lines(), ns.Incoming)
  local plan = { phase = "plan", text = "Make a plan", run = C.MakePlan }
  if wanted then
    local unread = ns.Sources.UnreadProfession()
    return unread and openProfession(unread) or plan
  end
  if scanning then return { phase = "plan", text = "Scanning prices...", wait = true } end
  return (at.mail and ns.Mail.Step())
    or (at.merchant and ns.Merchant.Step())
    or (at.ah and ns.Auction.Step())
    or ns.Craft.Step()
    or directions()
    or plan
end

function C.Run()
  local step = C.NextStep()
  if step.run and not step.wait then step.run() end
  ns.Refresh()
end

-- The four rows of the window. Items to buy also tell what is already in the bags and in the mail.
function C.Phases()
  P.Parts(ns.Lines(), ns.Incoming)
  local buy, craft, post, mail, cost = {}, {}, {}, {}, 0
  local shown = ns.Sources.OpenProfession()
  for _, s in ipairs(P.Shortages(ns.Lines(), ns.Incoming)) do
    buy[#buy + 1] = { id = s.id, qty = s.qty, bags = ns.Free(s.id), mail = ns.char.mail[s.id] or 0,
      shop = s.source == "ah" and ns.at.ah or nil } -- can be shown in Auctionator
    cost = cost + s.qty * s.unit
  end
  for _, l in ipairs(ns.Lines()) do
    if l.kind == "vendor" and l.left > 0 then
      buy[#buy + 1] = { id = l.output, qty = l.left, bags = l.toPost, mail = 0, line = l }
      cost = cost + l.left * l.unitCost
    elseif l.left > 0 then
      -- A part has no price and cannot be skipped. spell opens the profession, or would close it when it is open.
      craft[#craft + 1] = { id = l.output, qty = l.left * l.yield, line = not l.part and l or nil, craft = l,
        spell = l.prof ~= shown and ns.Sources.OpeningSpell(l.prof) or nil }
    end
    if l.toPost > 0 then post[#post + 1] = { id = l.output, qty = l.toPost, line = l } end
  end
  for id, qty in pairs(ns.char.mail) do mail[#mail + 1] = { id = id, qty = qty } end
  return {
    { key = "buy", label = "Buy", items = buy, note = cost > 0 and ns.Money(cost) or nil },
    { key = "collect", label = "Collect", items = mail },
    { key = "craft", label = "Craft", items = craft },
    { key = "post", label = "Post", items = post },
  }
end
