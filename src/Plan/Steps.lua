-- The next action offered to the player.
local _, ns = ...
local P, C = ns.Planner, ns.Core

local function auction(phase, action, skip) return C.Go(phase, "Go to the Auction House to " .. action, ns.Stop("Auctioneer"), nil, skip) end
-- For work of the plan. Nil when the player passed over that trip.
local function auctionTrip(phase, action) return not C.Passed("ah") and auction(phase, action, { pass = "ah" }) or nil end

-- The window lets the player cast the spell: addon code may not open a profession.
local function openProfession(prof, text, about, near, skip)
  local step = C.Go("craft", text or "Open " .. prof, near, about, skip)
  step.spell = ns.Sources.OpeningSpell(prof)
  return step
end

-- Goods in the bank are fetched first. Those found nowhere were sold by hand: the Auction House tells.
-- inBags: only when some of it is in the bags, so that posting makes room.
-- Goods in the bags do not lead to the Auction House while we are there: it offered what the game lets us post.
-- Those without a price go before any other trip: away from there, they would lead straight back.
local function post(inBags)
  if ns.at.ah and ns.Auction.SilentPost() then return ns.Auction.NoPricesStep() end
  for _, line in ipairs(ns.Lines()) do
    if ns.PlanPosting(line) then
      local place = ns.PostingPlace(line.output)
      local nowhere = not inBags and place == "nowhere"
      if nowhere and ns.at.ah then P.Recheck(line, ns.PlanAtHand(line.output)) -- they left since we came: counted as at a new visit
      elseif nowhere or place == "bags" and not ns.at.ah then return auctionTrip("post", "post") end
    end
  end
end

local function buy(id, qty, near)
  local seen = ns.db.vendor[id]
  return ns.Core.Go("vendor", ("Buy %s from %s"):format(ns.Goods(qty, id), ns.SellerName(id, near) or "a vendor"), near,
    seen and seen.stock and ("%d in stock when you last looked"):format(seen.stock) or nil, { goods = id })
end

-- To a vendor with what only he should get. Not while we are at one: he was offered what he can have.
local function vendorTrip()
  if ns.at.merchant then return end
  for _, i in ipairs(ns.ToVendor()) do
    local n = math.min(i.qty, ns.VendorStock(i.id))
    if n > 0 then
      local near = ns.Stop(ns.ANY_VENDOR)
      return C.Go("sell", ("Sell %s to %s"):format(ns.Goods(n, i.id), near and near.name or "any vendor"), near, "The Auction House pays less", { pass = i.pass })
    end
  end
end

