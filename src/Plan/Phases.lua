-- The lists the window shows for the current plan.
local _, ns = ...
local C = ns.Core

-- What to do once before planning: the window is locked and shows this list. Nil when all is done. A missing scan hides no plan.
function C.Setup()
  local todo, scanned = ns.Sources.Professions(), ns.Sources.ScanAge() ~= nil
  if not ns.Sources.UnreadProfession() and (scanned or #ns.Lines() > 0 or C.Collects()) then return end
  if not C.Collects() then todo[#todo + 1] = { name = "Scan prices at the Auction House", read = scanned } end -- a route needs no prices
  return todo
end

-- What the player never wants, as far as this character knows it.
local function refused()
  local out = {}
  for key in pairs(ns.db.never) do
    local id = tonumber(key:sub(2))
    if key == ns.RecipeKey(id) then
      local recipe = ns.char.recipes[id] or ns.char.lessons[id]
      local output = recipe and recipe.output
      if recipe then out[#out + 1] = { id = output, name = not output and ns.Sources.RecipeName(id) or nil, qty = 1, never = key } end
    elseif id then out[#out + 1] = { id = id, qty = 1, never = key } end
  end
  local function name(i) return i.name or ns.Name(i.id) end
  table.sort(out, function(a, b)
    local x, y = name(a), name(b)
    if x ~= y then return x < y end
    return a.never < b.never
  end)
  return out
end

-- How many products of the plan are done, and of how many. Not parts, nor what a check took off before any was made.
function C.Progress()
  local done, all = 0, 0
  for _, l in ipairs(ns.Lines()) do
    if not l.part and (l.runs > 0 or l.toPost > 0 or l.posted) then
      all = all + 1
      if l.left == 0 and l.toPost == 0 then done = done + 1 end
    end
  end
  return done, all
end

-- The steps that have something in them, one for each place to buy. qty is what is left to do, done what is behind us.
-- Items to buy also tell what is already in the bags and in the mail.
function C.Phases()
  local buy, cost, craft, post, seconds = { vendor = {}, ah = {} }, { vendor = 0, ah = 0 }, {}, {}, 0
  local function add(from, item, unit)
    table.insert(buy[from], item)
    cost[from] = cost[from] + item.qty * unit
  end
  local shown, leveling = ns.Sources.OpenProfession(), C.PaysForSkill()
  for _, s in ipairs(ns.Shortages()) do
    add(s.source, { id = s.id, qty = s.qty, bags = ns.Free(s.id), mail = ns.Mailed(s.id), tool = s.tool,
      limit = not s.tool and ns.BuyLimit(s) or nil,
      shop = s.source == "ah" and ns.at.ah or nil }, s.unit) -- shop: can be shown in the Auction House
  end
  for _, l in ipairs(ns.Lines()) do
    if ns.Planner.Resells(l) then
      add("vendor", { id = l.output, qty = l.left, bags = l.toPost, mail = 0, line = l }, l.unitCost)
    elseif l.left > 0 then
      seconds = seconds + l.left * ns.Sources.CastTime(l.recipe)
      -- A part has no price and cannot be skipped. spell opens the profession, or would close it when it is open.
      craft[#craft + 1] = { id = l.output, qty = l.left * l.yield, craft = l,
        done = not l.part and (l.runs - l.left) * l.yield or nil, line = not l.part and l or nil,
        points = leveling and (ns.char.recipes[l.recipe] or {}).points or nil, -- the skill one craft gives
        spell = l.prof ~= shown and ns.Sources.OpeningSpell(l.prof) or nil }
    end
    if l.toPost > 0 then post[#post + 1] = { id = l.output, qty = l.toPost, line = l } end
  end
  -- Recipes and bags worth getting that the player neither knows nor refused, grouped by the skill they need.
  local lessons = { [false] = {}, [true] = {} }
  for _, l in ipairs(ns.Worthwhile.All()) do
    if not l.goal and ns.Sources.Open(l) then -- goals have the sections of their route
      table.insert(lessons[l.skill ~= nil], { id = l.item or l.output, name = l.name, qty = 1, learn = l })
    end
  end
  -- Paid goods the plan does not use: to sell, or to keep. Those to collect are in that section.
  local sell, keep = {}, {}
  for _, i in ipairs(ns.LeftOver()) do
    if i.act ~= "collect" then table.insert(i.act == "vendor" and sell or keep, i) end
  end
  local phases = {}
  for _, p in ipairs({
    { key = "vendor", label = "Buy from vendor", items = buy.vendor },
    { key = "ah", label = "Buy from Auction House", items = buy.ah },
    { key = "cancel", label = "Cancel", items = ns.ToCancel() },
    { key = "collect", label = "Collect", items = ns.ToCollect() },
    { key = "bank", label = "Get from bank", items = ns.ToWithdraw() },
    { key = "delivery", label = "Deliveries", items = ns.Deliveries.Rows() },
    { key = "craft", label = "Craft", items = craft, seconds = seconds },
    { key = "post", label = "Post", items = post },
    { key = "sell", label = "Sell to vendor", items = sell },
    { key = "keep", label = "Keep for later", items = keep },
    { key = "changes", label = "Changed since planning", items = ns.char.plan and ns.char.plan.changes or {} },
    { key = "learn", label = "Worth getting", items = lessons[false] },
    { key = "level", label = "Worth more skill", items = lessons[true] },
    { key = "never", label = "Never suggested", items = refused() },
  }) do
    if cost[p.key] and cost[p.key] > 0 then p.note = ns.Money(cost[p.key]) end
    if #p.items > 0 then phases[#phases + 1] = p end
  end
  for _, p in ipairs(ns.Collector.Phases()) do phases[#phases + 1] = p end
  return phases
end
