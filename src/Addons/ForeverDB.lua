-- Adapts ForeverDB: how often a creature or an object gives an item. It is large, so it loads only when it is asked for.
local _, ns = ...

local ADDON = "ForeverDB"
local ENOUGH = 20 -- looted bodies: a chance from fewer tells nothing yet

-- True when it can be asked, which loads it. Tried once: an addon cannot be installed while the game runs.
local tried
local function ready()
  if not (ForeverDBAPI or tried) then tried = true C_AddOns.LoadAddOn(ADDON) end
  return ForeverDBAPI ~= nil and ForeverDBAPI.GetDrops ~= nil
end

ns.HasDrops = ready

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
