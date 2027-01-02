-- Reads the merchant in front of us and remembers his offers.
local _, ns = ...
local M = ns.Merchant

-- Goods shown in red, such as those for a higher level, count too: only trying tells whether the game refuses them.
-- Give a callback for gold offers, special offers, or both.
-- Returns whether all his goods are loaded, whichever kind is asked for, and whether the list is also unfiltered:
-- only then it tells what he does not sell.
function M.EachOffer(gold, special)
  local count = GetMerchantNumItems()
  local loaded = count > 0
  for i = 1, count do
    local id, info = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
    if not id or not info or not info.price or not info.stackCount or info.stackCount <= 0 then
      loaded = false
    else
      local offer = info.hasExtendedCost and special or not info.hasExtendedCost and info.price > 0 and gold
      if offer then
        offer(i, id, info.price / info.stackCount, (info.numAvailable or -1) >= 0 and info.numAvailable or nil, info.isPurchasable == false)
      end
    end
  end
  return loaded, loaded and GetMerchantFilter() == LE_LOOT_FILTER_ALL
end

-- What a stack costs besides gold: { key, qty } each, "c" and a currency or "i" and an item. Nil while the game still loads it.
function M.OfferCosts(slot)
  local out, count = {}, GetMerchantItemCostInfo(slot)
  for i = 1, MAX_ITEM_COST do
    local _, qty, link, currency = GetMerchantItemCostItem(slot, i)
    if (qty or 0) > 0 then
      local id = link and (currency and C_CurrencyInfo.GetCurrencyIDFromLink(link) or C_Item.GetItemInfoInstant(link))
      if not id or id == 0 then return end
      out[#out + 1] = { key = (currency and "c" or "i") .. id, qty = qty }
    end
  end
  return out[1] and #out == count and out or nil
end

-- True when a has a price for a lesson that b does not. Other goods cost the same at the counter as away from it.
local function differ(a, b)
  for id, unit in pairs(a) do if b[id] ~= unit and ns.Sources.MayTeachUs(id) then return true end end
  return false
end

-- Returns whether all his goods are loaded, and whether he told anything new that recipes worth learning depend on.
function M.ScanOffers()
  local who, offered, available, special = UnitName("npc"), {}, {}, {}
  local changed = false
  local loaded, complete = M.EachOffer(function(_, id, unit, stock)
    local seen = ns.db.vendor[id]
    if (seen and seen.stock ~= 0 and seen.price or false) ~= (stock ~= 0 and unit) then changed = true end
    offered[id], ns.db.vendor[id] = true, { price = unit, stock = stock, who = who, at = time() }
    if stock ~= 0 then available[id] = unit end
  end, function(slot, id, unit, stock)
    -- Kept apart from ns.db.vendor, so no plan for gold takes it for a price.
    special[id] = true
    if ns.Sources.SeenSpecial(id, who, unit, M.OfferCosts(slot), stock) then changed = true end
  end)
  -- What we came for and he does not sell for gold is gone, or every plan would lead back to him.
  for id, price in pairs(complete and ns.Sources.Expected() or {}) do
    if not offered[id] then changed, ns.db.vendor[id] = true, { price = price, stock = 0, gone = true, who = who, at = time() } end
  end
  if complete then
    for id in pairs(offered) do
      if not special[id] and ns.Sources.ForgetSpecial(id, who) then changed = true end
    end
    if ns.Sources.AbsentSpecial(who, special) then changed = true end
    for id, v in pairs(ns.db.vendor) do
      if v.who == who and not offered[id] and ns.Sources.Gone(v) then changed = true end
    end
  end
  changed = changed or differ(ns.Sources.offers, available) or differ(available, ns.Sources.offers)
  ns.Sources.offers = available
  return loaded, changed
end

function M.ClearOffers()
  local changed = differ(ns.Sources.offers, {})
  ns.Sources.offers = {}
  return changed
end
