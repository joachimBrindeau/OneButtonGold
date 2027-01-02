-- What vendors sell and ask, as we last saw it.
local _, ns = ...

ns.Sources.offers = {} -- gold prices of the in-stock items in the window that is open

-- True when a saved offer had none left, for a day: vendors restock, and the game does not tell when.
-- What he no longer lists (gone) stays so until we see it again, or it would send us back every day.
function ns.Sources.SoldOut(offer)
  if not offer or offer.stock ~= 0 then return false end
  if offer.gone then return true end
  return ns.Recent(offer.at, ns.DAY)
end

-- What we last saw this seller ask. The other sellers keep their own prices and stock.
function ns.Sources.SpecialOffer(item, who)
  local seen = ns.db.special[item]
  if not (seen and who) then return end
  return seen.who == who and seen or seen.others and seen.others[who]
end

function ns.Sources.SeenSpecial(item, who, price, costs, stock)
  if not who or price == nil then return end
  local old = ns.Sources.SpecialOffer(item, who)
  costs = costs or old and old.costs
  local changed = not old or old.price ~= price or old.stock ~= stock
    or costs ~= old.costs and not ns.Sources.SameCosts(costs, old.costs) -- costs that still load are no change
  local db = ns.db.special
  local seen = db[item]
  local others = seen and seen.others
  if seen and seen.who and seen.who ~= who then
    others = others or {}
    seen.others, others[seen.who], others[who] = nil, seen, nil
  end
  db[item] = { who = who, price = price, costs = costs, stock = stock, at = time(), others = others }
  return changed
end

-- This seller now asks only gold. Keep the special offers of other sellers.
function ns.Sources.ForgetSpecial(item, who)
  local db = ns.db.special
  local seen = db[item]
  if not (seen and who) then return end
  local others = seen.others
  if seen.who == who then
    local seller, offer
    if others then seller, offer = next(others) end
    if offer then others[seller], offer.others = nil, others end
    db[item] = offer
    return true
  elseif others and others[who] then
    others[who] = nil
    return true
  end
end

-- He no longer lists it. Returns whether that is new.
function ns.Sources.Gone(offer)
  local changed = offer.stock ~= 0
  offer.stock, offer.gone = 0, true
  return changed
end
function ns.Sources.AbsentSpecial(who, offered)
  local changed
  for item in pairs(ns.db.special) do
    local seen = ns.Sources.SpecialOffer(item, who)
    if seen and not offered[item] and ns.Sources.Gone(seen) then changed = true end
  end
  return changed
end

-- Why no vendor sells it to us: he refused, had none left when we looked today, or only comes for an event. Nil when one may.
-- The game tells only while his window is open.
function ns.Sources.VendorBlocked(id)
  local level = ns.char.refused[id]
  if level then return level > 0 and "Needs level " .. level or "Vendor refused" end
  if ns.Sources.SoldOut(ns.db.vendor[id]) then return "Sold out" end
  return not ns.Sources.offers[id] and ns.EventOver(id) and ns.NO_EVENT or nil -- what the open window sells is there
end

-- How many he had, nil for no limit. One when he was sold out and may have restocked.
function ns.Sources.StockLeft(id)
  local stock = (ns.db.vendor[id] or {}).stock
  return stock and math.max(1, stock)
end

function ns.Sources.VendorPrice(id)
  local seen = ns.db.vendor[id]
  if ns.Sources.VendorBlocked(id) then return end
  if seen then return seen.price, ns.Sources.StockLeft(id) end
  return ns.Sources.UnseenPrice(id)
end

-- What any vendor pays for one, 0 for nothing. Nil while the item loads.
ns.Sources.VendorPays = ns.Fact(function(id) return (select(11, C_Item.GetItemInfo(id))) end)

-- What the merchant in front of us asks for the item of a lesson.
function ns.Sources.LessonPrice(id)
  if ns.at.merchant and not ns.char.refused[id] then return ns.Sources.offers[id] end
end

-- Away from the counter, only an offer we saw ourselves is worth an errand.
function ns.Sources.LessonVendor(id, seller)
  local seen = ns.db.vendor[id]
  local who = seen and seen.who
  if who and (not seller or who == seller) and not (ns.at.merchant and who == UnitName("npc")) then
    local cost = ns.Sources.VendorPrice(id)
    local near = cost and ns.Nearest(who)
    if near then return near, cost end
  end
end

-- Where to get a lesson: its place, who stands there, and what he asks when he told since. The same for the steps, the map and the trainers.
function ns.Sources.WhereToGet(l)
  if l.from == "ah" then return l.place or ns.Nearest("Auctioneer"), "Auction House" end
  if l.stop or l.from ~= "vendor" then return l.place, l.title end
  local near, cost = ns.Sources.LessonVendor(l.item, l.who) -- a bag only knows who sells it
  return near, near and near.name, cost
end
