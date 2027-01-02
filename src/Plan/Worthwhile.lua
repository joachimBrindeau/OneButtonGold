-- The recipes, ranks and bags worth getting: the list that the plan, the stops and the window share.
local _, ns = ...
local W, P = {}, ns.Planner
ns.Worthwhile = W

local rescore -- uses the terms of the current plan
-- closed: nothing changed but that a way for gold was closed. One for a currency leaves it to the others, which changes their cost.
function W.Refresh(closed) if rescore then return rescore(closed) end end

-- What is worth learning besides this plan. It may take longer to load, so it follows the plan. Also returns whether some still loads.
function W.Options(plan, load, earn, have, claims)
  local function payment(way) return ns.PaymentView(way, have, claims) end
  local kept = {}
  local lessons, loading = load(function()
    local by = {}
    for _, l in ipairs(plan.lines) do if l.output then by[l.output] = l end end
    local function line(id) return by[id] end
    local found, town, here = ns.Sources.Learnable(line, earn, payment, kept), ns.Nearest("Auctioneer") or false, ns.Here()
    for _, o in ipairs(found) do
      ns.Pause()
      local l = o.learn
      if l.place and l.from ~= "ah" and not ns.SamePlace(here, l.place) then
        o.travel = ns.Time.Return(town, l.place)
      end
    end
    return found
  end)
  for _, o in ipairs(lessons) do
    local l = o.learn
    if o.travel then
      o.learn = CopyTable(l, true)
      o.learn.seconds = (l.seconds or 0) + o.travel
    end
  end
  return lessons, loading
end

-- allocated: the recipes when the plan already priced them, unfinished: whether some still loaded then.
function W.Score(plan, opps, terms, budget, load, allocated, unfinished)
  local latest, patience, found, waits -- found: the recipes of the last whole look, waits: whether some still loaded
  rescore = function(closed)
    if ns.char.plan ~= plan then return end
    local check = {}
    latest = check
    local function stale() return ns.char.plan ~= plan or latest ~= check end
    local initial = allocated
    allocated = nil
    local known = closed and not initial and found
    if not known then found = nil end -- a look that is stopped leaves none
    ns.Sliced("lessons", function()
      local earn, have = ns.Exchanges.Quote(terms.wage, ns.Incoming, terms.profile)
      local claims = {}
      for _, l in ipairs(plan.lines or {}) do
        for key, qty in pairs(l.left > 0 and l.exchange and l.exchange.claimed or {}) do
          -- Incoming stock and bag payments already leave the items aside, see ns.KeptAside.
          if not P.ItemOf(key) then claims[key] = (claims[key] or 0) + qty end
        end
      end
      local lessons, loading = initial, unfinished
      local own = setmetatable({}, { __index = terms }) -- what P.Learn adds to saved terms holds for this look only
      if known then -- the others cost what they did
        loading = waits
        lessons = tFilter(known, function(o)
          if o.another and ns.Sources.Closed(o.another) then o.another = nil end
          return not ns.Sources.Closed(o.learn)
        end, true)
      elseif not lessons then
        if terms.fits then terms.fits.plans = nil end -- what we paid or refused since can change them
        lessons, loading = W.Options(plan, load, earn, have, claims)
        lessons = ns.Core.ShareLessons(opps, lessons, own, budget, earn, have, claims)
      end
      found, waits = lessons, loading
      local learn, needs = P.Learn(opps, lessons, own, budget)
      ns.char.learn = learn
      for prof, loss in pairs(needs) do P.NoteLoss(plan, prof, loss) end
      loading = loading or not (ns.Exchanges.Ready() or ns.Exchanges.Missing())
      if not loading then ns.Deliveries.Adopted(learn) end -- else its lesson may only be loading
      local function again()
        if stale() then return end
        if ns.Core.Planning() then return C_Timer.After(ns.ANSWER, again) end -- a new plan looks by itself
        rescore()
      end
      patience = loading and ns.NextLook(patience) or nil -- less and less often
      if loading then C_Timer.After(patience, again) end
    end, ns.Refresh, function() return stale() or ns.Core.Planning() end) -- a new plan looks by itself
    return true
  end
  W.Refresh()
end

-- What the last plan found worth learning, skipped or not.
function W.Found() return ns.char.learn or {} end

-- We have its item: it only has to be used. Of several equal bags, the first ones listed are those we have.
function W.Owned(l)
  if not l.slots then return l.item and ns.AfterDeliveries(l.item, ns.Owned(l.item)) > 0 end
  local before = 0
  for _, other in ipairs(W.Found()) do
    if other == l then break end
    if other.slots and other.item == l.item and not ns.Sources.Learned(other) then before = before + 1 end
  end
  return ns.AfterDeliveries(l.item, ns.Unworn(l.item)) > before
end

-- What the player can learn: the route of a collector, or what is worth it besides a plan and not skipped this time.
function W.All()
  return ns.Collector.List() or tFilter(W.Found(), function(l)
    local from = ns.Core.Passed(ns.LessonKey(l)) -- with a bag, the next ones like it are passed over too
    return not (from and (l.total or 0) >= from)
  end, true)
end

-- Takes the first one that fits off the list of the plan, and returns it.
function W.Take(fits)
  for i, l in ipairs(W.Found()) do if fits(l) then return table.remove(ns.char.learn, i) end end
end

-- Not for now: the next plan may find it again. why: when this way does not work, so that another is taken.
function W.Skip(learn, why)
  local closed = why and learn.stop
  if closed then ns.Sources.Close(learn, why) end
  if learn.goal then return ns.Collector.Skip(learn, why) end
  if not why then return ns.Core.Pass(ns.LessonKey(learn), learn.total or 0) end
  -- With a bag go the next ones like it, as each counts on the one before.
  local function goes(l) return l == learn or learn.slots and l.item == learn.item and l.total > learn.total end
  while W.Take(goes) do end
  if closed then C_Timer.After(0, function() W.Refresh(not learn.costs) end) end -- another way to the same recipe may be worth it
end

-- The profile changed: what was worth learning for the old one may not be now. The next plan tells. Not what we already paid.
function W.Forget()
  ns.char.learn = tFilter(W.Found(), W.Owned, true)
end

-- True for the item of a recipe worth learning, skipped or not: neither a material nor left over.
function W.Teaches(id)
  for _, l in ipairs(ns.Collector.List() or W.Found()) do if l.item == id and not ns.Sources.Learned(l) then return true end end
  return false
end
