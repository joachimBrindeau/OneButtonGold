-- The plan and the next step: decides what to do, and does it when the player clicks.
local _, ns = ...
local P = ns.Planner
local C = {}
ns.Core = C

---------------------------------------------------------------- plan

function C.Budget() return math.min(ns.char.budget or math.floor(GetMoney() / 2), GetMoney()) end
function C.SetBudget(copper) ns.char.budget = copper end

-- Why a plan is empty and what to do, as two rows for the window: only the reason that most products share.
local function whyEmpty(opps, price)
  if #opps == 0 then return { { "Nothing to make or resell yet" }, { "Learn a crafting profession or visit a vendor" } } end
  local unseen, young, days = 0, 0, 0
  for _, o in ipairs(opps) do
    local sale = price(o.output)
    if not sale then unseen = unseen + 1
    elseif sale.days < P.MIN_DAYS then young, days = young + 1, math.max(days, sale.days) end
  end
  local poor = #opps - unseen - young
  if young > 0 and young >= math.max(unseen, poor) then
    return { { ("Learning prices: day %d of %d"):format(days, P.MIN_DAYS) }, { "Scan once a day" } }
  end
  local seen = poor >= unseen
  return { { seen and "Not enough profit" or "Not in the last scan", ("%d of %d"):format(seen and poor or unseen, #opps) },
    { "Try again after a later scan" } }
end

local RETRY, TRIES = 0.25, 20 -- seconds between looks at what the game still loads, and how often we look
local tries = 0 -- how often the plan being made has waited
local waiting -- a plan was asked for during a scan: it is made when the scan is done
local progress -- of a scan by Auctionator, in percent
local arrived -- the Auction House was just opened: "new" until prices and plan are looked at, "planning" until the plan is made

-- Auctionator's scan, which exists once the Auction House was open.
local function scanner() return Auctionator.State.IncrementalScanFrameRef end
function C.Scanning() return ns.at.ah and progress ~= nil end
function C.CanScan() return ns.at.ah and scanner() and not C.Scanning() or false end
function C.Scan()
  if C.CanScan() then scanner():InitiateScan() end
  ns.Refresh()
end

-- Meanwhile we search for nothing: Auctionator would drop the prices it has read so far.
function C.ScanStep() return ns.Step("plan", ("Scanning prices (%d%%)..."):format(progress), nil, "Auctionator is reading all prices") end

-- True when there are newer prices than those of this time.
local function newer(at)
  local age = ns.Sources.ScanAge()
  return at and age and not C.Scanning() and time() - age > at or false
end
-- True when there are newer prices than the plan was made with.
function C.Stale() return newer(ns.char.plan and ns.char.plan.at) end

-- Work in progress, which a new plan must not replace: goods to post, or materials paid at the Auction House.
local function busy()
  for _, l in ipairs(ns.Lines()) do
    if ns.ReadyToPost(l) or l.left > 0 and ns.char.plan.bought then return true end
  end
end

-- A plan that newer prices may replace by themselves, with the same amount. A new round asks for the amount.
local function open()
  if not (ns.char and ns.char.plan) or busy() then return false end
  for _, l in ipairs(ns.Lines()) do if l.left > 0 or l.toPost > 0 then return true end end
  return #ns.Lines() == 0
end
-- A plan in progress stays, at the new prices. Once per scan: what we look up later is newer.
local function reprice()
  local plan = ns.char and ns.char.plan
  if not plan or not newer(plan.priced or plan.at) then return end
  plan.priced = time()
  for _, l in ipairs(plan.lines) do
    local sale = not l.part and ns.Sources.Price(l.output)
    if sale then
      local _, _, unit, sales = ns.Sources.Sales(ns.Name(l.output))
      P.Reprice(l, P.Ask(sale, unit, sales))
    end
  end
end
function C.Fresh()
  if waiting or open() and C.Stale() then return C.MakePlan() end
  reprice()
  ns.Refresh()
end

-- At the Auction House, once per visit: scan when Auctionator finds its prices old, then plan. Goods are posted first.
function C.Arrive()
  if arrived ~= "new" or not scanner() or busy() then return end
  arrived = "planning"
  if scanner():IsAutoscanReady() then C.Scan() end
  C.Fresh()
end

-- Asks how much to invest, in the game's own money popup, and plans with it.
local function accept(dialog)
  local copper = MoneyInputFrame_GetCopper(dialog.MoneyInputFrame)
  if copper <= 0 then return true end -- stays open
  C.SetBudget(copper)
  C.MakePlan()
end
StaticPopupDialogs.NEXTGOLD_PLAN = {
  text = "How much do you want to invest?", button1 = "Make a plan", button2 = CANCEL,
  hasMoneyInputFrame = 1, timeout = 0, hideOnEscape = 1,
  OnShow = function(dialog) MoneyInputFrame_SetCopper(dialog.MoneyInputFrame, C.Budget()) end,
  OnHide = function(dialog) MoneyInputFrame_ResetMoney(dialog.MoneyInputFrame) end,
  OnAccept = accept,
  EditBoxOnEnterPressed = function(box)
    local dialog = box:GetParent():GetParent()
    if not accept(dialog) then dialog:Hide() end
  end,
}
function C.AskPlan() StaticPopup_Show("NEXTGOLD_PLAN") end

-- What is worth learning besides this plan. It may take longer to load, so it follows the plan.
local function advise(plan, opps, env, try)
  if ns.char.plan ~= plan then return end
  ns.Sources.loading = false
  local lessons = ns.Sources.Learnable()
  if ns.Sources.loading and try < TRIES then
    return C_Timer.After(RETRY, function() advise(plan, opps, env, try + 1) end)
  end
  ns.char.learn = P.Learn(opps, lessons, env, C.Budget(), plan)
  ns.Refresh()
end

-- Goods made earlier but not posted yet: they stay when the plan goes.
local function unposted()
  local kept = {}
  for _, l in ipairs(ns.Lines()) do
    if l.toPost > 0 then
      l.left, l.spend, l.profit, l.share = 0, 0, 0, 0 -- no part of what the next plan costs and gains
      kept[#kept + 1] = l
    end
  end
  return kept
end

-- Planning asks for the same item many times: read it once per plan.
local function cached(read)
  local known = {}
  return function(id)
    if known[id] == nil then known[id] = read(id) or false end
    return known[id] or nil
  end
end

function C.Planning() return tries > 0 end
function C.MakePlan()
  waiting = C.Scanning()
  if waiting or ns.Sources.UnreadProfession() then
    tries = 0
    return ns.Refresh()
  end
  local opps, price = ns.Sources.Opportunities(), cached(ns.Sources.Price)
  local trip = cached(ns.Time.Trip)
  ns.Time.busy = false
  for _, o in ipairs(opps) do
    for _, i in ipairs(o.inputs) do if ns.Sources.VendorPrice(i[1]) then trip(i[1]) end end
  end
  if (ns.Sources.loading or ns.Time.busy) and tries < TRIES then
    tries = tries + 1
    local try = tries
    C_Timer.After(RETRY, function() if tries == try then C.MakePlan() end end)
    return ns.Refresh()
  end
  tries = 0
  local env = {
    recipes = ns.Sources.Recipes(), skip = ns.db.never, sales = function(id) return ns.Sources.Sales(ns.Name(id)) end,
    have = function(id) return ns.Bags(id) + (ns.char.listed[id] or 0) end, free = ns.Incoming, vendor = ns.Sources.VendorPrice,
    deposit = function(id) return ns.db.deposit[id] or 0 end, price = price, rate = cached(ns.Sources.SaleRate),
    seconds = ns.Sources.CastTime, most = ns.Most,
    errand = function(todo, kind, id) -- every plan goes to the Auction House and the mailbox: only vendors are a choice
      ns.Time.Add(todo, kind, id)
      if kind == "vendor" then todo[trip(id).stop] = trip(id).seconds end
    end,
  }
  local plan = P.Plan(opps, env, C.Budget())
  if ns.Sources.changed then
    ns.Say("Auctionator has changed and I cannot read its price history. I need an update to make a new plan.")
    return ns.Refresh()
  end
  local paid = ns.char.paid
  for id in pairs(paid) do
    if env.have(id) + ns.Bank(id) + (ns.char.mail[id] or 0) == 0 then paid[id] = nil end
  end
  for _, l in ipairs(plan.lines) do l.unitCost = math.max(l.unitCost, paid[l.output] or 0) end
  if #plan.lines > 0 then ns.Log("planned", { copper = -plan.spend, gain = plan.profit }) end
  local kept = unposted()
  ns.char.plan, plan.at, plan.budget = plan, time(), C.Budget()
  ns.Time.Mark() -- the scan and the choice of the amount are not part of it
  for _, old in ipairs(kept) do
    local new = ns.Line(old.output)
    if new then new.toPost, new.unitCost = old.toPost, math.max(new.unitCost, old.unitCost)
    else table.insert(plan.lines, old) end
  end
  ns.Auction.Reset()
  if #plan.lines == 0 then
    local age = ns.Sources.ScanAge()
    plan.why = (not age or age > ns.Sources.OLD) and { { "Prices are too old" }, { "Scan at the Auction House for a new plan" } }
      or ns.Sources.loading and #opps == 0 and { { "Your items are still loading" }, { "Click Make a plan in a moment" } }
      or whyEmpty(opps, price)
  end
  if arrived == "planning" then arrived = nil ns.Opened("ah", AuctionHouseFrame) end -- opens the window
  advise(plan, opps, env, 0)
  ns.Refresh()
end

-- Both kinds of scan, whoever started it. Before the next one, which must find the scan done.
local summary, full = Auctionator.IncrementalScan.Events, Auctionator.FullScan.Events
Auctionator.EventBus:Register({ ReceiveEvent = function(_, event, part)
  local before = progress
  progress = event ~= summary.ScanComplete and event ~= full.ScanComplete and math.floor((part or 0) * 100) or nil
  if before and progress then
    if progress ~= before and ns.UI then ns.UI.ShowStep() end -- the list stays the same
  else ns.Refresh() end
end }, { summary.ScanStart, summary.ScanProgress, summary.ScanComplete, full.ScanStart, full.ScanProgress, full.ScanComplete })
Auctionator.API.v1.RegisterForDBUpdate("NextGold", C.Fresh)
ns.On("AUCTION_HOUSE_SHOW", function() arrived = "new" end)
ns.On("AUCTION_HOUSE_CLOSED", function() waiting, progress, arrived = nil, nil, nil ns.Refresh() end) -- this ends a scan

-- Drops the plan. Goods still to post stay, and so does what we paid. Without a time (at), no new plan follows by itself.
function C.Reset()
  waiting, tries = nil, 0
  ns.char.plan, ns.char.learn = { lines = unposted(), spend = 0, profit = 0 }, nil
  ns.Auction.Reset()
  ns.Refresh()
end

-- Asks first when paid materials would be left without their plan.
StaticPopupDialogs.NEXTGOLD_RESET = {
  text = "You already paid for materials of this plan. Drop it?", button1 = "Drop the plan", button2 = CANCEL,
  timeout = 0, hideOnEscape = 1, OnAccept = function() C.Reset() end,
}
function C.AskReset()
  for _, l in ipairs(ns.Lines()) do
    if l.left > 0 and ns.char.plan.bought then return StaticPopup_Show("NEXTGOLD_RESET") end
  end
  C.Reset()
end

function C.Skip(line, forever)
  if forever then ns.db.never[line.key] = true end
  for i, l in ipairs(ns.Lines()) do if l == line then table.remove(ns.char.plan.lines, i) break end end
  ns.Auction.Reset()
  ns.Refresh()
end

-- never: true to leave this out of all plans, nil to allow it again.
function C.Never(key, never)
  ns.db.never[key] = never
  ns.Refresh()
end

---------------------------------------------------------------- next step

-- TomTom does not follow the game's mark, so it gets the same point. Other navigation addons can follow the mark.
local arrow -- our point in TomTom, which does not save it
local function point(near)
  if arrow then TomTom:RemoveWaypoint(arrow) end
  local uid = near and TomTom and TomTom:AddWaypoint(near.map, near.x, near.y,
    { title = near.name, from = "NextGold", persistent = false, silent = true })
  arrow = uid and uid.from == "NextGold" and uid or nil -- TomTom returns the point of another when it is the same
end

-- ours: a mark that follows the steps. Saved, to tell it from one of the player.
local function mark(near, ours)
  ns.char.marked = ours and { map = near.map, x = near.x, y = near.y } or nil
  C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(near.map, near.x, near.y))
  C_SuperTrack.SetSuperTrackedUserWaypoint(true)
  point(near)
end
local function markByClick(near, ours)
  mark(near, ours)
  ns.Say(near.name .. " is marked on your map.")
end
local function canMark(near) return near and C_Map.CanSetUserWaypointOnMap(near.map) end

local function same(a, b)
  if not a or not b then return a == b end
  return a.map == b.map and math.abs(a.x - b.x) < 0.001 and math.abs(a.y - b.y) < 0.001
end
local function current()
  local p = C_Map.GetUserWaypoint()
  return p and { map = p.uiMapID, x = p.position.x, y = p.position.y }
end

-- Points the way to the next step by itself, and removes our mark when we are there.
-- A mark of the player is only replaced by a click.
function C.Guide(step)
  local near, ours, now = step.near, ns.char.marked, current()
  if arrow and not same(now, { map = arrow[1], x = arrow[2], y = arrow[3] }) then point() end -- its mark is gone
  if same(near, ours) then
    if near and not arrow and same(now, ours) then point(near) end -- after a /reload
    return
  end
  if now and not same(now, ours) then return end
  if near then return mark(near, true) end
  ns.char.marked = nil
  point()
  if now then C_Map.ClearUserWaypoint() end
end

-- A step elsewhere, with the place to go to when it is known. A click marks it again.
local function go(phase, text, near)
  local step = ns.Step(phase, text)
  if canMark(near) then
    step.near = near
    step.run = function() markByClick(near, true) end
  end
  return step
end

function C.PinLesson(learn)
  local near = learn.from == "vendor" and ns.Nearest(learn.item)
  if canMark(near) then markByClick(near) end -- chosen by the player, so it stays
end

-- The window lets the player cast the spell: addon code may not open a profession.
local function openProfession(prof, text, about)
  return { phase = "craft", text = text or "Open " .. prof, about = about, spell = ns.Sources.OpeningSpell(prof) }
end

-- Nothing to do right here: say where to go. What does not fit in the bags is passed over, because crafting and
-- posting make room. So goods to post go before fetching what fits only in part. Only when nothing else is left, the
-- player must make room.
local function directions()
  local function post(inBags)
    for _, line in ipairs(ns.Lines()) do
      if ns.ReadyToPost(line) and (not inBags or ns.Bags(line.output) > 0) then
        return go("post", "Go to the Auction House to post", ns.Nearest("Auctioneer"))
      end
    end
  end
  local tight, count = ns.Mail.TooBig() -- the first item that does not fit, and how many of it
  local atMailbox = tight -- so going there does not help
  local function noRoom(id, qty) if qty > 0 and not tight then tight, count = id, qty end end
  local function fits(id, qty) -- how many of them, or nil
    local fit = math.min(qty, ns.Room(id))
    if fit > 0 then return fit end
    noRoom(id, qty)
  end
  local function buy(id, qty)
    local seen = ns.db.vendor[id]
    -- With few in stock, only the vendor we saw is known to have them.
    local near = not (seen and seen.stock) and ns.Nearest(id)
    local step = go("vendor", ("Buy %d %s from %s"):format(qty, ns.Name(id), near and near.name or seen and seen.who or "a vendor"), near)
    step.about = seen and seen.stock and ("%d in stock when you last looked"):format(seen.stock) or nil
    return step
  end
  for id, qty in pairs(ns.char.mail) do
    if not atMailbox and fits(id, qty) then return go("collect", "Collect your purchases at a mailbox", ns.Nearest("Mailbox")) end
  end
  for _, s in ipairs(ns.Shortages(function(id) return ns.Incoming(id) - ns.Bank(id) end)) do
    local qty = math.min(s.qty, ns.Bank(s.id))
    local n = fits(s.id, qty)
    if n then return n < qty and post(true) or go(s.source, ("Get %d %s from your bank"):format(n, ns.Name(s.id)), ns.Nearest("Banker")) end
  end
  for _, line in ipairs(ns.Lines()) do
    if line.kind == "craft" then
      local n, cramped = ns.Craft.Craftable(line)
      if n > 0 then -- the same click starts the craft
        return openProfession(line.prof, ("Craft %d %s"):format(n * line.yield, ns.Name(line.output)), "Opens " .. line.prof)
      end
      if cramped then noRoom(line.output, line.yield) end
    end
  end
  local ah
  for _, s in ipairs(ns.Shortages()) do
    local fit = fits(s.id, s.qty)
    if fit and fit < s.qty and post(true) then return post(true) end
    if fit and s.source == "vendor" then return buy(s.id, fit) end
    ah = ah or fit
  end
  for _, line in ipairs(ns.Lines()) do
    local fit = line.kind == "vendor" and fits(line.output, line.left)
    if fit then return fit < line.left and post(true) or buy(line.output, fit) end
  end
  if ah then return go("ah", "Go to the Auction House to buy", ns.Nearest("Auctioneer")) end
  local posting = post()
  if posting then return posting end
  if tight then
    local slots = ns.SlotsShort(tight, count)
    return ns.Step("room", slots == 1 and "Free 1 bag slot" or ("Free %d bag slots"):format(slots), nil,
      ("No room for %d %s"):format(count, ns.Name(tight)))
  end
end

-- What to do once before planning, as a list for the window. Nil when all is done. A missing scan hides no plan.
local function setup()
  local todo, scanned = ns.Sources.Professions(), ns.Sources.ScanAge() ~= nil
  if not ns.Sources.UnreadProfession() and (scanned or #ns.Lines() > 0) then return end
  todo[#todo + 1] = { name = "Scan prices at the Auction House", read = scanned }
  return todo
end

-- Without any scan there is nothing to plan with.
local function firstScan()
  if ns.Sources.ScanAge() then return end
  if C.CanScan() then return ns.Step("plan", "Scan prices", C.Scan, "Reads what everything sells for") end
  return go("plan", "Go to the Auction House to scan prices", ns.Nearest("Auctioneer"))
end

local function nextStep()
  local at = ns.at
  -- Nothing else before all recipes are known.
  local unread = ns.Sources.UnreadProfession()
  if unread then return openProfession(unread) end
  if C.Planning() then return ns.Step("plan", "Making your plan...") end
  ns.Mail.Forget()
  P.Parts(ns.Lines(), ns.Incoming)
  local here = (at.mail and ns.Mail.Step())
    or (at.merchant and ns.Merchant.Step())
    or (at.ah and ns.Auction.Step())
    or ns.Craft.Step()
  if ns.char.plan then P.Total(ns.char.plan) end -- after the steps, which can change it
  if here then here.here = true return here end
  return directions() or firstScan() or ns.Step("plan", "Make a plan", C.AskPlan)
end

-- With setup, the window is locked and shows that list.
function C.NextStep()
  local step = nextStep()
  step.setup = setup()
  return step
end

function C.Run()
  local step = C.NextStep()
  if step.run then step.run() end
  ns.Refresh()
end

ns.On("SKILL_LINES_CHANGED", ns.Refresh) -- a profession was learned
ns.On("ZONE_CHANGED_NEW_AREA", ns.Refresh) -- another vendor may be nearer now

-- Recipes worth learning that the player neither knows nor refused.
local function lessons()
  local out = {}
  for _, l in ipairs(ns.char.learn or {}) do
    if not ns.Sources.Knows(l.recipe) and not ns.db.never[ns.RecipeKey(l.recipe)] then
      out[#out + 1] = { id = l.item or l.output, qty = 1, learn = l }
    end
  end
  return out
end

-- What the player never wants, as far as this character knows it.
local function refused()
  local out = {}
  for key in pairs(ns.db.never) do
    local id = tonumber(key:sub(2))
    if key == ns.RecipeKey(id) then
      local recipe = ns.char.recipes[id] or ns.char.lessons[id]
      id = recipe and recipe.output
    end
    if id then out[#out + 1] = { id = id, qty = 1, never = key } end
  end
  table.sort(out, function(a, b) return a.never < b.never end)
  return out
end

-- How many products of the plan are done, and of how many. Not parts, nor what a check took off before any was made.
function C.Progress()
  local done, all = 0, 0
  for _, l in ipairs(ns.Lines()) do
    if not l.part and (l.runs > 0 or l.toPost > 0) then
      all = all + 1
      if l.left == 0 and l.toPost == 0 then done = done + 1 end
    end
  end
  return done, all
end

-- The steps that have something in them, one for each place to buy. qty is what is left to do, done what is behind us.
-- Items to buy also tell what is already in the bags and in the mail.
function C.Phases()
  local buy, cost, craft, post, mail, seconds = { vendor = {}, ah = {} }, { vendor = 0, ah = 0 }, {}, {}, {}, 0
  local function add(from, item, unit)
    table.insert(buy[from], item)
    cost[from] = cost[from] + item.qty * unit
  end
  local shown = ns.Sources.OpenProfession()
  for _, s in ipairs(ns.Shortages()) do
    add(s.source, { id = s.id, qty = s.qty, bags = ns.Free(s.id), mail = ns.char.mail[s.id] or 0, tool = s.tool,
      limit = not s.tool and math.floor(s.limit) or nil,
      shop = s.source == "ah" and ns.at.ah or nil }, s.unit) -- shop: can be shown in Auctionator
  end
  for _, l in ipairs(ns.Lines()) do
    if l.kind == "vendor" and l.left > 0 then
      add("vendor", { id = l.output, qty = l.left, bags = l.toPost, mail = 0, line = l }, l.unitCost)
    elseif l.left > 0 then
      seconds = seconds + l.left * ns.Sources.CastTime(l.recipe)
      -- A part has no price and cannot be skipped. spell opens the profession, or would close it when it is open.
      craft[#craft + 1] = { id = l.output, qty = l.left * l.yield, craft = l,
        done = not l.part and (l.runs - l.left) * l.yield or nil, line = not l.part and l or nil,
        spell = l.prof ~= shown and ns.Sources.OpeningSpell(l.prof) or nil }
    end
    if l.toPost > 0 then post[#post + 1] = { id = l.output, qty = l.toPost, line = l } end
  end
  for id, qty in pairs(ns.char.mail) do mail[#mail + 1] = { id = id, qty = qty } end
  local phases = {}
  for _, p in ipairs({
    { key = "vendor", label = "Buy from vendor", items = buy.vendor, note = cost.vendor > 0 and ns.Money(cost.vendor) or nil },
    { key = "ah", label = "Buy from Auction House", items = buy.ah, note = cost.ah > 0 and ns.Money(cost.ah) or nil },
    { key = "collect", label = "Collect", items = mail },
    { key = "craft", label = "Craft", items = craft, seconds = seconds },
    { key = "post", label = "Post", items = post },
    { key = "changes", label = "Changed since planning", items = ns.char.plan and ns.char.plan.changes or {} },
    { key = "learn", label = "Worth learning", items = lessons() },
    { key = "never", label = "Never suggested", items = refused() },
  }) do
    if #p.items > 0 then phases[#phases + 1] = p end
  end
  return phases
end
