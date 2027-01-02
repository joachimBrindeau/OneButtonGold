-- The lists the window shows for the current plan.
local _, ns = ...
local C = ns.Core

-- What to do once before planning: the window is locked and shows this list. Nil when all is done. A missing scan hides no plan.
function C.Setup()
  local todo, scanned, prices = ns.Sources.Professions(), ns.char.scanned ~= nil, C.UsesPrices()
  if not ns.Sources.UnreadProfession() and (scanned or #ns.Lines() > 0 or not prices) then return end
  if prices then todo[#todo + 1] = { name = "Scan prices at the Auction House", read = scanned } end
  return todo
end

-- What the player never wants, as far as this character knows it. refused: what each is, for the first column.
local function refused()
  local out = {}
  local function add(key, what, id, name) out[#out + 1] = { id = id, name = name, qty = 1, never = key, refused = what } end
  for key in pairs(ns.db.never) do
    local id = tonumber(key:sub(2))
    local recipe = id and key == ns.RecipeKey(id)
    local delivery = not id and ns.Exchanges.Get(key) -- its key is longer than a letter and a number, see Exchanges/Store.lua
    if recipe then
      local known = ns.Sources.Recipe(id)
      local output = known and ns.Planner.Product(known)
      if known then add(key, ns.char.recipes[id] and "craft" or "recipe", output, not output and ns.Sources.RecipeName(id) or nil) end
    elseif id then add(key, key == ns.VendorKey(id) and "sale" or "bag", id)
    elseif delivery and delivery.by.item then add(key, "delivery", delivery.by.item) end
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

-- The steps that have something in them. qty is what is left to do, done what is behind us.
-- Items to buy also tell what is already in the bags and in the mail, who sells them (seller), nil when unknown,
-- and what all of them cost (note), in gold or in what else the vendor takes.
-- Those of one vendor come together, and the Auction House last, as the trip ends there.
-- lead: what the first column of a section tells of each item, see LEAD in PlanRows.lua. None: no such column.
local function bySeller(a, b)
  if a.source ~= b.source then return a.source == "vendor" end
  if a.seller ~= b.seller then return (a.seller or "") < (b.seller or "") end
  return a.at < b.at
end
function C.Phases()
  local buy, cost, craft, post, seconds = {}, 0, {}, {}, 0
  local sell, keep = {}, {} -- what we do not post now: to sell to a vendor, or to keep. kept: what for, see advice() in Needs.lua
  local shown, leveling = ns.Sources.OpenProfession(), C.PaysForSkill()
  local owner, deliveries, special = ns.char.deliveryOwner, ns.Deliveries.Rows()
  local function toBuy(i, gold)
    cost = cost and gold and cost + gold -- nil once one is not known
    i.at = #buy + 1
    buy[i.at] = i
  end
  for _, s in ipairs(ns.Purchases()) do
    local gold = s.unit and s.qty * s.unit
    s.note = gold and ns.Money(gold) or nil
    s.limit = not (s.tool or s.line) and ns.BuyLimit(s) or nil
    s.shop = s.source == "ah" and ns.at.ah or nil
    s.seller = s.source == "ah" and "Auction House" or ns.SellerName(s.id, ns.NearestVendor(s.id))
    toBuy(s, gold)
  end
  for _, i in ipairs(special) do toBuy(i, i.gold) end
  for _, l in ipairs(ns.Lines()) do
    if l.left > 0 and l.recipe then
      local each = ns.Sources.CastTime(l.recipe)
      seconds = seconds and each and seconds + l.left * each -- nil once one is not known
      -- A part has no price and cannot be skipped. spell opens the profession, or would close it when it is open.
      craft[#craft + 1] = { id = l.output, name = not l.output and ns.LineName(l) or nil, qty = l.left * l.yield, craft = l,
        done = not l.part and (l.runs - l.left) * l.yield or nil, line = not l.part and l or nil,
        points = leveling and (ns.char.recipes[l.recipe] or {}).points or nil, -- the skill one craft gives
        spell = l.prof ~= shown and ns.Sources.OpeningSpell(l.prof) or nil }
    elseif l.left > 0 and l.exchange and not (owner and owner.line == l.key) then -- the steps of a chosen one are listed already
      local way = l.exchange -- of one copy, see Opportunities.lua
      toBuy({ id = l.output, qty = l.left * l.yield, line = l, source = "vendor", seller = way.place and way.place.name,
        note = ns.Sources.CostText(way.cost, way.costs) }, way.cost)
    end
    if l.toPost > 0 then
      local ready = ns.ReadyToPost(l)
      table.insert(ready and post or keep, { id = l.output, qty = l.toPost, line = l, kept = not ready and "sale" or nil })
    end
  end
  table.sort(buy, bySeller)
  -- Recipes and bags worth getting that the player neither knows nor refused. Those to farm come last, as the button never leads there.
  -- later: those that only need more skill.
  local getting, later, farm = {}, {}, {}
  for _, l in ipairs(ns.Worthwhile.All()) do
    if not l.goal and ns.Sources.Open(l) then -- goals have the sections of their route
      local id = l.item or l.output
      local list = l.farm and not ns.Worthwhile.Owned(l) and farm or l.skill and later or getting
      -- A trainer's recipe has no item of its own, so it shows what it makes: the name must tell that it is the recipe.
      table.insert(list, { id = id, name = l.name or not l.item
        and ("%s: %s"):format(C_Item.GetItemClassInfo(Enum.ItemClass.Recipe), ns.Sources.RecipeName(l.recipe)) or nil,
        qty = 1, learn = l })
    end
  end
  tAppendAll(getting, farm)
  -- Paid goods the plan does not use. Those to collect are in that section.
  for _, i in ipairs(ns.LeftOver()) do
    if i.act ~= "collect" then table.insert(i.act == "vendor" and sell or keep, i) end
  end
  if C.Cleans() then tAppendAll(keep, ns.Staying()) end
  local phases = {}
  for _, p in ipairs({
    { key = "buy", label = "Buy", items = buy, note = (cost or 0) > 0 and ns.Money(cost) or nil, lead = "seller" },
    { key = "cancel", label = "Cancel auctions", items = ns.ToCancel() },
    { key = "collect", label = "Collect from mailbox", items = ns.ToCollect(), lead = "use" },
    { key = "bank", label = "Get from bank", items = ns.ToWithdraw(), lead = "use" },
    { key = "delivery", label = "Deliveries", items = deliveries },
    { key = "craft", label = "Craft", items = craft, seconds = seconds },
    { key = "post", label = "Post at Auction House", items = post },
    { key = "sell", label = "Sell to vendor", items = sell },
    { key = "keep", label = "Keep", items = keep, lead = "kept" },
    { key = "changes", label = "Changed since planning", items = ns.char.plan and ns.char.plan.changes or {} },
    { key = "learn", label = "Worth getting", items = getting, lead = "from" },
    -- Those who level or collect get there anyway.
    { key = "level", label = "Worth more skill", items = (leveling or C.Collects()) and {} or later, lead = "from" },
    { key = "never", label = "Never suggested", items = refused(), lead = "refused" },
  }) do
    if #p.items > 0 then phases[#phases + 1] = p end
  end
  tAppendAll(phases, ns.Collector.Phases())
  return phases
end
