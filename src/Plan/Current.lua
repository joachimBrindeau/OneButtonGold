-- Exposes the current plan to its consumers.
local _, ns = ...

-- What the button does next. Without run there is nothing to click: wait, or go somewhere.
-- about: one short line on what happens and why, shown in the tooltip of the button.
-- skip: what the skip button leaves out, for Core.SkipItem. Nil while waiting, or when nothing else could be done instead.
function ns.Step(phase, text, run, about, skip) return { phase = phase, text = text, run = run, about = about, skip = skip } end
-- A step that waits by itself: nothing for the player to do. The one way to word a wait: what happens, on which item, and how far it is.
-- what: without dots, they come by themselves, but not after a question or a name that still loads. count: such as ns.Turn(3, 12), nil when nobody knows.
-- ours: for our own code, not for the game. Can be a function, asked again.
function ns.Waiting(phase, what, count, about, ours)
  local text = count and ("%s (%s)"):format(what, count) or what:find("[?.]$") and what or what .. "..."
  local step = ns.Step(phase, text, nil, about)
  step.waits, step.ours = true, ours
  return step
end
-- The click that buys goods, and the wait for them. goods, price: in words.
function ns.BuyStep(phase, goods, price, run, about, skip) return ns.Step(phase, ("Buy %s, %s"):format(goods, price), run, about, skip) end
function ns.Buying(phase, goods, count) return ns.Waiting(phase, "Buying " .. goods, count) end
function ns.Lines() return ns.char.plan and ns.char.plan.lines or {} end
-- Execution sees delivery parts first, without giving their lifetime to the sale plan.
function ns.WorkLines()
  local out = ns.Deliveries.CraftParts()
  tAppendAll(out, ns.Lines())
  return out
end
-- Lines with goods to post that the player skipped this time. They come back with the next plan.
function ns.Skipped() return ns.char.plan and ns.char.plan.skipped or {} end
-- The line that sells an item. Not the one that makes it as a part: parts are never posted. key: for a line that makes no goods.
-- lines: those of a plan that is not in use yet.
function ns.Line(id, key, lines)
  for n, l in ipairs(lines or ns.Lines()) do if l.output == id and (id or l.key == key) and not l.part then return l, n end end
end
-- What the window calls a line: its goods, or the recipe when it makes none. Then n crafts of it.
function ns.LineName(line) return line.output and ns.Name(line.output) or ns.Sources.RecipeName(line.recipe) end
function ns.Crafts(line, n) return n * line.yield .. " " .. ns.LineName(line) end
-- The line that sells what was bought or made for this one. A new plan may have replaced it meanwhile, or dropped it:
-- then a new line, as the old one may wait among the skipped goods.
function ns.LineFor(old, unit)
  local l = ns.Line(old.output)
  if not l then
    l = ns.Planner.NewLine(old, old.inputs, unit, old)
    ns.Planner.Retire(l, 0)
    table.insert(ns.Lines(), l)
  end
  return l
end
-- A line only to post goods we have. Without a known price, the lowest one without a loss takes its place, or they would
-- never be posted. unit: what one cost. loss: what one may lose, nil for nothing.
function ns.GoodsLine(id, qty, unit, loss)
  local seen = ns.Sources.Price(id)
  local usual = seen and seen.median or ns.Planner.Floor({ unitCost = unit })
  local _, _, brought, sales = ns.Sources.Sales(ns.Name(id))
  local price = seen and ns.Planner.Ask(seen, brought, sales) or usual -- as a plan expects, or its sales would look worse than planned
  local l = ns.Planner.NewLine({ key = ns.VendorKey(id), output = id, yield = 1 }, {}, unit,
    { price = price, usual = usual, days = seen and seen.days, loss = loss })
  ns.Planner.Retire(l, qty)
  return l
end
ns.LOSS = "Would lose %s each"
-- The lines whose goods of an item wait to be posted: first that of the plan, then those skipped this time.
function ns.LinesToPost(id)
  local out = {}
  for _, list in ipairs({ ns.Lines(), ns.Skipped() }) do
    for _, l in ipairs(list) do if l.output == id and l.toPost > 0 then out[#out + 1] = l end end
  end
  return out
end
-- How many of an item wait to be posted: they are no materials.
function ns.ToPost(id)
  local n = 0
  for _, l in ipairs(ns.LinesToPost(id)) do n = n + l.toPost end
  return n
end
-- How many of those were left over by this plan. The next one may use them as materials.
function ns.Spare(id)
  local n = 0
  for _, l in ipairs(ns.LinesToPost(id)) do if l.spare then n = n + l.toPost end end
  return n
end
-- Goods that were posted no longer wait for it.
function ns.Posted(id, n)
  for _, l in ipairs(ns.LinesToPost(id)) do
    local part = math.min(n, l.toPost)
    ns.Planner.Posted(l, part)
    n = n - part
  end
end
-- Whether we know what a line must bring: what a vendor pays can still be loading, and is never known for an item the game does not have.
local function floorKnown(line) return ns.Sources.VendorPays(line.output) ~= nil or not ns.AskItem(line.output) end
-- Goods to post now. Held ones wait for a better price: held is what one would lose now.
function ns.ReadyToPost(line) return line.toPost > 0 and not line.held and floorKnown(line) end
-- Something a check changed in the plan: in the list of the window, and in the log. name: for what is no item.
function ns.Changed(id, why, name)
  local plan = ns.char.plan
  plan.changes = plan.changes or {}
  table.insert(plan.changes, { id = id, name = name, qty = 0, why = why })
  ns.Log("changed", { id = id, name = name, why = why })
end
function ns.ChangedLine(line, why) ns.Changed(line.output, why, not line.output and ns.LineName(line) or nil) end
-- Takes what is left of a line off the plan, and says why.
function ns.Drop(line, why) ns.CutCraft(line) ns.ChangedLine(line, why) end
-- The same without a word. For a part, also what cannot be made without it.
function ns.CutCraft(line)
  ns.Planner.Cut(line, 0)
  if line.part then ns.Planner.Shrink(ns.Lines(), line.output, ns.Incoming(line.output), ns.Incoming) end
end
-- The tools that what is left of a line still misses.
function ns.ToolsFor(line) return line.recipe and line.left > 0 and ns.Sources.MissingTools(line.recipe) or {} end
-- Goes on without getting more of an item: to resell, as a material or as a tool. What we own of it is still used.
function ns.Without(id, why)
  for _, l in ipairs(ns.Lines()) do
    if l.output == id and ns.Planner.Resells(l) then ns.Planner.Cut(l, 0) end
    for _, t in ipairs(ns.ToolsFor(l)) do
      if t.id == id then ns.CutCraft(l) break end
    end
  end
  ns.Planner.Shrink(ns.Lines(), id, ns.Incoming(id), ns.Incoming)
  ns.Changed(id, why)
end
