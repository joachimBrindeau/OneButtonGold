-- Exercises what the player is told to do with paid goods the plan does not use.
local G = ...
local eq = G.eq

-- Item1, paid 100 each. w: price in the scan, sells (what a vendor pays), and where it is.
local function advice(w)
  G.start() G.learn()
  local char = OneButtonGoldCharDB
  char.paid[1], G.bag[1], G.sells = 100, w.bags or 10, w.sells or 0
  G.bound[1], char.mail[1] = w.bound, w.mail
  if w.unused then char.plan = G.ns.Planner.NewPlan() char.plan.unused = { [1] = w.unused } end
  if w.tool then char.recipes[77].tools = { "Item1" } end
  G.ns.Sources.Price = function() return w.price and { now = w.price } or nil end
  local left = G.ns.LeftOver()
  eq(#left, 1, "left over") eq(left[1].id, 1, "this one")
  return left[1].advice
end

eq(advice({ price = 1000, sells = 20 }), "Auction it, +850c each", "after the cut and what it cost")
eq(advice({ price = 100, sells = 20 }), "Keep it for a better price", "the cut makes it a loss")
eq(advice({ price = 20, sells = 25 }), "Sell it to a vendor", "who pays more")
eq(advice({ sells = 25 }), "Keep it, no price known now", "not sold for little when it may bring more")
eq(advice({ price = 1000, sells = 25, bound = true }), "Sell it to a vendor", "soulbound")
eq(advice({ price = 1000, bound = true }), "Soulbound, use it or drop it", "and worth nothing")
eq(advice({ price = 1000, tool = true }), "Keep it, a tool to craft with", "needed again")
eq(advice({ price = 1000, unused = "Waits for a better price" }), "Keep it for a better price", "its craft waits")
eq(advice({ price = 1000, unused = "Selling it brings more" }), "Auction it, +850c each", "more than its craft")
eq(advice({ price = 1000, bags = 0, mail = 5 }), "Collect it at a mailbox", "still in the mail")