-- Nothing to do right here: say where to go. What does not fit in the bags is passed over, because crafting and
-- posting make room. So goods to post go before fetching what fits only in part. Only when nothing else is left, the
-- player must make room.
local function directions(auctionCapped)
  local tight, count -- the first item that does not fit, and how many of it
  if not C.Passed("mail") then tight, count = ns.Mail.TooBig() end
  local atMailbox = tight -- so going there does not help
  local function noRoom(id, qty) if qty > 0 and not tight then tight, count = id, qty end end
  local function fits(id, qty, least) -- how many of them, or nil. least: fewer cannot be taken
    local room = ns.Room(id)
    local fit = math.min(qty, room)
    if fit > 0 and room >= (least or 1) then return fit end
    noRoom(id, qty)
  end
  -- The first of these that fits makes a stop. What does not all fit waits until the goods in the bags are posted. So do
  -- returned goods, which nothing else needs: one trip for all of them.
  local function fetch(list, least)
    for _, g in ipairs(list) do
      local n = fits(g.id, g.qty, least and least(g.id))
      if n then
        local first = (g.use == "back" or not ns.FitAll(list)) and post(true)
        g.fit = n
        return not first and g or nil, first
      end
    end
  end
  local mail, first = fetch(atMailbox and {} or ns.ToCollect())
  if first then return first end
  local bank, postBeforeBank = fetch(ns.ToWithdraw(), function(id) return math.min(ns.Bank(id), ns.FullStack(id)) end) -- whole stacks
  first = not mail and postBeforeBank -- the mailbox does not wait for what the bank cannot give yet
  if first then return first end
  for _, line in ipairs(not (mail or bank) and ns.Craft.Lines() or {}) do -- a craft waits for what the mailbox and the bank have for it
    local n, cramped = ns.Craft.Craftable(line)
    if n > 0 then -- the same click starts the craft
      local places = ns.Sources.Places(line.recipe)
      return openProfession(line.prof, "Craft " .. ns.Crafts(line, n),
        "Opens " .. line.prof .. (places and ". Needed nearby: " .. table.concat(places, ", ") or ""), places and ns.Stop(places[1]), ns.Craft.Skip(line))
    end
    if cramped then noRoom(line.output, line.yield) end
  end
  local function fitting(list) -- { id, qty, fit } each
    return tFilter(list, function(g)
      g.fit = fits(g.id, g.qty)
      return g.fit ~= nil
    end, true)
  end
  local shops, ah, poor, capped, unpriced = ns.ToBuy()
  shops, ah = fitting(shops), auctionCapped and {} or fitting(ah)
  -- Fill the bags before the trip to the Auction House. Only when no vendor has a full stack or all we need to add, post first.
  local makeRoom = shops[1] and post(true)
  if makeRoom then
    shops = tFilter(shops, function(shop)
      if shop.fit < shop.qty and shop.fit < ns.FullStack(shop.id) then return false end
      local overseas, near = ns.Overseas(shop.id)
      shop.place = near
      return not overseas -- post before a long journey
    end, true)
  end
  local stop = ns.StopRun(mail, bank, shops)[1] -- the one that takes the least time on the way to the Auction House
  if stop then
    local g, near = stop.item, stop.place or nil
    if stop.id == "Mailbox" then
      return C.Go("collect", ("Collect your %s at a mailbox"):format(g.use == "back" and "returned goods" or "purchases"), near, nil, { pass = "mail" })
    elseif stop.id == "Banker" then
      return C.Go("bank", ("Get %s from your bank"):format(ns.Goods(g.fit, g.id)), near, nil, { pass = "bank" })
    end
    return buy(g.id, g.fit, near)
  end
  if makeRoom then return makeRoom end
  local buying = ah[1] and (ah[1].fit < ah[1].qty and post(true) or ns.at.ah and ns.Auction.NoPricesStep() or auctionTrip("ah", "buy"))
  local trip = buying or post() or not ns.at.ah and ns.ToCancel()[1] and auctionTrip("cancel", "cancel")
  trip = trip or vendorTrip()
  if trip then return trip end
  if not tight then
    if capped then return C.CapStep("plan", poor) end
    if auctionCapped then return end
    if poor then
      local step = ns.Step("vendor", "Not enough gold for " .. ns.Goods(1, poor), nil, "The plan continues when you have enough gold to buy one.", { goods = poor })
      step.poor = true
      return step
    end
    if unpriced then
      local step = ns.Step("vendor", "No current vendor price for " .. ns.Name(unpriced), nil, "The plan cannot buy it without a current price.", { goods = unpriced })
      step.unpriced = true
      return step
    end
    return
  end
  local slots = ns.SlotsShort(tight, count)
  return ns.Step("room", "Free " .. ns.Many(slots, "bag slot"), nil,
    "No room for " .. ns.Goods(count, tight), atMailbox and { pass = "mail" } or nil)
end

