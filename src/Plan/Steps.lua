-- The next action offered to the player.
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
