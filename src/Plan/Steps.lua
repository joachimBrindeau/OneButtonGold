-- The next step: decides what to do, and does it when the player clicks. Also the lists of the window.
local _, ns = ...
local P, C = ns.Planner, ns.Core

-- The window lets the player cast the spell: addon code may not open a profession.
local function openProfession(prof, text, about, near)
  local step = C.Go("craft", text or "Open " .. prof, near, about)
  step.spell = ns.Sources.OpeningSpell(prof)
  return step
end

-- Nothing to do right here: say where to go. What does not fit in the bags is passed over, because crafting and
-- posting make room. So goods to post go before fetching what fits only in part. Only when nothing else is left, the
-- player must make room.
local function directions()
  local function post(inBags)
    for _, line in ipairs(ns.Lines()) do
      if ns.ReadyToPost(line) and (not inBags or ns.Bags(line.output) > 0) then
        return C.Go("post", "Go to the Auction House to post", ns.Nearest("Auctioneer"))
      end
    end
  end
  local tight, count = ns.Mail.TooBig() -- the first item that does not fit, and how many of it
  local atMailbox = tight -- so going there does not help
  local function noRoom(id, qty) if qty > 0 and not tight then tight, count = id, qty end end
  local function fits(id, qty) -- how many of them, or nil
    local fit = math.min(qty, ns.Room(id))
    if fit > 0 then return fit end
    noRoom(id, qty)
  end
  local function buy(id, qty)
    local seen = ns.db.vendor[id]
    -- With few in stock, only the vendor we saw is known to have them.
    local near = not (seen and seen.stock) and ns.Nearest(id)
    return C.Go("vendor", ("Buy %d %s from %s"):format(qty, ns.Name(id), near and near.name or seen and seen.who or "a vendor"), near,
      seen and seen.stock and ("%d in stock when you last looked"):format(seen.stock) or nil)
  end
  for _, m in ipairs(ns.ToCollect()) do
    if not atMailbox and fits(m.id, m.qty) then return C.Go("collect", "Collect your purchases at a mailbox", ns.Nearest("Mailbox")) end
  end
  for _, s in ipairs(ns.ToWithdraw()) do
    local n = fits(s.id, s.qty)
    if n then return n < s.qty and post(true) or C.Go(s.source, ("Get %d %s from your bank"):format(n, ns.Name(s.id)), ns.Nearest("Banker")) end
  end
  for _, line in ipairs(ns.Lines()) do
    if line.kind == "craft" then
      local n, cramped = ns.Craft.Craftable(line)
      if n > 0 then -- the same click starts the craft
        local places = (ns.char.recipes[line.recipe] or {}).places
        return openProfession(line.prof, ("Craft %d %s"):format(n * line.yield, ns.Name(line.output)),
          "Opens " .. line.prof .. (places and ". Needed nearby: " .. table.concat(places, ", ") or ""), places and ns.Nearest(places[1]))
      end
      if cramped then noRoom(line.output, line.yield) end
    end
  end
  local shops, ah = {}, {}
  local function want(from, id, qty)
    local fit = fits(id, qty)
    if fit then from[#from + 1] = { id = id, qty = fit, part = fit < qty } end
  end
  for _, s in ipairs(ns.Shortages()) do
    if s.unit <= s.limit then want(s.source == "vendor" and shops or ah, s.id, s.qty) end -- or it would not be bought there
  end
  for _, line in ipairs(ns.Lines()) do if line.kind == "vendor" then want(shops, line.output, line.left) end end
  local shop = ns.TakeNearest(shops)
  if shop then return shop.part and post(true) or buy(shop.id, shop.qty) end
  if ah[1] then return ah[1].part and post(true) or C.Go("ah", "Go to the Auction House to buy", ns.Nearest("Auctioneer")) end
  local posting = post()
  if posting or not tight then return posting end
  local slots = ns.SlotsShort(tight, count)
  return ns.Step("room", slots == 1 and "Free 1 bag slot" or ("Free %d bag slots"):format(slots), nil,
    ("No room for %d %s"):format(count, ns.Name(tight)))
end

-- What to do once before planning: the window is locked and shows this list. Nil when all is done. A missing scan hides no plan.
function C.Setup()
  local todo, scanned = ns.Sources.Professions(), ns.Sources.ScanAge() ~= nil
  if not ns.Sources.UnreadProfession() and (scanned or #ns.Lines() > 0) then return end
  todo[#todo + 1] = { name = "Scan prices at the Auction House", read = scanned }
  return todo
end

-- A plan needs prices. Only the first scan has a step of its own: later ones come with the plan.
local function getPrices()
  if C.Outdated() then return C.Go("plan", "Go to the Auction House to plan", ns.Nearest("Auctioneer")) end
  if not ns.Sources.ScanAge() then return ns.Step("plan", "Scan prices", C.Scan, "Reads what everything sells for") end
end

function C.NextStep()
  local at = ns.at
  -- Nothing else before all recipes are known.
  local unread = ns.Sources.UnreadProfession()
  if unread then return openProfession(unread) end
  if C.Planning() then return ns.Step("plan", "Making your plan...") end
  ns.Mail.Forget()
  P.Parts(ns.Lines(), ns.Incoming)
  local here = (at.mail and ns.Mail.Step())
    or (at.merchant and ns.Merchant.Step())
    or (at.ah and ns.Auction.Step())
    or ns.Craft.Step()
  if ns.char.plan then P.Total(ns.char.plan) end -- after the steps, which can change it
  if here then here.here = true return here end
  return directions() or getPrices() or ns.Step("plan", "Make a plan", C.AskPlan)
end

function C.Run()
  local step = C.NextStep()
  if step.run then step.run() end
  ns.Refresh()
end

ns.On("SKILL_LINES_CHANGED", ns.Refresh) -- a profession was learned
ns.On("ZONE_CHANGED_NEW_AREA", ns.Refresh) -- another vendor may be nearer now

-- Recipes worth learning that the player neither knows nor refused. above: those that need more skill first.
local function lessons(above)
  local out = {}
  for _, l in ipairs(ns.char.learn or {}) do
    if (l.skill ~= nil) == above and not ns.Sources.Knows(l.recipe) and not ns.db.never[ns.RecipeKey(l.recipe)] then
      out[#out + 1] = { id = l.item or l.output, qty = 1, learn = l }
    end
  end
  return out
end

-- What the player never wants, as far as this character knows it.
local function refused()
  local out = {}
  for key in pairs(ns.db.never) do
    local id = tonumber(key:sub(2))
    if key == ns.RecipeKey(id) then
      local recipe = ns.char.recipes[id] or ns.char.lessons[id]
      id = recipe and recipe.output
    end
    if id then out[#out + 1] = { id = id, qty = 1, never = key } end
  end
  table.sort(out, function(a, b) return a.never < b.never end)
  return out
end

-- How many products of the plan are done, and of how many. Not parts, nor what a check took off before any was made.
function C.Progress()
  local done, all = 0, 0
  for _, l in ipairs(ns.Lines()) do
    if not l.part and (l.runs > 0 or l.toPost > 0) then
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
  local shown = ns.Sources.OpenProfession()
  for _, s in ipairs(ns.Shortages()) do
    add(s.source, { id = s.id, qty = s.qty, bags = ns.Free(s.id), mail = ns.char.mail[s.id] or 0, tool = s.tool,
      limit = not s.tool and math.floor(s.limit) or nil,
      shop = s.source == "ah" and ns.at.ah or nil }, s.unit) -- shop: can be shown in Auctionator
  end
  for _, l in ipairs(ns.Lines()) do
    if l.kind == "vendor" and l.left > 0 then
      add("vendor", { id = l.output, qty = l.left, bags = l.toPost, mail = 0, line = l }, l.unitCost)
    elseif l.left > 0 then
      seconds = seconds + l.left * ns.Sources.CastTime(l.recipe)
      -- A part has no price and cannot be skipped. spell opens the profession, or would close it when it is open.
      craft[#craft + 1] = { id = l.output, qty = l.left * l.yield, craft = l,
        done = not l.part and (l.runs - l.left) * l.yield or nil, line = not l.part and l or nil,
        spell = l.prof ~= shown and ns.Sources.OpeningSpell(l.prof) or nil }
    end
    if l.toPost > 0 then post[#post + 1] = { id = l.output, qty = l.toPost, line = l } end
  end
  local phases = {}
  for _, p in ipairs({
    { key = "vendor", label = "Buy from vendor", items = buy.vendor, note = cost.vendor > 0 and ns.Money(cost.vendor) or nil },
    { key = "ah", label = "Buy from Auction House", items = buy.ah, note = cost.ah > 0 and ns.Money(cost.ah) or nil },
    { key = "collect", label = "Collect", items = ns.ToCollect() },
    { key = "craft", label = "Craft", items = craft, seconds = seconds },
    { key = "post", label = "Post", items = post },
    { key = "changes", label = "Changed since planning", items = ns.char.plan and ns.char.plan.changes or {} },
    { key = "learn", label = "Worth learning", items = lessons(false) },
    { key = "level", label = "Worth more skill", items = lessons(true) },
    { key = "never", label = "Never suggested", items = refused() },
  }) do
    if #p.items > 0 then phases[#phases + 1] = p end
  end
  return phases
end
