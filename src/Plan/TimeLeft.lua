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
  local waits = T.waits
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
  for _, s in ipairs(ns.Shortages()) do
    local auction = s.source == "ah"
    if not (auction and noAuction) then
      T.Add(todo, s.source, s.id)
      if auction then buys = true else vendors[#vendors + 1] = s end
      if auction and noMail then todo["collect" .. s.id] = nil
      else usable[s.id] = usable[s.id] + s.qty - (s.delivery or 0) end
    end
  end
  -- How many runs of a line we will have the materials for. A part comes before what needs it.
  local function craftRuns(l)
    local n = l.left
    for _, i in ipairs(ns.Planner.Inputs(l)) do n = math.min(n, math.floor(usable[i.id] / i.qty)) end
    for _, i in ipairs(ns.Planner.Inputs(l)) do usable[i.id] = usable[i.id] - n * i.qty end
    if l.part then usable[l.output] = usable[l.output] + n * l.yield end
    return n
  end
  local unknown = false -- the game does not tell how long one of the crafts takes
  local function craft(recipe, n)
    local each = ns.Sources.CastTime(recipe)
    if each then total = total + n * each elseif n > 0 then unknown = true end
  end
  local sites = {} -- such as an anvil, in the order of the crafts
  for _, l in ipairs(ns.Lines()) do
    local n = craftRuns(l)
    if ns.Planner.Resells(l) then
      T.Add(todo, "vendor", l.output)
      vendors[#vendors + 1] = { id = l.output }
    end
    if l.recipe then
      craft(l.recipe, n)
      if n > 0 then sites[#sites + 1] = (ns.Sources.Places(l.recipe) or {})[1] end
    end
    local ready, inBags = ns.ReadyToPost(l), l.output and ns.PlanPostable(l.output) > 0
    local banked = noBank and ready and not inBags and ns.PlanBank(l.output) > 0
    if l.output and not l.part and (n > 0 or ready and not banked) then post(l.output) end
    if ready and inBags and not noAuction and mail[1] and mail[1].use == "back" then postFirst = true end
  end
  for _, m in ipairs(mail) do
    T.Add(todo, "collect", m.id)
    if m.use == "back" then post(m.id) end -- returned goods are posted again
  end
  if postFirst then go("Auctioneer") end
  local run = {} -- the stops that can come in any order, as the steps lead to them. Not the one whose window is open
  local function service(name) if name ~= place then run[#run + 1] = { id = name, service = true } end end
  if mail[1] and not (buys and at.ah) then service("Mailbox") end
  for i, s in ipairs(ns.ToWithdraw()) do
    T.Add(todo, "bank", s.id)
    if i == 1 then service("Banker") end
  end
  tAppendAll(run, vendors)
  for _, stop in ipairs(ns.StopRun(run, spot)) do
    if stop.item.service then go(stop.item.id, stop.place) else go(T.VendorOf(stop.item.id, spot, stop.place)) end
  end
  if buys then
    if not at.ah then go("Auctioneer") end
    if not noMail then go("Mailbox") end
  end
  for _, site in ipairs(sites) do -- the first way counts only when we are not there
    if not sites[site] then
      sites[site] = true
      local to = ns.Stop(site, spot)
      if spot ~= nil or T.Away(to) then go(site, to or false) end
    end
  end
  if ns.Deliveries.Ready() then
    for _, l in ipairs(ns.Deliveries.CraftParts()) do craft(l.recipe, l.left) end
    for _, s in ipairs(ns.Deliveries.List()) do
      local r, runs = ns.Exchanges.Get(s.id), ns.Deliveries.Remaining(s)
      if r and runs > 0 then
        total = total + runs * T.Pace((r.by.vendor or r.by.use) and "vendor" or "delivery")
        if r.by.quest or r.by.vendor then go(r.place or r.id, r.place and (ns.Nearest(r.place, spot) or false) or false) end
      end
    end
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
  for _, seconds in pairs(todo) do total = total + seconds end
  if unknown then return end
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
