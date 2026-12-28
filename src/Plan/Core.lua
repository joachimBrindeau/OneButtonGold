-- The lifecycle of the current plan.
local _, ns = ...
local P = ns.Planner
local C = {}
ns.Core = C

-- Why a plan is empty and what to do, as two rows for the window: only the reason that most products share.
local function whyEmpty(opps, price, budget)
  if budget <= 0 then return { { "All your gold is at work" }, { "Come back when goods have sold" } } end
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

-- The products a profile may plan: all, or only those that still give skill.
local function wanted(opps, env)
  if env.profile.plain > 0 then return opps end
  local out = {}
  for _, o in ipairs(opps) do
    local each, _, room = 0, nil, 0
    if o.recipe then each, _, room = env.skill.points(o) end
    if each > 0 and room > 0 then out[#out + 1] = o end
  end
  return out
end

local RETRY, TRIES = 0.25, 20 -- seconds between looks at what the game still loads, and how often we look
local RESTARTS = 2 -- the number of times a plan may start again when stock keeps changing
local making -- the plan being made, while it is
local learnAgain -- rescoring lessons must not replace the crafting and sales plan

function C.RefreshLessons()
  if C.Collects() then ns.Collector.Refresh() elseif learnAgain then learnAgain() end
end

-- Materials paid at the Auction House that the plan still has to use.
function C.InUse()
  for _, l in ipairs(ns.Lines()) do if l.left > 0 and ns.char.plan.bought then return true end end
end
-- Nothing was bought or made for this plan yet, so a new one may replace it.
function C.Unbegun() return ns.char.plan and not (ns.char.plan.counted or C.InUse()) or false end
-- Looks again while the game still loads, as often as the job has tries. look: returns what it found, and true to look again.
local function loaded(job, look)
  while true do
    ns.Sources.loading, ns.Time.busy = false, false -- the window asks too, between two frames
    local found, snapshot = look()
    local again = ns.Sources.loading or ns.Time.busy
    if not again or job.tries == 0 then return found, again, snapshot end
    job.tries = job.tries - 1
    coroutine.yield(RETRY)
  end
end

C.Loaded = loaded

-- Goods made earlier but not posted yet: they stay when the plan goes. Those skipped this time come back with the next one.
-- replan: what the old plan left over goes, as the new one looks at it again.
local function unposted(replan)
  local kept, by = {}, {}
  local function keep(l)
    if l.toPost <= 0 or replan and l.spare then return end
    P.Retire(l, l.toPost)
    if by[l.output] then return P.Inherit(by[l.output], l) end
    kept[#kept + 1], by[l.output] = l, l
  end
  for _, l in ipairs(ns.Lines()) do keep(l) end
  for _, l in ipairs(ns.Skipped()) do -- some may be sold by hand since
    local other = by[l.output]
    P.Recheck(l, math.max(0, ns.AtHand(l.output) - (other and other.toPost or 0)))
    keep(l)
  end
  return kept
end

-- Planning asks for the same item many times: read it once per plan.
local function cached(read)
  local known = {}
  return function(id)
    known[id] = known[id] or { read(id) }
    return unpack(known[id], 1, 4)
  end, known
end

local function owned(id) return ns.Owned(id) + (ns.char.listed[id] or 0) + ns.Returning(id) end
-- Those of a product that count as stock to sell: not what is bound in the bags.
local function stock(id) return owned(id) - ns.Bags(id) + ns.Postable(id) end

-- What one of the goods still to post must bring, nil without any. Not those left over: the new plan looks at them again.
local function least(id)
  local most
  for _, list in ipairs({ ns.Lines(), ns.Skipped() }) do
    for _, l in ipairs(list) do if l.output == id and l.toPost > 0 and not l.spare then most = math.max(most or 0, P.Least(l)) end end
  end
  return most
end

-- What a new plan may use as materials.
local function material(id) return ns.Incoming(id) + ns.Spare(id) end

local function moved(known, read)
  for id, value in pairs(known) do if read(id) ~= value[1] then return true end end
end

function C.Planning() return making ~= nil end

-- Crafts still to do that have some of their materials paid.
local function begun()
  local out = {}
  for _, l in ipairs(ns.Lines()) do
    for _, i in ipairs(not l.part and P.Inputs(l) or {}) do
      if ns.char.paid[i.id] and ns.Incoming(i.id) > 0 then out[#out + 1] = { id = l.output, material = i.id } break end
    end
  end
  return out
end

-- Makes this the current plan. Goods still to post come along.
local function adopt(plan)
  local paid, kept = begun(), unposted(true)
  if #plan.lines > 0 then ns.Log("planned", { copper = -plan.spend, gain = plan.profit }) end
  ns.char.plan = plan
  for _, old in ipairs(kept) do
    local new = ns.Line(old.output)
    if new then P.Inherit(new, old) else table.insert(plan.lines, old) end
  end
  -- What it leaves over and sells for more than it cost is posted too.
  for _, i in ipairs(ns.LeftOver()) do
    if i.act == "post" and not ns.Line(i.id) then
      local l = ns.GoodsLine(i.id, math.min(i.qty, ns.AtHand(i.id)), ns.char.paid[i.id])
      P.Spare(l)
      table.insert(plan.lines, l)
    end
  end
  for _, b in ipairs(paid) do
    local new = ns.Line(b.id)
    if not new or new.left == 0 then ns.Changed(b.id, plan.unused and plan.unused[b.material] or "Not in this plan") end
  end
  ns.Auction.Reset()
end
-- Does the round that was set aside as not worth it. Planned again, as gold and stock may have changed since.
function C.Anyway() C.MakePlan(true) end

-- The planning of a new visit to the Auction House is over: the window may open now.
local function arrived()
  if C.arrived == "planning" then C.arrived = nil ns.Opened("ah", AuctionHouseFrame) end
end

-- Makes the plan over several frames. job: no longer the one being made when the player reset it, or asked again.
local function make(job)
  local opps, loading, recipes = loaded(job, ns.Sources.Opportunities)
  if C.Collects() then opps = {} end -- only what is already made or left over stays
  -- First, or what we paid for goods that are long gone would make new ones look dearer.
  for id in pairs(ns.char.paid) do if owned(id) == 0 then ns.char.paid[id] = nil end end
  local price = cached(ns.Sources.Price)
  local trip = cached(function(id) return (loaded(job, function() return ns.Time.Trip(id) end)) end)
  local have, held = cached(stock)
  local free, materials = cached(material)
  local env = {
    profile = C.Profile(), skill = { points = ns.Sources.Points(), loss = ns.char.loss or 0 },
    recipes = recipes, skip = ns.db.never, sales = cached(function(id) return ns.Sources.Sales(ns.Name(id)) end),
    have = have, free = free, vendor = cached(ns.Sources.VendorPrice),
    paid = function(id) return ns.char.paid[id] end, least = cached(least),
    unused = {},
    deposit = function(id) return ns.db.deposit[id] or 0 end, price = price, rate = cached(ns.Sources.SaleRate), daily = ns.Sources.SoldPerDay,
    seconds = cached(ns.Sources.CastTime), most = cached(ns.Most), pause = ns.Pause,
    errand = function(todo, kind, id) -- every plan goes to the Auction House and the mailbox: only vendors are a choice
      ns.Time.Add(todo, kind, id)
      if kind == "vendor" then todo[trip(id).stop] = trip(id).seconds end
    end,
  }
  local budget = C.Budget()
  local plan, terms = P.Plan(opps, env, budget)
  if making ~= job then return end
  -- A delivery between frames can change what still needs to be bought.
  if moved(held, stock) or moved(materials, material) then
    if job.restarts < RESTARTS then job.restarts = job.restarts + 1 return make(job) end
    making = nil
    arrived()
    return ns.Say("Your bags kept changing, so I kept the current plan. Make a new one when they are still.")
  end
  making = nil
  plan.at, plan.budget = time(), budget
  plan.unused, env.unused = env.unused, nil -- recipes worth learning add no reasons
  if #plan.lines == 0 and not C.Collects() then
    local fitting = wanted(opps, env)
    plan.why = loading and #opps == 0 and { { "Your items are still loading" }, { "Click Make a plan in a moment" } }
      or #opps > 0 and #fitting == 0 and { { "No recipe you know gives skill now" }, { "Train your professions or learn new recipes" } }
      or whyEmpty(fitting, price, budget)
  end
  local current = plan
  if not job.anyway and C.Poor(plan) then
    current = P.NewPlan()
    current.at, current.budget, current.unused, current.rest = plan.at, budget, plan.unused, true
    current.why = { { "Nothing worth doing now" }, { "Come back later" } }
  end
  adopt(current)
  arrived()
  ns.Refresh()
  if C.Collects() then return ns.Collector.Refresh() end
  -- What is worth learning besides this plan. It may take longer to load, so it follows the plan.
  local latest
  learnAgain = function()
    if ns.char.plan ~= current then return end
    local check = { tries = TRIES }
    latest = check
    ns.Sliced(function()
      local lessons = loaded(check, ns.Sources.Learnable)
      if ns.char.plan ~= current or latest ~= check then return end
      for _, o in ipairs(lessons) do -- the Auction House is already on the way
        local l = o.learn
        if l.who then l.seconds = trip(l.who).seconds end
      end
      local learn = P.Learn(opps, lessons, terms, budget)
      if ns.char.plan == current and latest == check then ns.char.learn = learn end
    end, function(ok, why)
      ns.Refresh()
      if not ok then error(why) end
    end)
  end
  learnAgain()
end
-- anyway: also when it earns less than usual.
function C.MakePlan(anyway)
  C.waiting = C.Scanning() -- a request during a scan follows it automatically
  local job = not C.waiting and not ns.Sources.UnreadProfession() and { tries = TRIES, restarts = 0, anyway = anyway } or nil
  making = job
  ns.Sliced(function() if job then make(job) end end, function(ok, why)
    if making == job then making = nil end
    ns.Refresh()
    if not ok then error(why) end
  end)
  ns.Refresh()
end

-- Drops the plan. Goods still to post stay, and so does what we paid. Without a time (at), no new plan follows by itself.
function C.Reset()
  C.waiting, making, ns.char.reading = nil, nil, nil
  ns.char.plan, ns.char.learn = P.NewPlan(unposted()), nil
  ns.Auction.Reset()
  ns.Refresh()
end

-- Asks first while the player has paid materials.
function C.AskReset()
  if not ns.LeftOver({})[1] then return C.Reset() end
  StaticPopup_ShowGenericConfirmation("You still have materials you paid for. Drop the plan?", C.Reset)
end

function C.Skip(line, forever)
  local plan = ns.char.plan
  if forever then ns.db.never[line.key] = true
  elseif line.toPost > 0 then
    plan.skipped = plan.skipped or {}
    table.insert(plan.skipped, line)
  end
  for i, l in ipairs(ns.Lines()) do if l == line then table.remove(plan.lines, i) break end end
  ns.Auction.Reset()
  ns.Refresh()
end

-- never: true to leave this out of all plans, nil to allow it again.
function C.Never(key, never)
  ns.db.never[key] = never
  ns.Collector.Refresh()
  ns.Refresh()
end
