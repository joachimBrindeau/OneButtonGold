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
    local sale = price(P.Product(o))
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
    if o.recipe and C.GivesSkill(o, env.skill.points) then out[#out + 1] = o end
  end
  return out
end

local RETRY, TRIES = 0.25, 20 -- seconds between looks at what the game still loads, and how often we look
local RESTARTS = 2 -- the number of times a plan may start again when stock keeps changing
local making -- the plan being made, while it is

-- Materials paid at the Auction House that the plan still has to use.
function C.InUse()
  for _, l in ipairs(ns.Lines()) do if l.left > 0 and ns.char.plan.bought then return true end end
end
-- Nothing was bought or made for this plan yet, so a new one may replace it.
function C.Unbegun() return ns.char.plan and not (ns.char.plan.counted or C.InUse() or ns.Deliveries.Active()) or false end
-- Looks again while the game still loads, as often as the job has tries. look: returns what it found, and true to look again.
local function loaded(job, look)
  while true do
    ns.Sources.loading, ns.Time.busy = false, false -- the window asks too, between two frames
    local found, snapshot = look()
    local again = ns.Sources.loading or ns.Time.busy
    if not again or job.tries == 0 then return found, again, snapshot end
    job.tries = job.tries - 1
    -- The route planner goes on in the next frame. Only what the game loads takes longer.
    local pause = ns.Sources.loading and RETRY or nil
    repeat coroutine.yield(pause) until not ns.QuestieBusy()
  end
end

C.Loaded = loaded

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

-- Planning asks for the same item many times: read it once per plan.
local function cached(read)
  local known = {}
  return function(id)
    local k = known[id]
    if not k then k = { read(id) } known[id] = k end
    return k[1], k[2], k[3], k[4]
  end, known
end

local function owned(id) return ns.Owned(id) + ns.Unsold(id) end
-- Those of a product that count as stock to sell: not what is bound in the bags.
local function stock(id)
  if C.Cleans() then return ns.AfterDeliveries(id, ns.PlanAtHand(id) + ns.Mailed(id)) + ns.Unsold(id) end
  return ns.AfterDeliveries(id, ns.Owned(id) - ns.Bags(id) + ns.Postable(id)) + ns.Unsold(id)
end

-- What one of the goods still to post must bring, nil without any. Not those left over: the new plan looks at them again.
local function least(id)
  local most
  for _, l in ipairs(ns.LinesToPost(id)) do if not l.spare then most = math.max(most or 0, P.Least(l)) end end
  return most
end

-- What a new plan may use as materials.
local function material(id) return ns.Incoming(id, ns.Spare(id)) end

local function moved(known, read)
  for id, value in pairs(known) do if read(id) ~= value[1] then return true end end
end

function C.Planning() return making ~= nil end
function C.PlanningStep() return ns.Waiting("plan", "Making your plan...", nil, true) end
-- True when another plan was asked for meanwhile, or the bags cannot be read: they are unavailable then, not empty.
local function dropped(job) return making ~= job or C_Container.GetContainerNumSlots(0) == 0 end

-- Crafts still to do that have some of their materials paid.
local function begun()
  local out = {}
  for _, l in ipairs(ns.Lines()) do
    for _, i in ipairs(not l.part and P.Inputs(l) or {}) do
      if ns.PaidFor(i.id) then out[#out + 1] = { id = l.output, material = i.id } break end
    end
  end
  return out
end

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
    local new = ns.Line(b.id)
    if not new or new.left == 0 then ns.Changed(b.id, plan.unused and plan.unused[b.material] or "Not in this plan") end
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
-- Does the round that was set aside as not worth it. Planned again, as gold and stock may have changed since.
function C.Anyway() C.MakePlan(true) end

-- The planning of a new visit to the Auction House is over: the window may open now.
local function arrived()
  if C.arrived == "planning" then C.arrived = nil ns.Opened("ah", AuctionHouseFrame) end
end

local function paysBalance(o) return not o.learn.farm and o.offer and o.offer.costs end

local function selectedLessons(opps, options, terms, budget)
  local selected = {}
  for _, o in ipairs(options) do
    if paysBalance(o) then
      for _, l in ipairs(P.Learn(opps, options, terms, budget)) do if not l.farm then selected[l] = true end end
      break
    end
  end
  return selected
end

local function allocate(options, selected, earn, have, resale, benefit, claims)
  local choices, quoted, seen = {}, {}, {}
  if resale then
    choices[1] = { id = resale.output or P.Product(resale), way = resale.offer, priced = resale.exchange, benefit = benefit, resale = resale }
  end
  for _, o in ipairs(options) do
    if selected[o.learn] and paysBalance(o) then
      choices[#choices + 1] = { id = o.learn.recipe, way = o.offer, priced = o.learn, benefit = o.learn.worth, lesson = o }
    end
  end
  local function payment(way, choice)
    -- A resale fetches its payment through its delivery chain. A lesson pays from the bags.
    return choice.resale and have or ns.PaymentView(way, have, claims)
  end
  local held, contested = {}, false
  for _, c in ipairs(choices) do
    if c.benefit > 0 and c.priced then
      for key, qty in pairs(P.Claims(c.priced, payment(c.way, c))) do
        if qty > 0 then
          if held[key] and held[key] ~= c then contested = true end
          held[key] = c
        end
      end
    end
  end
  local function quote(c, left)
    local way = P.PriceWay(c.way, left, earn)
    if way and c.lesson and c.lesson.travel then
      local copy = {}
      for k, v in pairs(way) do copy[k] = v end
      copy.seconds, way = way.seconds + c.lesson.travel, copy
    end
    local option = c.resale or c.lesson
    quoted[option], seen[option] = way, true
    if way and c.resale then
      local copy = {}
      for k, v in pairs(way) do copy[k] = v end
      copy.claimed, quoted[c.resale] = P.Claims(way, left), copy
    end
    return way
  end
  local used = P.ShareBalances(choices, { have = have, payment = payment }, quote)
  local lessons = {}
  for _, o in ipairs(options) do
    if paysBalance(o) and not seen[o] then
      local c = { way = o.offer, lesson = o }
      quote(c, P.BalancesLeft(payment(c.way, c), used))
    end
    if not seen[o] then lessons[#lessons + 1] = o
    elseif quoted[o] then
      local copy = setmetatable({}, getmetatable(o))
      for k, v in pairs(o) do copy[k] = v end
      copy.learn = quoted[o]
      lessons[#lessons + 1] = copy
    end
  end
  return quoted[resale], lessons, contested
end

function C.ShareLessons(opps, options, terms, budget, earn, have, claims)
  local _, lessons = allocate(options, selectedLessons(opps, options, terms, budget), earn, have, nil, nil, claims)
  return lessons
end

local function resaleIn(plan)
  for _, line in ipairs(plan.lines) do if line.exchange then return line end end
end

local function planningEnv(job, recipes)
  local price = cached(ns.Sources.Price)
  local trip = cached(function(id) return (loaded(job, function() return ns.Time.Trip(id) end)) end)
  local have, held = cached(stock)
  local free, materials = cached(material)
  local space = cached(ns.Space)
  local env = {
    profile = C.Profile(), skill = { points = ns.Sources.Points(), loss = ns.char.loss or 0 },
    recipes = recipes, skip = ns.db.never, sales = cached(function(id) return ns.Sources.Sales(ns.Name(id)) end),
    have = have, free = free, vendor = cached(ns.Sources.VendorPrice),
    paid = function(id) return ns.char.paid[id] end, least = cached(least),
    unused = {}, pays = C.Cleans() and cached(ns.Sources.VendorPays) or nil,
    deposit = function(id) return ns.db.deposit[id] or 0 end, price = price, rate = cached(ns.Sources.SaleRate), daily = cached(ns.Sources.SoldPerDay),
    seconds = cached(ns.Sources.CastTime), fills = function(id, n, more)
      local empty, stack = space(id)
      return math.ceil(n / stack) / (empty + (more or 0))
    end, pause = ns.Pause,
    errand = function(todo, kind, id) -- every plan goes to the Auction House and the mailbox: only vendors are a choice
      ns.Time.Add(todo, kind, id)
      if kind == "vendor" then todo[trip(id).stop] = trip(id).seconds end
    end,
  }
  return env, trip, held, materials
end

local restoring
function C.RefreshLessons()
  if C.Collects() then return ns.Collector.Refresh() end
  if ns.Worthwhile.Refresh() or restoring then return end
  local plan = ns.char.plan
  local saved = plan and plan.lessonTerms
  if not saved or saved.profile ~= C.Profile().key then return end
  restoring = true
  ns.Sliced("lessons again", function()
    local job = { tries = TRIES }
    local earn, have = ns.Exchanges.Quote(saved.wage, ns.Incoming, C.Profile())
    local opps, _, recipes = loaded(job, function() return ns.Sources.Opportunities(earn, have) end)
    if ns.char.plan ~= plan or saved.profile ~= C.Profile().key then return end
    local env, trip = planningEnv(job, recipes)
    local terms = setmetatable({ wage = saved.wage, point = saved.point, loss = saved.loss,
      points = saved.point and env.skill.points }, { __index = env })
    ns.Worthwhile.Score(plan, opps, terms, plan.budget, trip, function(look) return loaded({ tries = TRIES }, look) end)
  end, function(ok, why)
    restoring = nil
    if not ok then error(why) end
  end)
end

-- The recipes that touch nothing the player keeps.
local function usable(opps)
  local out = {}
  for _, o in ipairs(opps) do if o.recipe and not ns.TouchesKept(o) then out[#out + 1] = o end end
  return out
end
local function usableBy(recipes)
  local out = {}
  for id, list in pairs(recipes) do out[id] = usable(list) end
  return out
end
-- Why a plan that cleans has nothing to craft or post.
local function whyClean()
  if ns.char.keepBags and ns.char.keepBank then return { { "Bags and bank are both off" }, { "Turn one on in the gear" } } end
  if next(ns.ForSale()) then return { { "Nothing to craft or post now" }, { "A vendor gets the rest, or it stays" } } end
  return { { "Nothing left to sell" } }
end

-- Makes the plan over several frames. job: no longer the one being made when another was asked for.
local function make(job)
  local earn, balance = ns.Exchanges.Quote(C.Wage(), ns.Incoming, C.Profile())
  local opps, loading, recipes = loaded(job, function() return ns.Sources.Opportunities(earn, balance) end)
  if dropped(job) then return end -- inventory is unavailable, not empty
  local goals = C.Collects() -- once: the profile can change between frames
  if goals then opps = {} end -- only what is already made or left over stays
  if C.Cleans() then opps, recipes = usable(opps), usableBy(recipes) end
  -- First, or what we paid for goods that are long gone would make new ones look dearer.
  for id in pairs(ns.char.paid) do if owned(id) == 0 then ns.char.paid[id] = nil end end
  for id in pairs(ns.char.own) do ns.CountAtMost("own", id, ns.Owned(id)) end
  local env, trip, held, materials = planningEnv(job, recipes)
  local budget = C.Budget()
  local plan, terms = P.Plan(opps, env, budget)
  local priced
  if ns.Exchanges.Ready() and not ns.Exchanges.Missing() and not goals then
    local options = ns.Worthwhile.Options(plan, trip, function(look) return loaded(job, look) end, earn, balance)
    local selected, resale = selectedLessons(opps, options, terms, budget), resaleIn(plan)
    local market, lessons, rerun = {}, {}, false
    if resale then
      -- Alternatives share the same lesson commitments, never one another's resale costs.
      for _, o in ipairs(opps) do
        if o.exchange then
          local _, _, unit, proven = env.sales(P.Product(o))
          local sale = env.price(P.Product(o))
          local benefit = sale and P.Net(P.Ask(sale, unit, proven)) - o.offer.cost - (o.exchange.seconds or 0) * terms.wage or 0
          local way, list, contested = allocate(options, selected, earn, balance, o, benefit)
          if not contested and not way then way = o.exchange end
          if way then
            market[#market + 1] = setmetatable({ exchange = way }, { __index = o })
            lessons[o.key] = list
          end
          if o.key == resale.key then
            rerun = contested or not way or way.cost ~= o.exchange.cost or way.seconds ~= o.exchange.seconds
              or P.WayGold(way) ~= P.WayGold(o.exchange)
            if not rerun then P.Requote(resale, way) end
          end
        else market[#market + 1] = o end
      end
      if rerun then plan, terms = P.Plan(market, env, budget) resale = resaleIn(plan) end
      opps = market
    end
    if resale then priced = lessons[resale.key]
    else priced = select(2, allocate(options, selected, earn, balance)) end
  end
  if dropped(job) then return end
  -- A delivery between frames can change what still needs to be bought.
  if moved(held, stock) or moved(materials, material) then
    if job.restarts < RESTARTS then job.restarts = job.restarts + 1 return make(job) end
    making, job.ended = nil, true
    arrived()
    return ns.Say("Your bags kept changing, so I kept the current plan.")
  end
  making, job.ended = nil, true -- from here on it is the plan, so nothing may stop it halfway
  plan.at, plan.budget = time(), budget
  plan.unused, env.unused = env.unused, nil -- recipes worth learning add no reasons
  if #plan.lines == 0 and not goals then
    local fitting = wanted(opps, env)
    plan.why = loading and #opps == 0 and { { "Your items are still loading" }, { "Open this window again in a moment" } }
      or #opps > 0 and #fitting == 0 and { { "No recipe you know gives skill now" }, { "Train your professions or learn new recipes" } }
      or C.Cleans() and whyClean() or whyEmpty(fitting, env.price, budget)
  end
  local current = plan
  if not job.anyway and C.Poor(plan) then
    current = P.NewPlan()
    current.at, current.budget, current.unused, current.rest = plan.at, budget, plan.unused, true
    current.why = { { "Nothing worth doing now" }, { "Come back later" } }
  end
  if not goals then
    current.lessonTerms = { profile = env.profile.key, wage = terms.wage, point = terms.point, loss = terms.loss }
  end
  adopt(current)
  arrived()
  ns.Refresh()
  if goals then return ns.Collector.Refresh() end
  ns.Worthwhile.Score(current, opps, terms, budget, trip, function(look) return loaded({ tries = TRIES }, look) end, priced)
end
-- anyway: also when it earns less than usual.
function C.MakePlan(anyway)
  C.waiting = C.Scanning() -- a request during a scan follows it automatically
  local job = not C.waiting and not ns.Sources.UnreadProfession() and { tries = TRIES, restarts = 0, anyway = anyway } or nil
  making = job
  ns.Sliced(job and "plan", function() if job then make(job) end end, function(ok, why)
    if making == job then making = nil end
    ns.Refresh()
    if not ok then error(why) end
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

function C.Skip(line, forever)
  ns.Deliveries.Skip({ line = line })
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
-- pass: a key for C.Pass.
function C.SkipItem(item)
  if item.line and not item.line.part then return C.Skip(item.line) end
  ns.Deliveries.Skip(item)
  if item.learn then ns.Worthwhile.Skip(item.learn)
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
