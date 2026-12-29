-- Reads the merchant in front of us and remembers his offers.
local _, ns = ...
local M = ns.Merchant

-- Goods shown in red, such as those for a higher level, count too: only trying tells whether the game refuses them.
-- special: only what costs more than gold, instead of only what does not.
function M.EachOffer(fn, special)
  local loaded = GetMerchantNumItems() > 0
  for i = 1, GetMerchantNumItems() do
    local id, info = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
    if not id or not info then
      loaded = false
    elseif special and info.hasExtendedCost or not (special or info.hasExtendedCost) and info.price > 0 then
      fn(i, id, info.price / info.stackCount, (info.numAvailable or -1) >= 0 and info.numAvailable or nil, info.isPurchasable == false)
    end
  end
  return loaded
end

-- What a stack costs besides gold: { key, qty } each, "c" and a currency or "i" and an item. Nil while the game still loads it.
function M.OfferCosts(slot)
  local out = {}
  for i = 1, MAX_ITEM_COST do
    local _, qty, link, currency = GetMerchantItemCostItem(slot, i)
    if (qty or 0) > 0 then
      local id = link and (currency and C_CurrencyInfo.GetCurrencyIDFromLink(link) or tonumber(link:match("item:(%d+)"))) or 0
      if id == 0 then return end
      out[#out + 1] = { key = (currency and "c" or "i") .. id, qty = qty }
    end
  end
  return out[1] and out
end

-- What he sells for more than gold. Apart from ns.db.vendor, so no plan for gold takes it for a price.
local function scanSpecial(who)
  local offered, changed = {}, false
  M.EachOffer(function(slot, id, unit, stock)
    offered[id] = true
    local old = ns.db.special[id]
    local costs = M.OfferCosts(slot) or old and old.who == who and old.costs or nil
    if not old or old.price ~= unit or old.stock ~= stock or old.who ~= who or #(old.costs or {}) ~= #(costs or {}) then
      changed = true
    else
      for i, c in ipairs(costs or {}) do
        if c.key ~= old.costs[i].key or c.qty ~= old.costs[i].qty then changed = true break end
      end
    end
    ns.db.special[id] = { price = unit, costs = costs, stock = stock, who = who }
  end, true)
  return offered, changed
end

-- True when a has a price that b does not.
local function differ(a, b) for id, unit in pairs(a) do if b[id] ~= unit then return true end end return false end

function M.ScanOffers()
  local who, offered, available = UnitName("npc"), {}, {}
  local changed = false
  local loaded = M.EachOffer(function(_, id, unit, stock)
    local seen = ns.db.vendor[id]
    if stock == 0 and seen and seen.stock ~= 0 then changed = true end
    offered[id], ns.db.vendor[id] = true, { price = unit, stock = stock, who = who }
    if stock ~= 0 then available[id] = unit end
  end)
  -- Treat a missing listing like empty stock, not removal. An empty list, or one the player filters, tells nothing.
  local all = loaded and GetMerchantFilter() == LE_LOOT_FILTER_ALL
  local special, specialChanged = scanSpecial(who)
  for seen, listed in pairs(all and { [ns.db.vendor] = offered, [ns.db.special] = special } or {}) do
    for id, v in pairs(seen) do if v.who == who and not listed[id] and v.stock ~= 0 then v.stock, changed = 0, true end end
  end
  changed = changed or differ(ns.Sources.offers, available) or differ(available, ns.Sources.offers)
  ns.Sources.offers = available
  return loaded, changed or specialChanged
end

function M.ClearOffers()
  local changed = next(ns.Sources.offers) ~= nil
  ns.Sources.offers = {}
  return changed
end
