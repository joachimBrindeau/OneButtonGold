-- What vendors sell and ask, as we last saw it.
local _, ns = ...

ns.Sources.offers = {} -- gold prices of the in-stock items in the window that is open

-- Why no vendor sells it to us: he refused, or had none left the last time we looked. Nil when one may.
-- The game tells only while his window is open.
function ns.Sources.VendorBlocked(id)
  local level = ns.char.refused[id]
  if level then return level > 0 and "Needs level " .. level or "Vendor refused" end
  return (ns.db.vendor[id] or {}).stock == 0 and "Sold out" or nil
end

function ns.Sources.VendorPrice(id)
  local seen = ns.db.vendor[id]
  if ns.Sources.VendorBlocked(id) then return end
  if seen then return seen.price, seen.stock end
end

-- What any vendor pays for one. 0 for nothing, or while the item loads.
function ns.Sources.VendorPays(id) return select(11, C_Item.GetItemInfo(id)) or 0 end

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
