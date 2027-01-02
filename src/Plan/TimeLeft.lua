-- Estimates the time remaining on the plan.
local _, ns = ...
local T = ns.Time

-- Seconds until everything of the plan is posted, nil when that is not known, stop by stop, in the order of the steps. Not the wait for buyers, nor a scan.
-- Nor what the player passed over: a trip, and the crafts and posts that need it.
local last = 0 -- the last full answer, shown while the planner still owes a way
function T.Left()
  local todo, total, at = {}, 0, ns.at
  local noAuction, noMail, noBank = ns.Core.Passed("ah"), ns.Core.Passed("mail"), ns.Core.Passed("bank")
  local place, spot = ns.StopHere(), nil
  local function go(name, to)
    if name == place then
      local from = spot or spot == nil and ns.Here()
      if not (from and to) or ns.SamePlace(from, to) then return end
    end
    if to == nil then to = ns.Stop(name, spot) or false end
    total, place, spot = total + T.Way(spot, to), name, to
  end
  local waits, provisional = T.waits, T.provisional
  local vendors, buys, posts = {}, false, false
  local mail, postFirst = ns.ToCollect(), false -- goods in the bags are posted before returned ones are collected
  local function post(id)
    if noAuction then return end
    T.Add(todo, "post", id)
    posts = true
  end
  local usable = setmetatable({}, { __index = function(_, id) -- materials for the crafts, by item: those within reach, and those we will get
    return ns.Free(id) + (noMail and 0 or ns.ArrivingMail(id)) + (noBank and 0 or ns.BankedMaterials(id))
  end })
  for _, s in ipairs(ns.PlanPurchases()) do
    local auction = s.source == "ah"
    T.Add(todo, s.source, s.id)
    if auction then buys = true else vendors[#vendors + 1] = s end
    if auction and noMail then todo["collect" .. s.id] = nil
    elseif not s.line then usable[s.id] = usable[s.id] + s.qty - (s.delivery or 0) end -- goods to resell are no materials
  end
  local sites, visited = {}, {} -- each craft may reuse a visit that comes after its inputs are ready
  local made, deliveryMade = {}, {}
  -- How many runs of a line we will have the materials for. A part comes before what needs it.
  local function craftRuns(l)
    local n, after = l.left, 0
    for _, i in ipairs(ns.Planner.Inputs(l)) do n = math.min(n, math.floor(usable[i.id] / i.qty)) end
    for _, i in ipairs(ns.Planner.Inputs(l)) do
      local stock, part = usable[i.id], made[i.id]
      usable[i.id] = stock - n * i.qty
      if part then -- already-owned copies can be used without waiting for the part's visit
        if usable[i.id] < part.qty then after = math.max(after, part.visit) end
        part.qty = math.min(part.qty, usable[i.id])
      end
    end
    return n, after
  end
  local unknown = false -- the game does not tell how long one of the crafts takes
  local function craft(l, n, after)
    local each = ns.Sources.CastTime(l.recipe)
    if each then total = total + n * each else unknown = true end
    local site = (ns.Sources.Places(l.recipe) or {})[1]
    if not site then return after end
    if not visited[site] or visited[site] < after then
      sites[#sites + 1], visited[site] = site, #sites + 1
    end
    return visited[site]
  end
  for _, l in ipairs(ns.WorkLines()) do
    local n, after = l.left, 0
    if l.delivery then
      for _, i in ipairs(ns.Planner.Inputs(l)) do
        if deliveryMade[i.id] and ns.Deliveries.CraftStock(i.id) < n * i.qty then after = math.max(after, deliveryMade[i.id]) end
      end
    else n, after = craftRuns(l) end
    if l.recipe and n > 0 then
      local visit = craft(l, n, after)
      if l.delivery then deliveryMade[l.output] = visit
      elseif l.part then
        local qty = n * l.yield
        usable[l.output] = usable[l.output] + qty
        made[l.output] = { qty = qty, visit = visit }
      end
    end
    local lies = l.output and ns.PlanPosting(l) and ns.PostingPlace(l.output)
    if l.output and not l.part and (n > 0 or lies and not (noBank and lies == "bank")) then post(l.output) end
    if lies == "bags" and not noAuction and mail[1] and mail[1].use == "back" then postFirst = true end
  end
  for _, m in ipairs(mail) do
    T.Add(todo, "collect", m.id)
    if m.use == "back" then post(m.id) end -- returned goods are posted again
  end
  if postFirst then go("Auctioneer") end
  local bank = ns.ToWithdraw()
  for _, s in ipairs(bank) do T.Add(todo, "bank", s.id) end
  -- The open mailbox or bank takes no trip. A visit to post can also buy before leaving for the mail.
  local buyHere = buys and (at.ah or postFirst)
  local fetch = place ~= "Mailbox" and not buyHere and mail[1]
  for _, stop in ipairs(ns.StopRun(fetch, place ~= "Banker" and bank[1], vendors, spot)) do
    local name = stop.item.source and T.VendorOf(stop.id, spot, stop.place) or stop.id
    go(name, stop.place)
  end
  if buys then
    if not buyHere then go("Auctioneer") end
    if not noMail then go("Mailbox") end
  end
  for _, site in ipairs(sites) do -- the first way counts only when we are not there
    local to = ns.Stop(site, spot)
    local here = spot == nil and to and ns.Here()
    if spot ~= nil or here and not ns.SamePlace(here, to) then go(site, to or false) end
  end
  for _, c in ipairs(ns.ToCancel()) do
    T.Add(todo, "cancel", c.auction)
    posts = true
  end
  if posts then go("Auctioneer") end
  for _, i in ipairs(ns.ToVendor()) do
    T.Add(todo, "vendor", i.id)
    go(at.merchant and place or ns.ANY_VENDOR)
  end
  if ns.Deliveries.Ready() then
    for _, s in ipairs(ns.Deliveries.List()) do
      local r, runs = ns.Exchanges.Get(s.id), ns.Deliveries.Remaining(s)
      if r and runs > 0 then
        total = total + runs * T.Pace((r.by.vendor or r.by.use) and "vendor" or "delivery")
        if r.by.quest or r.by.vendor then go(r.place or r.id, r.place and (ns.Nearest(r.place, spot) or false) or false) end
      end
    end
  end
  for _, seconds in pairs(todo) do total = total + seconds end
  if unknown then return end
  if T.provisional ~= provisional then return total end -- show the walking estimate without keeping it
  local plan = ns.char.plan or {} -- plan.time: for all of it, from the first full answer
  if T.waits == waits then last, plan.time = total, plan.time or total end
  return last
end

-- What all of the plan should earn, including its quest round.
function T.Projected(plan) return plan.profit + ns.Deliveries.RoundGain() end

-- What all of the plan should earn an hour, and the seconds it still takes. No rate once it is done.
function T.PerHour(plan)
  if not plan then return nil, 0 end
  local left = T.Left() -- also sets plan.time
  if not left then return nil, 0 end -- nothing to show
  if plan.spend <= 0 and plan.profit == 0 and not plan.points and not ns.Deliveries.Active() then return nil, left end
  return left > 0 and (plan.time or 0) > 0 and T.Projected(plan) * SECONDS_PER_HOUR / plan.time or nil, left
end
