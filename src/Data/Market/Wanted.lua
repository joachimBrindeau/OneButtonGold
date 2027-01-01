-- Lists the items whose price a plan can need.
local _, ns = ...

-- Gear needs its item level. Return 0 for other goods, nil while gear still loads.
local function keyLevel(id)
  local class = select(6, C_Item.GetItemInfoInstant(id))
  local gear = class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor
  if gear then return C_Item.GetDetailedItemLevelInfo(id), true end
  return 0, false
end

-- Ready items with our own listings come first. Other gear comes last so its item levels have time to load.
-- The second result lists those that cannot be sold. lines: those of the plan, whose goods count too. more: other items, by ID.
function ns.Sources.Wanted(lines, more)
  local found, first, out, gear, bound = {}, {}, {}, {}, {}
  local function want(id)
    if not id or found[id] then return end
    found[id] = true
    if ns.Sources.Bound(id) then bound[#bound + 1] = id return end
    local level, equipment = keyLevel(id)
    if not level then C_Item.RequestLoadItemDataByID(id) end
    local list = level and ns.Listed(id) > 0 and first or equipment and gear or out
    list[#list + 1] = id
  end
  ns.Sources.EachRecipe(function(r)
    want(ns.Planner.Product(r))
    for _, input in ipairs(r.takes and r.takes[1] or {}) do want(ns.Planner.ItemOf(input.key)) end
  end)
  local function wantBalance(balance)
    local kind, id = ns.Sources.CostOf(balance.key)
    if kind == "i" then want(id) end
  end
  ns.Exchanges.Each(function(r)
    for _, alt in ipairs(r.takes or {}) do
      for _, balance in ipairs(alt) do wantBalance(balance) end
    end
    if not r.bound then
      for _, balance in ipairs(r.gives or {}) do wantBalance(balance) end
    end
  end)
  local ranks, caps = ns.Sources.ProfessionRanks()
  for id, r in pairs(ns.char.lessons) do
    if caps[r.prof] and not ns.Sources.Knows(id) then
      local reachable = { [r.prof] = caps[r.prof] }
      for _, item in ipairs(ns.Sources.RecipeItems(id, r)) do
        local _, fits = ns.Sources.SkillFor(item, reachable, ns.ItemAsks(id, item).skill)
        if fits ~= false then want(item) end -- also while its tooltip loads: the next scan may be a day away
      end
    end
  end
  ns.Sources.EachRankBook(ranks, caps, want)
  for id in pairs(ns.db.vendor) do want(id) end
  for id in pairs(ns.Sources.BagItems()) do want(id) end
  for _, p in pairs(ns.char.posted) do want(p.id) end
  for _, l in ipairs(lines) do want(l.output) end
  for id in pairs(more or {}) do want(id) end
  tAppendAll(first, out)
  tAppendAll(first, gear)
  return first, bound
end

-- The Auction House lists gear by item level. The second result is true while that still loads.
function ns.Sources.ItemKey(id)
  local level = keyLevel(id)
  return C_AuctionHouse.MakeItemKey(id, level or 0), not level
end
