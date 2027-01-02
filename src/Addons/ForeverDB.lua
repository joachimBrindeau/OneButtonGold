-- Adapts ForeverDB: how often a creature or an object gives an item, and how many of it a vendor has. It is large, so it loads only when it is asked for.
local _, ns = ...

local ADDON = "ForeverDB"
local ENOUGH = 20 -- looted bodies: a chance from fewer tells nothing yet

-- True when it can be asked, which loads it. Tried once: an addon cannot be installed while the game runs.
local tried
local function ready()
  if not (ForeverDBAPI or tried) then tried = true C_AddOns.LoadAddOn(ADDON) end
  return ForeverDBAPI ~= nil and ForeverDBAPI.GetDrops ~= nil
end

-- The known sources of an item: { [key] = { chance, looted, sure } }, keys as in ns.SourceOf. chance: 0 to 1, nil when unknown.
-- looted: the bodies behind it, nil when it comes from a server database. sure: good enough to compare with. Nil without the addon.
function ns.Drops(item)
  if not ready() then return end
  local out = {}
  for _, d in ipairs(ForeverDBAPI.GetDrops(item) or {}) do
    if ns.SourceOf(d.source) then
      out[d.source] = { chance = d.chance, looted = d.looted, sure = d.chance ~= nil and d.chance > 0 and (d.looted or ENOUGH) >= ENOUGH }
    end
  end
  return out
end

-- How many of an item this seller has at most, endless when he has no limit. seller: a place of ns.Vendors. Nil when unknown.
-- Its functions do not tell, so this reads its tables: vend, who sells an item, and vlim, { most, seconds to restock } by seller and item.
function ns.SellerStock(item, seller)
  local who = tonumber((seller and seller.unit or ""):match("^Creature(%d+)$"))
  if not (who and ready() and ForeverDB and ForeverDB.vend and ForeverDB.vlim) then return end
  local limit = (ForeverDB.vlim[who] or {})[item]
  if limit then return limit[1] end
  return tContains(ForeverDB.vend[item] or {}, who) and math.huge or nil
end
