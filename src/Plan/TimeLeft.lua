-- Estimates the time remaining on the plan.
local _, ns = ...
local T = ns.Time

-- Seconds until everything of the plan is posted, stop by stop, in the order of the steps. Not the wait for buyers, nor a scan.
local last = 0 -- the last full answer, shown while the planner is busy
function T.Left()
  local todo, total, at = {}, 0, ns.at
  local place, spot = ns.StopHere(), nil
  local function go(name, to)
    if name == place then return end
    if to == nil then to = ns.Nearest(name, spot) or false end
    total, place, spot = total + T.Way(spot, to), name, to
  end
  T.busy = false
  local vendors, buys, posts = {}, false, false
  for _, s in ipairs(ns.Shortages()) do
    T.Add(todo, s.source, s.id)
    if s.source == "ah" then buys = true else vendors[#vendors + 1] = s end
  end
  for _, l in ipairs(ns.Lines()) do
    if ns.Planner.Resells(l) then
      T.Add(todo, "vendor", l.output)
      vendors[#vendors + 1] = { id = l.output }
    end
    if l.recipe then total = total + l.left * ns.Sources.CastTime(l.recipe) end
    if not l.part and (l.left > 0 or ns.ReadyToPost(l)) then
      T.Add(todo, "post", l.output)
      posts = true
    end
  end
  local mail = ns.ToCollect()
  for _, m in ipairs(mail) do
    T.Add(todo, "collect", m.id)
    if m.back then T.Add(todo, "post", m.id) posts = true end -- returned goods are posted again
  end
  if mail[1] and not (buys and at.ah) then go("Mailbox") end
  for _, s in ipairs(ns.ToWithdraw()) do
    T.Add(todo, "bank", s.id)
    go("Banker")
  end
  for _ = 1, #vendors do go(T.VendorOf(ns.TakeNearest(vendors, spot).id, spot)) end
  if buys then
    if not at.ah then go("Auctioneer") end
    go("Mailbox")
  end
  local sites = {} -- such as an anvil. The first way counts only when we are not there
  for _, l in ipairs(ns.Lines()) do
    local site = l.recipe and l.left > 0 and ((ns.char.recipes[l.recipe] or {}).places or {})[1]
    if site and not sites[site] then
      sites[site] = true
      local to = ns.Nearest(site, spot)
      if spot ~= nil or T.Away(to) then go(site, to or false) end
    end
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
  for _, c in ipairs(ns.ToCancel()) do
    T.Add(todo, "cancel", c.auction)
    posts = true
  end
  if posts then go("Auctioneer") end
  for _, seconds in pairs(todo) do total = total + seconds end
  local plan = ns.char.plan or {} -- plan.time: for all of it, from the first full answer
  if T.busy then C_Timer.After(0, ns.Refresh) else last, plan.time = total, plan.time or total end
  return last
end

-- What all of the plan should earn an hour, and the seconds it still takes. No rate once it is done.
function T.PerHour(plan)
  if not plan or plan.spend <= 0 and plan.profit == 0 and not plan.points and not ns.Deliveries.Active() then return nil, 0 end
  local left = T.Left() -- also sets plan.time
  return left > 0 and (plan.time or 0) > 0 and plan.profit * 3600 / plan.time or nil, left
end
