-- Shares balances, such as currencies and standing, between the resale of a plan and the recipes worth learning.
local _, ns = ...
local P, C = ns.Planner, ns.Core

local function paysBalance(o) return not o.learn.farm and o.offer and o.offer.costs end

local function selectedLessons(opps, options, terms, budget)
  local selected = {}
  for _, o in ipairs(options) do
    if paysBalance(o) then
      for _, l in ipairs(P.Learn(opps, options, terms, budget)) do if not l.farm then selected[l] = true end end
      break
    end
  end
  return selected
end

local function allocate(options, selected, earn, have, resale, benefit, claims)
  local choices, quoted, seen = {}, {}, {}
  if resale then
    choices[1] = { id = resale.output or P.Product(resale), way = resale.offer, priced = resale.exchange, benefit = benefit, resale = resale }
  end
  for _, o in ipairs(options) do
    if selected[o.learn] and paysBalance(o) then
      choices[#choices + 1] = { id = o.learn.recipe, way = o.offer, priced = o.learn, benefit = o.learn.worth, lesson = o }
    end
  end
  local function payment(way, choice)
    -- A resale fetches its payment through its delivery chain. A lesson pays from the bags.
    return choice.resale and have or ns.PaymentView(way, have, claims)
  end
  local held, contested = {}, false
  for _, c in ipairs(choices) do
    if c.benefit > 0 and c.priced then
      for key, qty in pairs(P.Claims(c.priced, payment(c.way, c))) do
        if qty > 0 then
          if held[key] and held[key] ~= c then contested = true end
          held[key] = c
        end
      end
    end
  end
  local function quote(c, left)
    local way
    if c.resale and c.way.exchange then way = ns.Exchanges.Resale(c.way, left, earn)
    else way = P.PriceWay(c.way, left, earn) end
    if way and c.lesson and c.lesson.travel then
      way = CopyTable(way, true)
      way.seconds = way.seconds + c.lesson.travel
    end
    local option = c.resale or c.lesson
    quoted[option], seen[option] = way, true
    if way and c.resale then
      quoted[option] = CopyTable(way, true)
      quoted[option].claimed = P.Claims(way, left)
    end
    return way
  end
  local used = P.ShareBalances(choices, { have = have, payment = payment }, quote)
  local lessons = {}
  for _, o in ipairs(options) do
    if paysBalance(o) and not seen[o] then
      local c = { way = o.offer, lesson = o }
      quote(c, P.BalancesLeft(payment(c.way, c), used))
    end
    if not seen[o] then lessons[#lessons + 1] = o
    elseif quoted[o] then
      local copy = setmetatable(CopyTable(o, true), getmetatable(o))
      copy.learn = quoted[o]
      lessons[#lessons + 1] = copy
    end
  end
  return quoted[resale], lessons, contested
end

function C.ShareLessons(opps, options, terms, budget, earn, have, claims)
  local _, lessons = allocate(options, selectedLessons(opps, options, terms, budget), earn, have, nil, nil, claims)
  return lessons
end

local function resaleIn(plan)
  for _, line in ipairs(plan.lines) do if line.exchange then return line end end
end

-- Prices the resale again with what the recipes leave for it, and plans again when that changes its terms.
-- Returns the plan, its terms, the products at those prices, and the recipes priced with what the resale leaves.
function C.ShareWithResale(plan, terms, opps, options, env, budget, earn, balance)
  local selected, resale = selectedLessons(opps, options, terms, budget), resaleIn(plan)
  local market, lessons, rerun = {}, {}, false
  if resale then
    -- Alternatives share the same lesson commitments, never one another's resale costs.
    for _, o in ipairs(opps) do
      if o.exchange then
        local _, _, unit, proven = env.sales(P.Product(o))
        local sale = env.price(P.Product(o))
        local benefit = sale and P.Net(P.Ask(sale, unit, proven)) - o.offer.cost - (o.exchange.replacement or 0)
          - (o.exchange.seconds or 0) * terms.wage or 0
        local way, list, contested = allocate(options, selected, earn, balance, o, benefit)
        if not contested and not way then way = o.exchange end
        if way then
          market[#market + 1] = setmetatable({ exchange = way }, { __index = o })
          lessons[o.key] = list
        end
        if o.key == resale.key then
          rerun = contested or not way or way.cost ~= o.exchange.cost or way.seconds ~= o.exchange.seconds
            or way.replacement ~= o.exchange.replacement
            or P.WayGold(way) ~= P.WayGold(o.exchange)
          if not rerun then P.Requote(resale, way) end
        end
      else market[#market + 1] = o end
    end
    if rerun then plan, terms = P.Plan(market, env, budget) resale = resaleIn(plan) end
    opps = market
  end
  local priced
  if resale then priced = lessons[resale.key]
  else priced = select(2, allocate(options, selected, earn, balance)) end
  return plan, terms, opps, priced
end
