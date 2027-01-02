-- Prices exchanges using the facts we have today.
local _, ns = ...
local X, P = ns.Exchanges, ns.Planner

function X.Open(r, earnStanding)
  local l = r.limits or {}
  for _, gate in ipairs({ "min", "max" }) do
    local limit = l[gate]
    if limit then
      local key = P.StandingKey(limit[1])
      local held = ns.Sources.Have(key)
      if held == nil or limit[2] == nil then return false, "Unknown standing for " .. ns.Sources.BalanceName(key) end
      if gate == "min" and held < limit[2] and not earnStanding or gate == "max" and held >= limit[2] then
        return false, "Standing requirement for " .. ns.Sources.BalanceName(key)
      end
    end
  end
  local level = ns.Sources.LacksLevel(l.level)
  if level then return false, "Needs " .. level:lower() end
  if (l.skill or 0) > 0 and l.skill > (ns.Sources.ProfessionRanks()[ns.Sources.ProfessionName(l.prof) or ""] or 0) then
    return false, "Needs more profession skill"
  end
  if l.event and not ns.EventRuns(l.event) then return false, ns.NO_EVENT end
  if ns.Sources.MissingQuest(l) then return false, "Earlier quest required" end
  return true
end

function X.Left(r)
  local l = r.limits or {}
  if l.once or l.daily or l.weekly then return C_QuestLog.IsQuestFlaggedCompleted(r.by.quest) and 0 or 1 end
  return math.huge
end

function X.Room(key)
  local kind, id = ns.Sources.CostOf(key)
  if kind ~= "c" then return math.huge end
  local info = C_CurrencyInfo.GetCurrencyInfo(id)
  if not info or not info.maxQuantity then return 0, "Unknown cap for " .. ns.Sources.BalanceName(key) end
  if info.maxQuantity == 0 then return math.huge end
  local used = info.quantity
  if info.useTotalEarnedForMaxQty then used = info.totalEarned end
  if used == nil then return 0, "Unknown cap for " .. ns.Sources.BalanceName(key) end
  return math.max(0, info.maxQuantity - used), nil, info.useTotalEarnedForMaxQty
end

-- The seconds of one run, then those of the trip that all runs share, and the name of its place. Nil without a known place.
function X.Seconds(r, place)
  if r.by.use then return ns.Time.Pace("vendor"), 0 end
  place = place or r.place and ns.Nearest(r.place)
  if place then return ns.Time.Pace(r.by.vendor and "vendor" or "delivery"), ns.Time.Detour(place) end
end

function X.Quote(wage, owned, profile)
  local cache = {}
  local have = P.Memo(function(key)
    local id = owned and P.ItemOf(key)
    if id then return owned(id) end
    return ns.Sources.Have(key)
  end)
  local env = { giving = X.Giving, open = X.Open, left = X.Left, room = X.Room,
    exchangeTime = X.Seconds, wage = wage, profile = profile, depth = P.MAX_DEPTH, pause = ns.Pause }
  return function(targets, available, replacing)
    local missing = X.Missing()
    if missing then return nil, "Needs " .. missing end
    if not X.Ready() then return nil, "Exchange facts are loading" end
    if not env.recipes then
      local S = ns.Sources
      env.vendor, env.price, env.seconds = S.VendorPrice, S.Price, S.CastTime
      env.recipes, env.skip = S.Recipes(), ns.db.never
      env.missingTools, env.name = S.MissingTools, S.BalanceName
    end
    available = available or have
    local keys = {}
    for i, t in ipairs(targets) do keys[i] = t.key .. ":" .. t.qty .. ":" .. (t.held or 0) .. (t.buy and "b" or "") end
    local key = (replacing and "replace:" or "") .. table.concat(keys, ",")
    local saved = cache[key]
    if saved then
      local same = true
      for k, n in pairs(saved.balances) do
        if (available(k) or false) ~= n then same = false break end
      end
      if same then return saved.chain, saved.why end
    end
    local read, balances = P.Memo(available)
    local terms = { have = read }
    if replacing then
      -- Price a replacement as if we had spent the currency and bought the ingredients, not used our stock twice.
      terms.have = function(k)
        local n = read(k)
        return n and (P.ItemOf(k) or replacing[k]) and 0 or n
      end
      terms.room = function(k)
        local space, why, total = X.Room(k)
        return space + (not why and not total and replacing[k] and math.min(read(k) or 0, replacing[k]) or 0), why, total
      end
      terms.wage = 0
    end
    local chain, why = P.Earn(targets, setmetatable(terms, { __index = env }))
    cache[key] = { balances = balances, chain = chain, why = why }
    return chain, why
  end, have
end

-- Cash and delivery steps come from the playable way. Value held currency at the cost of replacing the full payment.
function X.Resale(offer, have, earn)
  local way = P.PriceWay(offer, have, earn)
  if not way then return end
  local targets, replacing, held = {}, {}, false
  for _, c in ipairs(offer.costs) do
    if ns.Sources.CostOf(c.key) == "c" then
      local n = have(c.key)
      held = held or n > 0
      replacing[c.key] = c.qty
      targets[#targets + 1] = { key = c.key, qty = c.qty }
    end
  end
  if not held then return way end
  P.SortBy(targets, "key")
  local chain = earn(targets, ns.Sources.Have, replacing)
  if not chain then return end
  local priced = CopyTable(way, true)
  priced.replacement = math.max(0, offer.cost + chain.gold - way.cost)
  return priced
end

-- Prices all that quests take at once, with the seconds to hand them in, to buy what they need and to earn the rest.
function X.JobWay(takes, quests, have, earn)
  local T = ns.Time
  local way = P.PriceWay({ cost = 0, buy = true, costs = takes, seconds = quests * T.Pace("delivery") }, have, earn)
  return way, way and way.seconds + #(way.earns or {}) * (T.Pace("ah") + T.Pace("collect"))
end

-- The quests that bring more coins than what they take costs today, for P.Round. Only those we can start with an item or are on.
function X.Jobs(earn, have)
  local out = {}
  X.Each(function(r)
    ns.Pause()
    local quest, coins = r.by.quest, ns.Sources.SplitCosts(r.gives)
    if not quest or (coins or 0) <= 0 or not r.takes or not (r.by.starter or C_QuestLog.IsOnQuest(quest)) or X.Left(r) < 1 or not X.Open(r) then return end
    local place = r.place and ns.Nearest(r.place)
    -- Not in a zone above our level, where the game tells its levels.
    if not place or place.map and ns.Sources.LacksLevel((C_Map.GetMapLevels(place.map))) then return end
    local way, seconds = X.JobWay(r.takes[1], 1, have, earn)
    if not way then return end
    local gain = coins - way.cost
    for _, c in ipairs(r.takes[1]) do -- what we hold could be sold instead
      local id = P.ItemOf(c.key)
      local sale = id and ns.Sources.Price(id)
      if sale then gain = gain - P.Net(P.Ask(sale)) * math.min(c.qty, have(c.key) or 0) end
    end
    if gain > 0 then out[#out + 1] = { id = r.id, place = place, gain = gain, cost = P.WayGold(way), seconds = seconds, takes = r.takes[1] } end
  end)
  return P.SortBy(out, "id")
end
