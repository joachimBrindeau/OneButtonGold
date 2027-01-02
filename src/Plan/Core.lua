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
    local id = P.Product(o)
    local sale = id and price(id)
    if id and not sale then unseen = unseen + 1
    elseif sale and sale.days < P.MIN_DAYS then young, days = young + 1, math.max(days, sale.days) end
  end
  local poor = #opps - unseen - young
  if young > 0 and young >= math.max(unseen, poor) then
    return { { "Learning prices: day " .. ns.Of(days, P.MIN_DAYS) }, { "Visit the Auction House once a day" } }
  end
  local seen = poor >= unseen
  return { { seen and "Not enough profit" or "Not in the last scan", ns.Of(seen and poor or unseen, #opps) },
    { "Try again after a later scan" } }
end

-- The products a profile may plan: all, or only those that still give skill, themselves or through a part. terms: from P.Plan.
local function wanted(opps, terms)
  if terms.profile.plain > 0 then return opps end
  local function gives(o) return o.recipe and P.GivesSkill(o, terms.points) end
  local function makers(o)
    local out = {}
    for _, i in ipairs(o.recipe and o.takes[1] or {}) do
      tAppendAll(out, terms.recipes[P.ItemOf(i.key)] or {})
    end
    return out
  end
  return tFilter(opps, function(o) return P.InChain(o, gives, makers) end, true)
end

local RETRY, TRIES = 0.25, 20 -- seconds between looks at what the game still loads, and how often we look
local RESTARTS = 2 -- the number of times a plan may start again when stock keeps changing
-- The plan being made, while it is: { tries, restarts, ended, doing, count, rate }. doing, count: what the button tells, as ns.Waiting
-- takes it. rate: the copper per hour of the best plan so far.
local making

-- The button follows on the next frame, outside the work itself.
local tellSoon = ns.Once(function() if making then ns.RefreshStep() end end)
local function tell(job, doing, count)
  job.doing, job.count = doing, count
  tellSoon()
end
-- What the planner looks at, in words.
local STAGES = {
  compare = function(job, n)
    job.rate = nil
    if n > 0 then tell(job, "Comparing " .. ns.Many(n, "product")) end
  end,
  without = function(job, line, at, all) tell(job, "Better without " .. ns.LineName(line) .. "?", ns.Turn(at, all)) end,
  best = function(job, wage)
    if wage > 0 then job.rate = math.max(job.rate or 0, wage * SECONDS_PER_HOUR) tellSoon() end
  end,
  skill = function(job) tell(job, "Choosing what gives skill") end,
}

-- True while the plan has something left to buy or make.
function C.Unfinished()
  for _, l in ipairs(ns.Lines()) do if l.left > 0 then return true end end
  return false
end
-- Materials paid at the Auction House that the plan still has to use.
function C.InUse() return ns.char.plan and ns.char.plan.bought and C.Unfinished() or nil end
-- Something was bought or crafted for the plan.
function C.Began(plan)
  plan = plan or ns.char.plan
  if plan and plan.wage then plan.counted = true end
end
-- Nothing was bought or made for this plan yet, so a new one may replace it.
function C.Unbegun() return ns.char.plan and not (ns.char.plan.counted or C.InUse() or ns.Deliveries.Begun()) or false end
-- Looks again while the game still loads, as often as the job has tries. look: returns what it found, and true to look again.
local function loaded(job, look)
  while true do
    ns.Sources.loading = false -- the window asks too, between two frames
    local busy = ns.QuestieBusy() -- our own search always ends: it takes no tries, and is never given up
    local found, snapshot = look()
    local again = ns.Sources.loading
    busy = busy or ns.QuestieBusy()
    local last = job.tries == 0 and not busy
    if again and last then EventRegistry:TriggerEvent("OneButtonGold.GaveUp", ns.Sources.awaited or "unknown") end
    if not again or last then return found, again, snapshot end
    if not busy then job.tries = job.tries - 1 end
    local doing, count = job.doing, job.count
    tell(job, "Loading your items")
    repeat coroutine.yield(RETRY) until not ns.QuestieBusy()
    tell(job, doing, count)
  end
end

-- The same with tries of its own.
function C.Loaded(look) return loaded({ tries = TRIES }, look) end

-- Goods made earlier but not posted yet: they stay when the plan goes. Those skipped this time come back with the next one.
-- What the old plan left over goes, as the new one looks at it again.
local function unposted()
  local kept, by = {}, {}
  local function keep(l)
    if l.toPost <= 0 or l.spare then return end
    P.Retire(l, l.toPost)
    if by[l.output] then return P.Inherit(by[l.output], l) end
    kept[#kept + 1], by[l.output] = l, l
  end
  for _, l in ipairs(ns.Lines()) do keep(l) end
  for _, l in ipairs(ns.Skipped()) do -- some may be sold by hand since
    local other = by[l.output]
    P.Recheck(l, math.max(0, ns.PlanAtHand(l.output) - (other and other.toPost or 0)))
    keep(l)
  end
  return kept
end

-- Planning asks for the same item many times: read it once per plan. The second result is for C.Moved.
local function cached(read)
  local known = {}
  return function(id)
    local k = known[id]
    if not k then k = { read(id) } known[id] = k end
    return k[1], k[2], k[3], k[4]
  end, known
end

C.Cached = cached
-- True when one of these counts is no longer what it was when it was read.
function C.Moved(known, read)
  for id, value in pairs(known) do if read(id) ~= value[1] then return true end end
end

local function owned(id) return ns.Owned(id) + ns.Unsold(id) end
-- Those of a product that count as stock to sell: not what is bound in the bags.
local function stock(id)
  return ns.AfterDeliveries(id, ns.PlanAtHand(id) + ns.Mailed(id)) + ns.Unsold(id)
end

-- What one of the goods still to post must bring, at least what a vendor pays. Nil without any. Not those left over: the new plan looks at them again.
local function least(id)
  local most
  for _, l in ipairs(ns.LinesToPost(id)) do if not l.spare then most = math.max(most or 0, P.Least(l)) end end
  return most and math.max(most, ns.Sources.VendorPays(id) or 0)
end

-- What a new plan may use as materials.
local function material(id) return ns.Incoming(id, ns.Spare(id)) end

function C.Planning() return making ~= nil end
function C.PlanningStep()
  local step = ns.Waiting("plan", making.doing, making.count, nil, true)
  step.rate = making.rate
  return step
end
-- True when another plan was asked for meanwhile, or the bags cannot be read: they are unavailable then, not empty.
local function dropped(job) return making ~= job or C_Container.GetContainerNumSlots(0) == 0 end

-- Crafts still to do that have some of their materials paid.
local function begun()
  local out = {}
  for _, l in ipairs(ns.Lines()) do
    for _, i in ipairs(not l.part and P.Inputs(l) or {}) do
      if ns.PaidFor(i.id) then out[#out + 1] = { line = l, material = i.id } break end
    end
  end
  return out
end

-- The plan, an empty one when there was none.
function C.HavePlan()
  ns.char.plan = ns.char.plan or P.NewPlan()
  return ns.char.plan
end
-- Adds goods still to post to the plan.
function C.AddLine(line) table.insert(C.HavePlan().lines, line) end

-- Makes this the current plan. Goods still to post come along.
local function adopt(plan)
  local paid, kept = begun(), unposted()
  if #plan.lines > 0 then ns.Log("planned", { copper = -plan.spend, gain = plan.profit }) end
  ns.char.plan, ns.char.passed = plan, nil
  for _, old in ipairs(kept) do
    local new = ns.Line(old.output)
    if new then P.Inherit(new, old) else table.insert(plan.lines, old) end
  end
  -- What it leaves over and sells for more than it cost is posted too.
  for _, i in ipairs(ns.LeftOver()) do
    local line = ns.Line(i.id)
    if i.act == "post" and (not line or C.Cleans()) then
      local l = ns.GoodsLine(i.id, math.min(i.qty, ns.Loose(i.id)), ns.char.paid[i.id] or 0)
      if line then P.Inherit(line, l) -- the plan makes more of what we hold
      else
        P.Spare(l)
        table.insert(plan.lines, l)
      end
    end
  end
  for _, b in ipairs(paid) do
    local new = ns.Line(b.line.output, b.line.key)
    if not new or new.left == 0 then ns.ChangedLine(b.line, plan.unused and plan.unused[b.material] or "Not in this plan") end
  end
  ns.Deliveries.Adopted()
  ns.Auction.Reset()
end
-- Drops the plan before the next one is made. Only goods to post stay. cleared: no plan has looked at the paid materials yet.
function C.ClearPlan()
  if not ns.char.plan then return end
  local plan = P.NewPlan(unposted())
  plan.cleared = true
  ns.char.plan, ns.char.passed = plan, nil
  ns.Auction.Reset()
end

-- The planning of a new visit to the Auction House is over: the window may open now.
local function arrived()
  if C.arrived == "planning" then C.arrived = nil ns.Opened("ah", AuctionHouseFrame) end
end

local function planningEnv(job, recipes)
  local price = cached(ns.Sources.Price)
  local trip = cached(function(id) return (loaded(job, function() return ns.Time.Trip(id) end)) end)
  local have, held = cached(stock)
  local free, materials = cached(material)
  local space, spots = cached(ns.Space), {}
  local env = {
    trips = ns.Time.Base(), profile = C.Profile(), skill = { points = ns.Sources.Points(), loss = ns.char.loss or 0 },
    recipes = recipes, skip = ns.db.never, sales = cached(function(id) return ns.Sources.Sales(ns.Name(id)) end),
    have = have, free = free, vendor = cached(ns.Sources.VendorPrice),
    paid = function(id) return ns.char.paid[id] end, least = cached(least),
    unused = {}, pays = C.Cleans() and cached(ns.Sources.VendorPays) or nil,
    deposit = cached(ns.Sources.Deposit), price = price, rate = cached(ns.Sources.SaleRate), daily = cached(ns.Sources.SoldPerDay),
    seconds = cached(ns.Sources.CastTime), fills = function(id, n, more)
      local empty, stack = space(id)
      return math.ceil(n / stack) / (empty + (more or 0))
    end, pause = ns.Pause, tell = function(stage, ...) STAGES[stage](job, ...) end,
    errand = function(todo, kind, id, paid) -- every plan goes to the Auction House and the mailbox: only vendors are a choice
      if kind ~= "stop" then ns.Time.Add(todo, kind, id) end
      if kind ~= "vendor" and kind ~= "stop" then return end
      local t = trip(id)
      if paid and paid[t.stop] then return end
      todo[t.stop], spots[t.stop] = t.seconds, t
    end, spots = spots, saved = cached(function(stops)
      local trips = { strsplit("\n", stops) }
      for i, stop in ipairs(trips) do trips[i] = spots[stop] end
      return ns.Time.Saved(trips)
    end),
  }
  return env, held, materials
end

local restoring
local recheck -- the recipes worth learning are still to be looked at once the plan in the making is there
function C.RefreshLessons()
  if C.Planning() then recheck = true return end -- it looks at them itself, and both at once take twice as long
  if ns.Recipes.Refresh() or restoring then return end
  local plan = ns.char.plan
  local saved = plan and plan.lessonTerms
  if not saved or saved.profile ~= C.Profile().key then return end
  restoring = true
  ns.Sliced("lessons again", function()
    local job = { tries = TRIES }
    local earn, have = ns.Exchanges.Quote(saved.wage, ns.Incoming, C.Profile())
    local kept = {}
    local opps, _, recipes = loaded(job, function() return ns.Sources.Opportunities(earn, have, C.PaysForSkill(), kept) end)
    if ns.char.plan ~= plan or saved.profile ~= C.Profile().key then return end
    local env = planningEnv(job, recipes)
    local terms = setmetatable({ wage = saved.wage, pace = saved.pace, point = saved.point, loss = saved.loss,
      points = saved.point and P.CountedPoints(env.skill.points, env.profile, saved.harder) }, { __index = env })
    ns.Recipes.Score(plan, opps, terms, plan.budget, C.Loaded)
  end, function() restoring = nil end)
end

-- The recipes that touch nothing the player keeps.
local function usable(opps)
  return tFilter(opps, function(o) return o.recipe and not ns.TouchesKept(o) end, true)
end
local function usableBy(recipes)
  local out = {}
  for id, list in pairs(recipes) do out[id] = usable(list) end
  return out
end

-- Makes the plan over several frames. job: no longer the one being made when another was asked for.
local function make(job)
  local scanned = ns.char.scanned -- newer prices can come while we plan
  ns.Deliveries.Reopen()
  local earn, balance = ns.Exchanges.Quote(0, ns.Incoming, C.Profile())
  local kept = {}
  local opps, loading, recipes = loaded(job, function()
    for id in pairs(C.Cleans() and ns.ForSale() or {}) do -- what a vendor pays decides where they go
      if not ns.Sources.VendorPays(id) then ns.Sources.RequestItem(id) end
    end
    return ns.Sources.Opportunities(earn, balance, C.PaysForSkill(), kept)
  end)
  if dropped(job) then return end -- inventory is unavailable, not empty
  local goals = C.Collects() -- once: the profile can change between frames
  if goals then opps = {} end -- only what is already made or left over stays
  if C.Cleans() then opps, recipes = usable(opps), usableBy(recipes) end
  -- First, or what we paid for goods that are long gone would make new ones look dearer.
  for id in pairs(ns.char.paid) do if owned(id) == 0 then ns.ForgetPaid(id) end end
  for id in pairs(ns.char.own) do ns.CountAtMost("own", id, ns.Owned(id)) end
  local env, held, materials = planningEnv(job, recipes)
  local budget = C.Budget()
  if C.Profile().plain > 0 and not goals and not C.Cleans() then
    local jobs, extra = nil, C.RoundExtra()
    env.round = function(wage, gold)
      jobs = jobs or ns.Exchanges.Jobs(earn, balance)
      local round = ns.Deliveries.Round(jobs, earn, balance, wage, gold + extra)
      if round then round.cost = math.max(0, round.cost - extra) end -- what it takes from the other goods
      return round
    end
  end
  local plan, terms = P.Plan(opps, env, budget)
  local round = plan.round
  if round then budget = budget - round.cost end
  env.round, plan.round = nil, nil -- chosen: lessons and resales share what it leaves
  local priced, unfinished
  if ns.Exchanges.Ready() and not goals then
    local options
    tell(job, "Checking recipes worth learning")
    recheck = nil
    options, unfinished = ns.Recipes.Options(plan, function(look) return loaded(job, look) end, earn, balance)
    plan, terms, opps, priced = C.ShareWithResale(plan, terms, opps, options, env, budget, earn, balance)
  end
  if dropped(job) then return end
  ns.Mail.CatchUp() -- or goods that just came back would count in the bags and in the mail
  -- A delivery between frames can change what still needs to be bought.
  if C.Moved(held, stock) or C.Moved(materials, material) then
    if job.restarts < RESTARTS then job.restarts = job.restarts + 1 return make(job) end
    making, job.ended = nil, true
    arrived()
    return ns.Say("Your bags kept changing, so I kept the current plan.")
  end
  making, job.ended = nil, true -- from here on it is the plan, so nothing may stop it halfway
  plan.at, plan.scanned, plan.budget = time(), scanned, budget
  plan.unused, env.unused = env.unused, nil -- recipes worth learning add no reasons
  if #plan.lines == 0 and not goals then
    local fitting = wanted(opps, terms)
    plan.why = loading and #opps == 0 and { { "Your items are still loading" }, { "Open this window again in a moment" } }
      or #opps > 0 and #fitting == 0 and { { "No recipe you know gives skill now" }, { "Train your professions or learn new recipes" } }
      or C.Cleans() and ns.WhyNoSale() or whyEmpty(fitting, env.price, budget)
  end
  local current = plan
  if not goals then
    current.lessonTerms = { profile = env.profile.key, wage = terms.wage, pace = terms.pace, point = terms.point, loss = terms.loss, harder = terms.harder }
  end
  adopt(current)
  if round then ns.Deliveries.Set(round, { round = round.gain }) end
  arrived()
  ns.Refresh()
  if goals then recheck = nil return ns.Recipes.RouteChanged() end
  if not priced then recheck = nil end -- it looks now
  ns.Recipes.Score(current, opps, terms, budget, C.Loaded, priced, unfinished)
  if C.Stale() then C.Fresh() end
end
function C.MakePlan()
  C.waiting = C.Scanning() -- a request during a scan follows it automatically
  local job = not C.waiting and not ns.Sources.UnreadProfession() and { tries = TRIES, restarts = 0, doing = "Reading your recipes" } or nil
  making = job
  recheck = recheck or job ~= nil -- a look that goes on stops for it
  ns.Sliced(job and "plan", function() if job then make(job) end end, function()
    if making == job then making = nil end
    if recheck and not C.waiting then recheck = nil C.RefreshLessons() end -- no plan came, or something changed since it looked
    ns.Refresh()
  end, function() return job and not job.ended and making ~= job end)
  ns.Refresh()
end

local function keepSkipped() -- also without goods: a plan with nothing else must not offer it again at once
  local plan = ns.char.plan
  if plan then plan.skipped = plan.skipped or {} end
end

-- What the player passed over: a trip to "mail", "bank" or "ah" until he is there anyway, and all of it until the next plan.
function C.Passed(key) return ns.char.passed and ns.char.passed[key] end
function C.Pass(key, value)
  ns.char.passed = ns.char.passed or {}
  ns.char.passed[key] = value or true
  keepSkipped()
end
function C.Unpass(key) if ns.char.passed then ns.char.passed[key] = nil end end

-- What waits for it ends: an unconfirmed purchase, and the delivery that was chosen for it.
local function release(item)
  ns.Merchant.Skip(item)
  ns.Deliveries.Skip(item)
end

function C.Skip(line, forever)
  release({ line = line })
  local plan = ns.char.plan
  if forever then
    ns.db.never[line.key] = true
    ns.LookAgain()
  else
    keepSkipped()
    if line.toPost > 0 then table.insert(plan.skipped, line) end
  end
  for i, l in ipairs(ns.Lines()) do if l == line then table.remove(plan.lines, i) break end end
  ns.Auction.Reset()
  C.Fresh()
end

-- The one way to skip something this time, for the button and the list. item has one of these:
-- line: a product, or a part with all that needs it. goods: an item we should not get more of. learn: a recipe, rank or bag.
-- pass: a key for C.Pass. never: its key, to leave it out of all plans instead.
function C.SkipItem(item, never)
  if item.line and (never or not item.line.part) then return C.Skip(item.line, never) end
  release(item)
  if never then return C.Never(never, true) end
  if item.learn then ns.Recipes.Skip(item.learn)
  elseif item.pass then C.Pass(item.pass)
  else
    keepSkipped()
    if item.line then ns.CutCraft(item.line) else ns.Without(item.goods, "Skipped") end
    ns.Auction.Reset()
    return C.Fresh()
  end
  ns.Refresh()
end

-- never: true to leave this out of all plans, nil to allow it again.
function C.Never(key, never)
  ns.db.never[key] = never
  ns.LookAgain()
  C.Fresh()
end
