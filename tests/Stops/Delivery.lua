-- Exercises the waits for the game's answer to a delivery: the use of an item, and a quest.
local G = ...
local eq, has = G.eq, G.has

-- One exchange to do now, which takes one Item1.
local function setup(exchange)
  G.start()
  local ns = G.ns
  ns.Exchanges.Missing, ns.Exchanges.Ready = function() end, function() return true end
  exchange.takes = { { { key = "i1", qty = 1 } } }
  ns.Exchanges.Add(exchange)
  G.bag[1] = 1
  ns.Deliveries.Set({ steps = { { id = exchange.id, alt = 1, runs = 1 } }, buys = {} })
  return ns, ns.Deliveries.List()[1]
end
local function useItem() return setup({ id = "u1", by = { use = 1 }, gives = { { key = "i2", qty = 2 } } }) end
local function startQuest() return setup({ id = "q12", by = { quest = 12, starter = 1 } }) end
local function late(ns)
  G.clock = G.clock + ns.ANSWER
  for _, t in ipairs({ unpack(G.tickers) }) do if t.every == ns.ANSWER and not t.dead then t.f(t) end end
end

do -- The goods tell that the use worked, all of them.
  local ns, s = useItem()
  local step = ns.Delivery.Step()
  eq(step.text, "Use Item1", "the use") eq(step.item, 1, "by the secure button")
  step.used()
  has(ns.Delivery.Step().text, "confirm the item use")
  G.add(2, 1) eq(s.done, 0, "only a part came")
  G.add(2, 1) eq(s.done, 1, "all came")
  late(ns) eq(s.refused, nil, "an old wait refuses nothing")
end
do -- Without them, the reason of the game counts.
  local ns, s = useItem()
  ns.Delivery.Step().used() late(ns)
  eq(s.refused, "The game did not confirm the item use", "no reason told")
  ns, s = useItem()
  ns.Delivery.Step().used() G.fire("UI_ERROR_MESSAGE", 1, "Not here") late(ns)
  eq(s.refused, "Not here", "the reason told")
end
do -- An item that starts a quest waits for its window.
  local ns, s = startQuest()
  local step = ns.Delivery.Step()
  eq(step.text, "Use Item1 to start the quest", "the start") eq(step.item, 1, "by the secure button")
  step.used()
  has(ns.Delivery.Step().text, "quest window")
  G.questWindow(12, "detail")
  has(ns.Delivery.Step().text, "Accept")
  late(ns) eq(s.refused, nil, "it was answered")
  ns, s = startQuest()
  ns.Delivery.Step().used() late(ns)
  eq(s.refused, "The game did not confirm the quest action", "no window came")
end
