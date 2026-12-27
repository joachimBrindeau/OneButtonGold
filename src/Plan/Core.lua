-- The lifecycle of the current plan.
local _, ns = ...
local P = ns.Planner
local C = {}
ns.Core = C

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
local tries = 0 -- how often the plan being made has waited
-- Materials paid at the Auction House that the plan still has to use.
function C.InUse()
  for _, l in ipairs(ns.Lines()) do if l.left > 0 and ns.char.plan.bought then return true end end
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

-- What is worth learning besides this plan. It may take longer to load, so it follows the plan.
local function advise(plan, opps, env, try)
  if ns.char.plan ~= plan then return end
  ns.Sources.loading = false
  local lessons = ns.Sources.Learnable()
  if ns.Sources.loading and try < TRIES then
    return C_Timer.After(RETRY, function() advise(plan, opps, env, try + 1) end)
  end
  local budget, learn = C.Budget(), nil
  ns.Sliced(function() learn = P.Learn(opps, lessons, env, budget, plan) end, function(ok, why)
    if not ok then error(why) end
    if ns.char.plan == plan then ns.char.learn = learn end
    ns.Refresh()
  end)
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
  C.waiting = C.Scanning() -- a request during a scan follows it automatically
  if C.waiting or ns.Sources.UnreadProfession() then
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
    deposit = function(id) return ns.db.deposit[id] or 0 end, price = price, rate = cached(ns.Sources.SaleRate), daily = ns.Sources.SoldPerDay,
    seconds = ns.Sources.CastTime, most = ns.Most, pause = coroutine.yield,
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
  for _, old in ipairs(kept) do
    local new = ns.Line(old.output)
    if new then new.toPost, new.unitCost = old.toPost, math.max(new.unitCost, old.unitCost)
    else table.insert(plan.lines, old) end
  end
  ns.Auction.Reset()
  if #plan.lines == 0 then
    plan.why = ns.Sources.loading and #opps == 0 and { { "Your items are still loading" }, { "Click Make a plan in a moment" } }
      or whyEmpty(opps, price)
  end
  if C.arrived == "planning" then C.arrived = nil ns.Opened("ah", AuctionHouseFrame) end -- opens the window
  advise(plan, opps, env, 0)
  ns.Refresh()
end

-- Drops the plan. Goods still to post stay, and so does what we paid. Without a time (at), no new plan follows by itself.
function C.Reset()
  C.waiting, tries = nil, 0
  ns.char.plan, ns.char.learn = { lines = unposted(), spend = 0, profit = 0 }, nil
  ns.Auction.Reset()
  ns.Refresh()
end

-- Asks first when paid materials would be left without their plan.
function C.AskReset()
  if not C.InUse() then return C.Reset() end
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
