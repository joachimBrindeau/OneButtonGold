-- The recipes, ranks and bags worth getting: the list that the plan, the stops and the window share.
local _, ns = ...
local W = {}
ns.Worthwhile = W

-- We have its item: it only has to be used.
function W.Owned(l) return l.item and (l.slots and ns.Unworn(l.item) or ns.Owned(l.item)) > 0 end

-- What the player can learn: the route of a collector, or what is worth it besides a plan.
function W.All() return ns.Collector.List() or ns.char.learn or {} end

-- Takes the first one that fits off the list of the plan, and returns it.
function W.Take(fits)
  for i, l in ipairs(ns.char.learn or {}) do if fits(l) then return table.remove(ns.char.learn, i) end end
end

-- Not for now: the next plan may find it again. why: when this way does not work, so that a collector takes another.
function W.Skip(learn, why)
  if learn.stop then return ns.Collector.Skip(learn, why) end
  W.Take(function(l) return l == learn end)
end

-- The profile changed: what was worth learning for the old one may not be now. The next plan tells. Not what we already paid.
function W.Forget()
  local kept = {}
  for _, l in ipairs(ns.char.learn or {}) do if W.Owned(l) then kept[#kept + 1] = l end end
  ns.char.learn = kept
end

-- True for the item of a recipe worth learning: neither a material nor left over.
function W.Teaches(id)
  for _, l in ipairs(W.All()) do if l.item == id and not ns.Sources.Learned(l) then return true end end
  return false
end
