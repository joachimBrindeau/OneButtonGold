-- Goods of vendors nobody has visited yet, at Blizzard's base price.
local _, ns = ...
local P, S = ns.Planner, ns.Sources

-- Who asks something else than the base price, by what ForeverDB recorded: Mister Graphed, Fizzlefuse and Gelvas Grimegate.
local ODD = { Creature263384 = true, Creature248200 = true, Creature14828 = true }
local STOCK = 1 -- how many we count on before we saw the seller, when ForeverDB does not tell how many he has
local SELLERS = 10 -- the sellers a plan may choose from: the route planner can take 40 ms for each way

-- What a vendor asks at most: standing only makes it less. Nil when we know better: seen for gold, for something else, or not there.
local function base(id)
  if ns.db.vendor[id] or ns.db.special[id] or S.VendorBlocked(id) then return end
  return ns.Published.prices and ns.Published.prices[id]
end

-- How many we count on at this seller.
local function stockOf(id, near) return ns.SellerStock(id, near) or STOCK end
-- Whether he is known to have only a few: they are often sold out, and ForeverDB only tells the most he can have.
local function limited(id, near) return (ns.SellerStock(id, near) or math.huge) < math.huge end

-- What the goods we count on bring in a day at most, when the price covers the cost as the planner asks. Nil when it does not.
-- near: their seller, nil to only ask whether they pay.
local function gain(id, cost, near)
  if limited(id, near) then return end
  local sale = S.Price(id)
  if not P.Trusted(sale) then return end
  local income = P.Net(P.Ask(sale))
  return income > cost * P.SLIPPAGE and (income - cost) * math.min(stockOf(id, near), S.SoldPerDay(id) or 0) or nil
end

-- The goods worth a first visit, as a list of IDs: those of the sellers that bring the most for the way there, by the straight line.
-- They are kept in ns.char.unseen, as the plan outlives a reload.
-- kept: for S.Keep, the same table for each look while the game still loads. Nil for a single look. What sells is looked at again
-- each time, and only a scan can add to it, which a new plan follows.
function S.Unvisited(kept)
  local sellers, list, out = {}, {}, {}
  local function wanted(id) return not ns.db.never[ns.VendorKey(id)] and base(id) end -- one never to resell can still be a material
  local here, town = ns.Here(), ns.Nearest("Auctioneer")
  local way = here and table.concat({ here.continent, here.at.x, here.at.y, town and town.at.x or "", town and town.at.y or "" }, ":") or ""
  local sold = S.Keep(kept or {}, way, function() -- where each is sold, on this way: most of the work
    local found = {}
    for id in pairs(ns.db.prices[ns.market]) do
      local cost = wanted(id)
      local near = cost and gain(id, cost) and ns.NearestVendor(id, here)
      if near and not ODD[near.unit] then found[#found + 1] = { id = id, near = near } end
      ns.Pause()
    end
    return found
  end)
  for _, s in ipairs(sold) do
    local id, near, cost = s.id, s.near, wanted(s.id)
    local worth = cost and gain(id, cost, near)
    if worth and S.Sellable(id) then -- last, as the game has to load the item for it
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

-- The price of goods a plan counts on before the first visit, and how many, nil for no limit. No price once we know better.
function S.UnseenPrice(id)
  local price = ns.char.unseen[id] and base(id)
  if not price then return end
  local stock = stockOf(id, ns.NearestVendor(id))
  return price, stock < math.huge and stock or nil
end

-- The price and stock a new plan may count on, as S.VendorPrice, which the plan at work buys by. Limited goods only count
-- when we saw some in the last day: others buy them too, and a few of them at a high price would decide the whole plan.
function S.Supply(id)
  local price, stock = S.VendorPrice(id)
  if not price then return end
  local seen = ns.db.vendor[id]
  if seen and seen.stock and not (seen.stock > 0 and ns.Recent(seen.at, ns.DAY)) then return end
  if not seen and limited(id, ns.NearestVendor(id)) then return end
  return price, stock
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
