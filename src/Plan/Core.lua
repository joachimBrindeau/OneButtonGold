-- The plan: how much to invest, when to make a new one, and what to leave out. Follows the scans of Auctionator.
local _, ns = ...
local P = ns.Planner
local C = {}
ns.Core = C -- shared with Guide.lua and Steps.lua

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
    return { { ("Learning prices: day %d of %d"):format(days, P.MIN_DAYS) }, { "Visit the Auction House once a day" } }
  end
  local seen = poor >= unseen
  return { { seen and "Not enough profit" or "Not in the last scan", ("%d of %d"):format(seen and poor or unseen, #opps) },
    { "Try again after a later scan" } }
end

local RETRY, TRIES = 0.25, 20 -- seconds between looks at what the game still loads, and how often we look
local making -- the plan being made, while it is
local waiting -- a plan was asked for during a scan: it is made when the scan is done
local progress -- of a scan by Auctionator, in percent
local arrived -- the Auction House was just opened: "new" until prices and plan are looked at, "planning" until the plan is made

-- Auctionator's scan, which exists once the Auction House was open.
local function scanner() return Auctionator.State.IncrementalScanFrameRef end
function C.Scanning() return ns.at.ah and progress ~= nil end
function C.Scan()
  if ns.at.ah and scanner() and not C.Scanning() then scanner():InitiateScan() end
  ns.Refresh()
end

-- Meanwhile we search for nothing: Auctionator would drop the prices it has read so far.
function C.ScanStep()
  local done, all = C.Progress()
  return ns.Step("plan", ("Reading prices for your next plan (%d%%)..."):format(progress), nil, waiting and "Your plan follows by itself"
    or all > 0 and done == all and "Nothing left to sell. You can leave, or wait for the next plan" or "Auctionator is reading all prices")
end

local function tooOld() return (ns.Sources.ScanAge() or math.huge) > ns.Sources.OLD end
-- True when a new plan needs prices that only the Auction House has.
function C.Outdated() return not ns.at.ah and tooOld() end
-- Scans when prices are old: over a day, of another market, or when Auctionator finds so.
local function freshen()
  if tooOld() or ns.Sources.ScannedElsewhere() or scanner() and scanner():IsAutoscanReady() then C.Scan() end
end

-- True when there are newer prices than those of this time.
local function newer(at)
  local age = ns.Sources.ScanAge()
  return at and age and not C.Scanning() and time() - age > at or false
end
-- True when there are newer prices than the plan was made with.
function C.Stale() return newer(ns.char.plan and ns.char.plan.at) end

-- Materials paid at the Auction House that the plan still has to use.
local function inUse()
  for _, l in ipairs(ns.Lines()) do if l.left > 0 and ns.char.plan.bought then return true end end
end
-- Work in progress, which a new plan must not replace.
local function busy()
  for _, l in ipairs(ns.Lines()) do if ns.ReadyToPost(l) then return true end end
  return inUse()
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

-- At the Auction House, once per visit: scan when prices are old, then plan. Goods are posted first.
function C.Arrive()
  if arrived ~= "new" or not scanner() or busy() then return end
  arrived = "planning"
  freshen()
  C.Fresh()
end

-- A plan the player asks for. After a scan when prices are old.
function C.NewPlan()
  freshen()
  C.MakePlan()
end

-- Asks how much to invest, in the game's own money popup, and plans with it.
local function accept(dialog)
  local copper = MoneyInputFrame_GetCopper(dialog.MoneyInputFrame)
  if copper <= 0 then return true end -- stays open
  C.SetBudget(copper)
  C.NewPlan()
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
function C.AskPlan()
  if C.Outdated() then return ns.Say("Prices are too old for a new plan. Go to the Auction House first.") end
  StaticPopup_Show("NEXTGOLD_PLAN")
end

-- Looks again while the game still loads, as often as the job has tries. look: returns what it found, and true to look again.
local function loaded(job, look)
  while true do
    ns.Sources.loading, ns.Time.busy = false, false -- the window asks too, between two frames
    local found = look()
    local again = ns.Sources.loading or ns.Time.busy
    if not again or job.tries == 0 then return found, again end
    job.tries = job.tries - 1
    coroutine.yield(RETRY)
  end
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
    known[id] = known[id] or { read(id) }
    return unpack(known[id], 1, 4)
  end
end

function C.Planning() return making ~= nil end
-- Makes the plan over several frames. job: no longer the one being made when the player reset it, or asked again.
local function make(job)
  local opps, loading = loaded(job, ns.Sources.Opportunities)
  local price = cached(ns.Sources.Price)
  local trip = cached(function(id) return (loaded(job, function() return ns.Time.Trip(id) end)) end)
  local env = {
    recipes = ns.Sources.Recipes(), skip = ns.db.never, sales = cached(function(id) return ns.Sources.Sales(ns.Name(id)) end),
    have = cached(function(id) return ns.Bags(id) + (ns.char.listed[id] or 0) end), free = cached(ns.Incoming), vendor = cached(ns.Sources.VendorPrice),
    deposit = function(id) return ns.db.deposit[id] or 0 end, price = price, rate = cached(ns.Sources.SaleRate), daily = ns.Sources.SoldPerDay,
    seconds = cached(ns.Sources.CastTime), most = cached(ns.Most), pause = ns.Pause,
    errand = function(todo, kind, id) -- every plan goes to the Auction House and the mailbox: only vendors are a choice
      ns.Time.Add(todo, kind, id)
      if kind == "vendor" then todo[trip(id).stop] = trip(id).seconds end
    end,
  }
  local plan = P.Plan(opps, env, C.Budget())
  if making ~= job then return end
  making = nil
  if ns.Sources.changed then
    return ns.Say("Auctionator has changed and I cannot read its price history. I need an update to make a new plan.")
  end
  local paid = ns.char.paid
  for id in pairs(paid) do
    if env.have(id) + ns.Bank(id) + (ns.char.mail[id] or 0) == 0 then paid[id] = nil end
  end
  for _, l in ipairs(plan.lines) do l.unitCost = math.max(l.unitCost, paid[l.output] or 0) end
  if #plan.lines > 0 then ns.Log("planned", { copper = -plan.spend, gain = plan.profit }) end
  local kept = unposted()
  ns.char.plan, plan.at, plan.budget = plan, time(), C.Budget()
  for _, old in ipairs(kept) do
    local new = ns.Line(old.output)
    if new then new.toPost, new.unitCost = old.toPost, math.max(new.unitCost, old.unitCost)
    else table.insert(plan.lines, old) end
  end
  ns.Auction.Reset()
  if #plan.lines == 0 then
    plan.why = loading and #opps == 0 and { { "Your items are still loading" }, { "Click Make a plan in a moment" } }
      or whyEmpty(opps, price)
  end
  if arrived == "planning" then arrived = nil ns.Opened("ah", AuctionHouseFrame) end -- opens the window
  ns.Refresh()
  -- What is worth learning besides this plan. It may take longer to load, so it follows the plan.
  job.tries = TRIES
  local learn = P.Learn(opps, loaded(job, ns.Sources.Learnable), env, plan.budget, plan)
  if ns.char.plan == plan then ns.char.learn = learn end
end
function C.MakePlan()
  waiting = C.Scanning()
  local job = not waiting and not ns.Sources.UnreadProfession() and { tries = TRIES } or nil
  making = job
  ns.Sliced(function() if job then make(job) end end, function(ok, why)
    if making == job then making = nil end
    ns.Refresh()
    if not ok then error(why) end
  end)
  ns.Refresh()
end

-- Both kinds of scan, whoever started it. Before the next one, which must find the scan done.
local summary, full = Auctionator.IncrementalScan.Events, Auctionator.FullScan.Events
Auctionator.EventBus:Register({ ReceiveEvent = function(_, event, part)
  local before = progress
  if ns.at.ah and (event == summary.ScanComplete or event == full.ScanComplete) then ns.Sources.Scanned() end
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
  waiting, making = nil, nil
  ns.char.plan, ns.char.learn = { lines = unposted(), spend = 0, profit = 0 }, nil
  ns.Auction.Reset()
  ns.Refresh()
end

-- Asks first when paid materials would be left without their plan.
function C.AskReset()
  if not inUse() then return C.Reset() end
  StaticPopup_ShowGenericConfirmation("You already paid for materials of this plan. Drop it?", C.Reset)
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