local function nextStep()
  local at = ns.at
  if C.Planning() then return C.PlanningStep() end
  -- Only posting comes before all recipes are known.
  local unread = ns.Sources.UnreadProfession()
  if unread then
    local first = at.ah and ns.Auction.Step(true)
    if first then first.here = true end
    return first or openProfession(unread)
  end
  ns.Mail.Forget()
  ns.Deliveries.SizeCrafts()
  ns.Merchant.DropBlocked()
  P.Parts(ns.Lines(), ns.Incoming)
  local atAuction = at.ah and ns.Auction.Step() -- first, in case the game did not tell that another window closed
  local auctionCapped = atAuction and atAuction.capped
  local here = (not auctionCapped and atAuction)
    or (at.mail and ns.Mail.Step())
    or (at.bank and ns.Banker.Step())
    or ns.Delivery.Step()
    or (C.Unbegun() and ns.Lesson.Here()) -- a recipe comes before the materials of a plan that it will change
    or (at.merchant and ns.Merchant.Step())
    or ns.Lesson.Here()
    or ns.Merchant.Unconfirmed()
  local urgent
  if not here then
    ns.Craft.Prepare()
    urgent = not ns.Craft.Busy() and ns.Lesson.Urgent() -- crafts that run are finished first
    here = not urgent and ns.Craft.Step()
  end
  if ns.char.plan then P.Total(ns.char.plan) end -- after the steps, which can change it
  if here then here.here = true return here end
  if not urgent and ns.BankUnread() and not C.Passed("bank") then
    return C.Go("bank", "Open your bank to see what can be sold", ns.Stop("Banker"), "Once is enough. The gear can leave your bank alone", { pass = "bank" })
  end
  local lesson = urgent or C.Unbegun() and ns.Lesson.Away(true)
  local away = lesson and (post(true) or lesson) or directions(auctionCapped)
  local blocked = away and (away.capped or away.poor or away.unpriced) and away -- said only when there is nothing else to do
  if blocked then away = nil end
  away = away or ns.Delivery.Away()
  if away then return away end
  if ns.Mail.News() and not C.Passed("mail") then
    return C.Go("collect", "Collect your auction mail at a mailbox", ns.Stop("Mailbox"), "New mail: goods may have sold or expired", { pass = "mail" })
  end
  local silent = at.ah and ns.Auction.NoPricesStep()
  local learn = not (blocked and blocked.poor) and ns.Lesson.Away() -- after the mail, which can bring the gold for it
  if learn then return learn end
  if auctionCapped or blocked then return auctionCapped and atAuction or blocked end
  if silent then return silent end
  if C.Collects() then return ns.Recipes.Rest() end
  local noSale = C.Cleans() and ns.WhyNoSale()
  if noSale then
    if noSale.off then return ns.Step("plan", noSale[1][1], nil, noSale[2][1]) end
    if C.Unsold() and not C.Passed("ah") then return auction("plan", "sell what you have", { pass = "ah" }) end
    if not next(ns.ForSale()) then return ns.Step("plan", noSale[1][1], C.NewPlan, noSale[2][1] .. ". Click to look again") end
  end
  -- Only the first scan has a step of its own: later ones come with the plan.
  if C.Outdated() then return auction("plan", "plan") end
  if not ns.char.scanned then return ns.Step("plan", "Scan prices", C.Scan, "Reads what everything sells for") end
  local refused = ns.Delivery.Refused()
  if refused then return refused end
  if ns.char.limit and ns.char.plan and ns.char.plan.at and C.Budget() <= 0 then
    return ns.Step("plan", "All your gold is at work. Come back when goods have sold", nil, "The gear above changes your limit")
  end
  local _, _, sales = ns.Ledger.Coming()
  if sales.due and sales.copper >= GetMoney() then -- it at least doubles what the next plan can use
    local due = date("*t", sales.due)
    return ns.Step("plan", "Waiting for " .. ns.Rounded(sales.copper) .. " from your sales", C.NewPlan,
      ("The first gold comes by mail at about %s. A new plan follows once you collect it. Click to look again now"):format(
        GameTime_GetFormattedTime(due.hour, due.min, true)))
  end
  local stuck = C.LossNeeded()[1]
  if stuck then
    return ns.Step("plan", ("%s needs a loss of %s a point"):format(stuck.prof, ns.Money(stuck.loss)), nil,
      "No craft gives skill for less now. Accept it in the gear above, or wait for better prices")
  end
  return ns.Step("plan", noSale and noSale[1][1] or "Nothing to do now", C.NewPlan,
    "The next plan follows by itself, at the latest when you visit the Auction House. Click to look again now")
end

function C.NextStep()
  local step = nextStep()
  if step.learnWay and ns.Deliveries.Choose(step.learnWay) then return nextStep() end
  if not (ns.Deliveries.Active() or C.Planning() or C.Scanning() or C.Outdated()) and step.phase == "plan" then
    for _, line in ipairs(ns.Lines()) do
      if line.exchange and line.left > 0 and ns.Deliveries.Choose(line.exchange, line) then return nextStep() end
    end
  end
  return step
end

-- Steps and their closures are rebuilt at each look. Compare what the player was offered, not the closure.
local function matches(a, b)
  if a.phase ~= b.phase or a.text ~= b.text or a.spell ~= b.spell or a.item ~= b.item or a.here ~= b.here then return false end
  if a.near == b.near then return true end
  return a.near and b.near and a.near.name == b.near.name and a.near.map == b.near.map and a.near.x == b.near.x and a.near.y == b.near.y
end

-- True when it did what was shown. phase: only a step of this kind.
function C.Run(shown, phase)
  local step = C.NextStep()
  if phase and step.phase ~= phase then return end
  if step.phase == "craft" and ns.Settling() then return end
  local runs = step.run and (not shown or shown.run and matches(step, shown))
  if runs then step.run() end
  ns.Refresh()
  return runs
end

local FOLK = { vendor = true, trainer = true, quest = true } -- the ways to a recipe that lead to someone
-- True when skipping this step tells that nobody is where it led: a seller, a trainer or who takes a quest.
function C.FindsNobody(step)
  local learn = step.skip and step.skip.learn
  local folk = step.phase == "vendor" or step.phase == "delivery" or step.phase == "learn" and learn and FOLK[learn.from] and not ns.Recipes.Owned(learn)
  return folk and ns.SeesNobody(step.to) or false
end
-- Leaves out what the button shows, as long as that is still the next step.
function C.SkipStep(shown)
  local step = C.NextStep()
  if step.skip and shown and shown.skip and matches(step, shown) and step.skip.goods == shown.skip.goods then
    -- Nobody is where we led him: another seller may have the goods, and ns.Merchant.DropBlocked lets go of them when none does.
    local nobody = C.FindsNobody(step)
    if nobody then ns.NobodyThere(step.to) end
    if not (nobody and step.skip.goods) then return C.SkipItem(step.skip) end
  end
  ns.Refresh()
end

-- A profession was learned, or another vendor may be nearer now.
ns.On("SKILL_LINES_CHANGED ZONE_CHANGED_NEW_AREA", ns.Refresh)
