-- Exposes the current plan to its consumers.
local _, ns = ...

ns.ANSWER = 10 -- seconds a purchase or a post gets to be answered

-- What the button does next. Without run there is nothing to click: wait, or go somewhere.
-- about: one short line on what happens and why, shown in the tooltip of the button.
function ns.Step(phase, text, run, about) return { phase = phase, text = text, run = run, about = about } end
function ns.Lines() return ns.char.plan and ns.char.plan.lines or {} end
-- Lines with goods to post that the player skipped this time. They come back with the next plan.
function ns.Skipped() return ns.char.plan and ns.char.plan.skipped or {} end
-- The line that sells an item. Not the one that makes it as a part: parts are never posted.
function ns.Line(id)
  for n, l in ipairs(ns.Lines()) do if l.output == id and not l.part then return l, n end end
end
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
-- A line only to post goods we have. unit: what one cost. loss: what one may lose, nil for nothing.
function ns.GoodsLine(id, qty, unit, loss)
  local seen = ns.Sources.Price(id)
  local usual = seen and seen.median or ns.Planner.Floor({ unitCost = unit })
  local l = ns.Planner.NewLine({ key = ns.VendorKey(id), kind = "vendor", output = id, yield = 1 }, {}, unit,
    { price = usual, usual = usual, days = seen and seen.days, loss = loss })
  ns.Planner.Retire(l, qty)
  return l
end
ns.LOSS = "Would lose %s each"
-- How many of an item wait to be posted, those skipped this time too: they are no materials.
function ns.ToPost(id)
  local line = ns.Line(id)
  local n = line and line.toPost or 0
  for _, l in ipairs(ns.Skipped()) do if l.output == id then n = n + l.toPost end end
  return n
end
-- How many of those were left over by this plan. The next one may use them as materials.
function ns.Spare(id)
  local n = 0
  for _, list in ipairs({ ns.Lines(), ns.Skipped() }) do
    for _, l in ipairs(list) do if l.output == id and l.spare then n = n + l.toPost end end
  end
  return n
end
-- Goods that were posted no longer wait for it: first those of the plan, then the skipped ones.
function ns.Posted(id, n)
  local function take(l)
    local part = math.min(n, l.toPost)
    ns.Planner.Posted(l, part)
    n = n - part
  end
  local line = ns.Line(id)
  if line then take(line) end
  for _, l in ipairs(ns.Skipped()) do if l.output == id then take(l) end end
end
-- Goods to post now. Held ones wait for a better price: held is what one would lose now.
function ns.ReadyToPost(line) return line.toPost > 0 and not line.held end
-- How goods to resell and recipes are named in plans, and in what the player never wants.
function ns.VendorKey(id) return "v" .. id end
function ns.RecipeKey(id) return "r" .. id end
-- The same for anything worth getting: a recipe, or a bag.
function ns.LessonKey(l) return l.slots and "b" .. l.item or ns.RecipeKey(l.recipe) end

-- Something a check changed in the plan: in the list of the window, and in the log.
function ns.Changed(id, why)
  local plan = ns.char.plan
  plan.changes = plan.changes or {}
  table.insert(plan.changes, { id = id, qty = 0, why = why })
  ns.Log("changed", { id = id, why = why })
end
-- Takes what is left of a line off the plan, and says why.
function ns.Drop(line, why) ns.Planner.Cut(line, 0) ns.Changed(line.output, why) end
