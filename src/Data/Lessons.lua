-- Finds recipes the character can learn from items.
local _, ns = ...

-- The skill a recipe item asks for, as in "Requires Leatherworking (130)", and whether we have it. Nil when it is not our profession.
local function skillFor(item, ranks)
  local tip = C_TooltipInfo.GetItemByID(item)
  if not tip or not tip.lines or #tip.lines < 2 then ns.Sources.loading = true return end
  for _, line in ipairs(tip.lines) do
    for prof, rank in pairs(ranks) do
      local _, at = (line.leftText or ""):find(prof .. " (", 1, true)
      local need = at and tonumber(line.leftText:match("^%d+", at + 1))
      if need then return need, need <= rank end
    end
  end
end

-- What a recipe item costs and where: "vendor" or "ah". Nil when this character cannot buy it.
local function lesson(item)
  if #ns.Vendors(item) > 0 and not ns.Sources.VendorBlocked(item) then
    -- Vendors ask four times what they pay, until we have seen the real price.
    local seen = ns.Sources.VendorPrice(item)
    local cost = seen or select(11, C_Item.GetItemInfo(item))
    if not cost then ns.Sources.RequestItem(item) return end
    if cost > 0 then return seen or cost * 4, "vendor", not seen end
  end
  local ah = ns.Sources.Price(item)
  return ah and ah.now, "ah"
end

-- Recipes of our professions that this character does not know: listed by the game, their items and vendors by QuestieDB.
-- Like Opportunities(), each with learn = { recipe, item, cost, from, about, skill, prof }. about: the cost is an estimate.
-- skill: what the profession must reach first, nil when it already has.
function ns.Sources.Learnable()
  local out = {}
  if ns.FindRecipeItems(ns.char.lessons) then ns.Sources.loading = true return out end
  local ranks = ns.Sources.ProfessionRanks()
  for id, r in pairs(ns.char.lessons) do
    ns.Pause()
    local best
    for _, item in ipairs(not ns.Sources.Knows(id) and ns.Sources.Price(r.output) and ns.Sources.Sellable(r.output) and r.items or {}) do
      local cost, from, about = lesson(item)
      local skill, enough
      if cost and (not best or cost < best.cost) then skill, enough = skillFor(item, ranks) end
      if skill then
        best = { recipe = id, item = item, cost = cost, from = from, about = about, skill = not enough and skill or nil, prof = r.prof }
      end
    end
    if best then out[#out + 1] = setmetatable({ learn = best }, { __index = r }) end
  end
  return out
end
