-- Reads recipes from the profession window.
local _, ns = ...

-- Visits every recipe of our professions, those we know first.
function ns.Sources.EachRecipe(visit)
  for _, recipes in ipairs({ ns.char.recipes, ns.char.lessons }) do for _, r in pairs(recipes) do visit(r) end end
end
-- Visits every recipe of our professions that we do not know: visit(id, r).
function ns.Sources.EachLesson(visit)
  for id, r in pairs(ns.char.lessons) do if not ns.Sources.Knows(id) then visit(id, r) end end
end

-- What we saved of a recipe, known or not. Nil when we never saw it.
function ns.Sources.Recipe(id) return ns.char.recipes[id] or ns.char.lessons[id] end
-- Where a known recipe must be made, such as an anvil. Nil for anywhere.
function ns.Sources.Places(id) return (ns.char.recipes[id] or {}).places end

-- Seconds until a recipe can be made again: 0 when it is ready, or still has a charge. Then the running time and day flag.
function ns.Sources.Cooldown(id)
  local left, daily, charges = C_TradeSkillUI.GetRecipeCooldown(id)
  left = left or 0
  return (charges or 0) > 0 and 0 or left, left, daily
end

-- When its cooldown ends, nil when it is ready.
local function readyAt(id)
  local left, running, daily = ns.Sources.Cooldown(id)
  return left > 0 and time() + left or nil, running, daily
end

-- Other spells bring the cooldown event too: keep the last known end if the game gives none now.
function ns.Sources.RefreshCooldown(id)
  local r = id and ns.char.recipes[id]
  if r then r.ready = readyAt(id) or r.ready end
end

-- Names of what the game says is not met now. When saving requirements, also keep met places and tools we can track by name.
function ns.Sources.Unmet(id, tools, all)
  local out
  for _, r in ipairs(C_TradeSkillUI.GetRecipeRequirements(id) or {}) do
    if (r.type == Enum.RecipeRequirementType.Totem) == tools and (not r.met or all and (not tools or ns.Bags(r.name) > 0)) then
      out = out or {} table.insert(out, r.name)
    end
  end
  return out
end

