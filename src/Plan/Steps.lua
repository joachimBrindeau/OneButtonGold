-- The next action offered to the player.
local _, ns = ...
local P, C = ns.Planner, ns.Core

local function auction(phase, action) return C.Go(phase, "Go to the Auction House to " .. action, ns.Nearest("Auctioneer")) end

-- The window lets the player cast the spell: addon code may not open a profession.
local function openProfession(prof, text, about, near)
  local step = C.Go("craft", text or "Open " .. prof, near, about)
  step.spell = ns.Sources.OpeningSpell(prof)
  return step
end

-- Goods in the bank are fetched first. Those found nowhere were sold by hand: the Auction House tells.
-- inBags: only when some of it is in the bags, so that posting makes room.
local function post(inBags)
  for _, line in ipairs(ns.Lines()) do
    if ns.ReadyToPost(line) and (ns.Bags(line.output) > 0 or not inBags and ns.Bank(line.output) == 0) then
      return auction("post", "post")
    end
  end
end

local function buy(id, qty)
  local seen = ns.db.vendor[id]
  -- With few in stock, only the vendor we saw is known to have them.
  local near = not (seen and seen.stock) and ns.Nearest(id)
  return C.Go("vendor", ("Buy %s from %s"):format(ns.Goods(qty, id), near and near.name or seen and seen.who or "a vendor"), near,
    seen and seen.stock and ("%d in stock when you last looked"):format(seen.stock) or nil)
end

-- Nothing to do right here: say where to go. What does not fit in the bags is passed over, because crafting and
-- posting make room. So goods to post go before fetching what fits only in part. Only when nothing else is left, the
-- player must make room.
local function directions()
  local tight, count = ns.Mail.TooBig() -- the first item that does not fit, and how many of it
  local atMailbox = tight -- so going there does not help
  local function noRoom(id, qty) if qty > 0 and not tight then tight, count = id, qty end end
  local function fits(id, qty) -- how many of them, or nil
    local fit = math.min(qty, ns.Room(id))
    if fit > 0 then return fit end
    noRoom(id, qty)
  end
  -- The first of these that fits. What does not all fit waits until the goods in the bags are posted.
  local function fetch(list, go)
    for _, g in ipairs(list) do
      local n = fits(g.id, g.qty)
      if n then return not ns.FitAll(list) and post(true) or go(g, n) end
    end
  end
  local fetching = fetch(atMailbox and {} or ns.ToCollect(), function(g)
    return C.Go("collect", ("Collect your %s at a mailbox"):format(g.back and "returned goods" or "purchases"), ns.Nearest("Mailbox"))
  end) or fetch(ns.ToWithdraw(), function(g, n)
    return C.Go(g.source, ("Get %s from your bank"):format(ns.Goods(n, g.id)), ns.Nearest("Banker"))
  end)
  if fetching then return fetching end
  for _, line in ipairs(ns.Lines()) do
    if line.kind == "craft" then
      local n, cramped = ns.Craft.Craftable(line)
      if n > 0 then -- the same click starts the craft
        local places = (ns.char.recipes[line.recipe] or {}).places
        return openProfession(line.prof, "Craft " .. ns.Goods(n * line.yield, line.output),
          "Opens " .. line.prof .. (places and ". Needed nearby: " .. table.concat(places, ", ") or ""), places and ns.Nearest(places[1]))
      end
      if cramped then noRoom(line.output, line.yield) end
    end
  end
  local shops, ah, poor = {}, {}, nil -- { id, qty, fit } each. poor: the first item we cannot pay even one of
  local function want(from, id, qty, unit)
    if (from == shops and ns.Sources.VendorPrice(id) or unit) > GetMoney() then poor = poor or id return end
    local fit = fits(id, qty)
    if fit then from[#from + 1] = { id = id, qty = qty, fit = fit } end
  end
  for _, s in ipairs(ns.Shortages()) do
    if s.unit <= s.limit then want(s.source == "vendor" and shops or ah, s.id, s.qty, s.unit) end -- or it would not be bought there
  end
  for _, line in ipairs(ns.Lines()) do if line.kind == "vendor" then want(shops, line.output, line.left, line.unitCost) end end
  -- Fill the bags before the trip to the Auction House. Only when no vendor has a full stack or all we need to add, post first.
  -- When trips do not count, any room is filled.
  local makeRoom = shops[1] and C.Mode().trip > 0 and post(true)
  for _ = 1, #shops do
    local shop = ns.TakeNearest(shops)
    if not makeRoom or shop.fit == shop.qty or shop.fit >= (C_Item.GetItemMaxStackSizeByID(shop.id) or 1) then return buy(shop.id, shop.fit) end
  end
  if makeRoom then return makeRoom end
  if ah[1] then return ah[1].fit < ah[1].qty and post(true) or ns.at.ah and ns.Auction.NoPricesStep() or auction("ah", "buy") end
  local posting = post()
  if posting then return posting end
  if not tight then return poor and ns.Step("vendor", "Not enough gold for " .. ns.Goods(1, poor)) end
  local slots = ns.SlotsShort(tight, count)
  return ns.Step("room", slots == 1 and "Free 1 bag slot" or ("Free %d bag slots"):format(slots), nil,
    "No room for " .. ns.Goods(count, tight))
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
  local away = directions()
  if away then return away end
  if ns.Mail.News() then
    return C.Go("collect", "Collect your auction mail at a mailbox", ns.Nearest("Mailbox"), "New mail: goods may have sold or expired")
  end
  -- Only the first scan has a step of its own: later ones come with the plan.
  if C.Outdated() then return auction("plan", "plan") end
  if not ns.Sources.ScanAge() then return ns.Step("plan", "Scan prices", C.Scan, "Reads what everything sells for") end
  if ns.char.plan and ns.char.plan.rest then
    return ns.Step("plan", "Nothing worth doing now. Come back later", C.Anyway, "Earns less than half of your usual gold per hour. Click to do it anyway")
  end
  if ns.char.limit and ns.char.plan and ns.char.plan.at and C.Budget() <= 0 then
    return ns.Step("plan", "All your gold is at work. Come back when goods have sold", nil, "The gear above changes your limit")
  end
  return ns.Step("plan", "Make a plan", C.AskPlan)
end

function C.Run()
  local step = C.NextStep()
  if step.run then step.run() end
  ns.Refresh()
end

-- A profession was learned, or another vendor may be nearer now.
ns.On("SKILL_LINES_CHANGED ZONE_CHANGED_NEW_AREA", ns.Refresh)
