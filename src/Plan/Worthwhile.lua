-- The recipes, ranks and bags worth getting: the list that the plan, the stops and the window share.
local _, ns = ...
local W = {}
ns.Worthwhile = W

local rescore -- uses the terms of the plan made in this session
function W.Refresh() if rescore then rescore() end end

-- What is worth learning besides this plan. It may take longer to load, so it follows the plan.
function W.Score(plan, opps, terms, budget, trip, load)
  local latest
  rescore = function()
    if ns.char.plan ~= plan then return end
    local check = {}
    latest = check
    ns.Sliced(function()
      local lessons = load(function()
        local found, town, here = ns.Sources.Learnable(ns.Line), ns.Nearest("Auctioneer") or false, ns.Here()
        -- The way there from the Auction House and back, on top of its own work. Not to the house itself, nor to where we stand.
        for _, o in ipairs(found) do
          ns.Pause() -- an answer of the route planner can take long
          local l = o.learn
          if l.place and l.from ~= "ah" and not ns.SamePlace(here, l.place) then
            l.seconds = l.seconds + ns.Time.Return(town, l.place)
          end
        end
        return found
      end)
      if ns.char.plan ~= plan or latest ~= check then return end
      for _, o in ipairs(lessons) do -- a rank or a bag: the Auction House is already on the way
        local l = o.learn
        if l.who and not l.stop then l.seconds = trip(l.who).seconds end
      end
      local learn = ns.Planner.Learn(opps, lessons, terms, budget)
      if ns.char.plan ~= plan or latest ~= check then return end
      ns.char.learn = learn
    end, function(ok, why)
      ns.Refresh()
      if not ok then error(why) end
    end)
  end
  W.Refresh()
end

-- What the last plan found worth learning, skipped or not.
function W.Found() return ns.char.learn or {} end

-- We have its item: it only has to be used. Of several equal bags, the first ones listed are those we have.
function W.Owned(l)
  if not l.slots then return l.item and ns.Owned(l.item) > 0 end
  local before = 0
  for _, other in ipairs(W.Found()) do
    if other == l then break end
    if other.slots and other.item == l.item and not ns.Sources.Learned(other) then before = before + 1 end
  end
  return ns.Unworn(l.item) > before
end

-- What the player can learn: the route of a collector, or what is worth it besides a plan and not skipped this time.
function W.All()
  local out = ns.Collector.List()
  if out then return out end
  out = {}
  for _, l in ipairs(W.Found()) do
    local from = ns.Core.Passed(ns.LessonKey(l)) -- with a bag, the next ones like it are passed over too
    if not (from and (l.total or 0) >= from) then out[#out + 1] = l end
  end
  return out
end

-- Takes the first one that fits off the list of the plan, and returns it.
function W.Take(fits)
  for i, l in ipairs(W.Found()) do if fits(l) then return table.remove(ns.char.learn, i) end end
end

-- Not for now: the next plan may find it again. why: when this way does not work, so that another is taken.
function W.Skip(learn, why)
  local closed = why and learn.stop
  if closed then ns.Sources.Close(learn, why) end
  if ns.Core.Collects() then return ns.Collector.Skip(learn, why) end
  if not why then return ns.Core.Pass(ns.LessonKey(learn), learn.total or 0) end
  -- With a bag go the next ones like it, as each counts on the one before.
  local function goes(l) return l == learn or learn.slots and l.item == learn.item and l.total > learn.total end
  while W.Take(goes) do end
  if closed then C_Timer.After(0, W.Refresh) end -- another way to the same recipe may be worth it
end

-- The profile changed: what was worth learning for the old one may not be now. The next plan tells. Not what we already paid.
function W.Forget()
  local kept = {}
  for _, l in ipairs(W.Found()) do if W.Owned(l) then kept[#kept + 1] = l end end
  ns.char.learn = kept
end

-- True for the item of a recipe worth learning, skipped or not: neither a material nor left over.
function W.Teaches(id)
  for _, l in ipairs(ns.Collector.List() or W.Found()) do if l.item == id and not ns.Sources.Learned(l) then return true end end
  return false
end