-- The tools of a recipe that are not in the bags: { name, id }. id: what a vendor sells, nil when unknown.
function ns.Sources.MissingTools(recipe)
  local out, r = {}, ns.char.recipes[recipe]
  for _, name in ipairs(r and r.tools or {}) do
    if ns.Bags(name) == 0 then out[#out + 1] = { name = name, id = ns.VendorItem(name) } end
  end
  return out
end

-- The skill points one craft should give, nil for none, and the skill at which it gives no more.
-- The game tells only the color: what yellow and green give is an estimate.
local function pointsOf(info)
  local color = Enum.TradeskillRelativeDifficulty
  local points = info.canSkillUp and ({ [color.Optimal] = math.max(1, info.numSkillUps or 1), [color.Medium] = 0.75,
    [color.Easy] = 0.25 })[info.relativeDifficulty] or nil
  local grey = info.maxTrivialLevel or 0
  return points, grey > 0 and grey or nil
end

local function readRecipe(id, prof, info)
  local s = C_TradeSkillUI.GetRecipeSchematic(id, false)
  local enchant = s and s.recipeType == Enum.TradeskillRecipeType.Enchant -- makes no item, only skill
  if not s or not (s.outputItemID or enchant) or not s.reagentSlotSchematics then return end
  local inputs = {}
  for _, slot in ipairs(s.reagentSlotSchematics) do
    if slot.reagentType == Enum.CraftingReagentType.Basic then
      local first = slot.reagents and slot.reagents[1]
      if not first or not first.itemID or (slot.quantityRequired or 0) < 1 then return end
      inputs[#inputs + 1] = { key = ns.Planner.ItemKey(first.itemID), qty = slot.quantityRequired }
    elseif slot.required then
      return
    end
  end
  if #inputs == 0 then return end
  -- A recipe with a cooldown can be made once per plan: never buy materials for more.
  local cooldown = GetSpellBaseCooldown(id) or 0
  local ready, running, daily = readyAt(id)
  local once = (cooldown > 60000 or running > 60 or daily and running > 0) and 1 or nil
  local points, grey = pointsOf(info)
  return { key = ns.RecipeKey(id), points = points, grey = grey, stock = once, recipe = id, prof = prof,
    ready = ready, takes = { inputs }, gives = s.outputItemID and ns.Planner.Balances(s.outputItemID, math.max(1, s.quantityMin or 1)) or nil,
    target = not s.outputItemID and ns.Sources.Target(ns.Sources.Recipe(id) or { recipe = id }) or nil,
    tools = ns.Sources.Unmet(id, true, true), places = ns.Sources.Unmet(id, false, true) }
end

local whenRead -- what follows once a profession was read: whenRead(prof, learned, recolored), the last two when that changed since it was saved
function ns.Sources.WhenRead(fn) whenRead = fn end

-- Over several frames: a profession can have 600 recipes, and the game sends its list again during crafting.
-- Nothing is kept until all are read, and nothing at all when the player closed or switched the profession meanwhile.
local function readRecipes()
  local prof = ns.Sources.OpenProfession()
  if not prof then return end
  local found, unlearned, lessons, any = {}, {}, ns.char.lessons, 0
  for _, id in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
    ns.Pause()
    if ns.Sources.OpenProfession() ~= prof then return end
    local info = C_TradeSkillUI.GetRecipeInfo(id)
    -- One that cannot be planned for gold can still be learned: it has no takes.
    if info and info.learned then found[id], any = readRecipe(id, prof, info) or false, any + 1
    elseif info then unlearned[id] = readRecipe(id, prof, info) or { key = ns.RecipeKey(id), recipe = id, prof = prof } end
  end
  if any == 0 and not next(unlearned) then return end -- the list is not loaded yet
  local learned, recolored = false, false
  for id, r in pairs(any > 0 and found or {}) do
    local before = ns.char.recipes[id]
    learned = learned or r and not before or false
    recolored = recolored or r and before and r.points ~= before.points or false
  end
  ns.Sources.MarkRead(prof) -- even without a usable recipe, or we would ask for ever
  if any > 0 then -- else what we know is not loaded yet
    ns.char.known[prof] = any
    -- Only what is listed changes: a list that belongs to another profession must never erase this one.
    for id, r in pairs(unlearned) do
      local before = lessons[id]
      if before then r.items, r.itemsLocale = before.items, before.itemsLocale end
      ns.char.recipes[id], lessons[id] = nil, r
    end
    for id, r in pairs(found) do ns.char.recipes[id], lessons[id] = r or nil, nil end
  end
  whenRead(prof, learned, recolored)
  ns.Refresh()
end
local reading, changed -- changed: the list came again meanwhile, so read it once more
-- On the next frame: while the player switches professions, the name and the list can be of different ones.
local function readSoon()
  if reading then changed = true return end
  reading = true
  C_Timer.After(0, function()
    changed = nil
    ns.Sliced("recipes", readRecipes, function(ok, why)
      reading = nil
      if changed then readSoon() end
      if not ok then error(why) end
    end)
  end)
end

-- Keep what we already know of a newly learned recipe until its profession is opened again.
function ns.Sources.RecordLearned(id)
  local r = ns.char.lessons[id]
  if not r then return end
  ns.char.known[r.prof] = (ns.char.known[r.prof] or 0) + 1
  ns.char.recipes[id], ns.char.lessons[id], r.items, r.itemsLocale = r.takes and r or nil, nil, nil, nil
  return r
end

-- Before each plan: what the game says we know. The player can turn the addon off for a character, and what he learns
-- meanwhile sends us no event.
function ns.Sources.CatchUp()
  for id in pairs(ns.char.lessons) do if C_SpellBook.IsSpellKnown(id) then ns.Sources.RecordLearned(id) end end
end

-- Without a tool that no vendor sells, materials would wait in the bags for ever.
local told = {}
local function hasTools(recipe)
  for _, tool in ipairs(ns.Sources.MissingTools(recipe)) do
    if not tool.id or ns.Sources.VendorBlocked(tool.id) then
      if not ns.Sources.loading and not told[tool.name] then
        told[tool.name] = true
        ns.Log("skipped", { name = tool.name, why = "No vendor known" })
      end
      return false
    end
  end
  return true
end

-- Seconds one craft takes. Nil when the game does not tell.
function ns.Sources.CastTime(recipe)
  local info = C_Spell.GetSpellInfo(recipe)
  return info and info.castTime / 1000
end

-- The recipes of a known time that are not on cooldown, or materials would wait too: { [item] = { recipe, ... } }, then those that make no item.
function ns.Sources.Recipes()
  local out, enchants = {}, {}
  for id, r in pairs(ns.char.recipes) do
    if (r.ready or 0) <= time() and ns.Sources.CastTime(id) and hasTools(id) then
      local made = ns.Planner.Product(r)
      if made then out[made] = out[made] or {} end
      table.insert(made and out[made] or enchants, r)
    end
  end
  return out, enchants
end

-- The name of a recipe, also while the game has not loaded its spell.
function ns.Sources.RecipeName(id)
  local r = ns.Sources.Recipe(id)
  return C_Spell.GetSpellName(id) or r and r.gives and ns.Name(ns.Planner.Product(r)) or "Recipe " .. id
end

-- True right after learning it too, before its profession is opened again.
function ns.Sources.Knows(id) return ns.char.recipes[id] ~= nil or C_SpellBook.IsSpellKnown(id) end

-- This file loads before the window modules, so these run before the window docks.
ns.On("TRADE_SKILL_LIST_UPDATE", readSoon)
