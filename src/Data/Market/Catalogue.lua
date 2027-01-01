-- Goods of vendors nobody has visited yet, at Blizzard's base price.
local _, ns = ...
local P, S = ns.Planner, ns.Sources

-- Who asks something else than the base price, by what ForeverDB recorded: Mister Graphed, Fizzlefuse and Gelvas Grimegate.
local ODD = { Creature263384 = true, Creature248200 = true, Creature14828 = true }
local STOCK = 1 -- how many we count on before we saw the seller: neither Blizzard nor QuestieDB tells who has only a few
local SELLERS = 10 -- the sellers a plan may choose from: the route planner can take 40 ms for each way

-- What a vendor asks at most: standing only makes it less. Nil when we know better: seen for gold, for something else, or not there.
local function base(id)
  if ns.db.vendor[id] or ns.db.special[id] or S.VendorBlocked(id) then return end
  return ns.Published.prices and ns.Published.prices[id]
end

-- What the goods we count on bring at most, when the price covers the cost as the planner asks. Nil when it does not.
local function gain(id, cost)
  local sale = S.Price(id)
  if not sale or sale.now <= 0 or sale.days < P.MIN_DAYS then return end
  local income = P.Net(P.Ask(sale))
  return income > cost * P.SLIPPAGE and (income - cost) * math.min(STOCK, S.SoldPerDay(id) or 0) or nil
end

-- The goods worth a first visit, as a list of IDs: those of the sellers that bring the most for the way there, by the straight line.
-- They are kept in ns.char.unseen, as the plan outlives a reload.
function S.Unvisited()
  local sellers, list, out = {}, {}, {}
  local here, town = ns.Here(), ns.Nearest("Auctioneer")
  for id in pairs(ns.db.prices[ns.market]) do
    local cost = not ns.db.never[ns.VendorKey(id)] and base(id) -- one never to resell can still be a material
    local worth = cost and gain(id, cost)
    local near = worth and ns.NearestVendor(id)
    if near and not ODD[near.unit] and S.Sellable(id) then -- last, as the game has to load the item for it
      local seller = sellers[near.unit or near.name]
      if not seller then
        seller = { worth = 0, goods = {}, seconds = ns.Time.Rough(here, near) + ns.Time.Rough(near, town) }
        sellers[near.unit or near.name], list[#list + 1] = seller, seller
      end
      seller.worth = seller.worth + worth
      table.insert(seller.goods, id)
    end
    ns.Pause()
  end
  table.sort(list, function(a, b) return a.worth / (a.seconds + P.TRIPS) > b.worth / (b.seconds + P.TRIPS) end)
  for i = 1, math.min(SELLERS, #list) do
    for _, id in ipairs(list[i].goods) do
      out[#out + 1], ns.char.unseen[id] = id, true
    end
  end
  return out
end

-- The price of goods a plan counts on before the first visit, and how many. Nil once we know better.
function S.UnseenPrice(id)
  local price = ns.char.unseen[id] and base(id)
  if price then return price, STOCK end
end

-- What we came to this seller for, while his window is open: { [item] = price }.
function S.Expected()
  local out = {}
  for id in pairs(ns.char.unseen) do
    local price = base(id)
    if price and ns.AtStopNPC(ns.NearestVendor(id)) then out[id] = price end
  end
  return out
end
