-- What we know about the world: prices, own sales, recipes and vendor goods.
local _, ns = ...
local P = ns.Planner
local CALLER = "NextGold"
local S = {}
ns.Sources = S

function S.Price(id)
  local api = Auctionator.API.v1
  local now, age = api.GetAuctionPriceByItemID(CALLER, id), api.GetAuctionAgeByItemID(CALLER, id)
  if not now or not age or age > 1 then return end -- not seen lately: that price means nothing
  local lows, listed = {}, nil
  -- Internal to Auctionator, not its public API, so it can change. An item with an age always has a history.
  local read = pcall(function()
    local history = Auctionator.Database:GetPriceHistory(tostring(id))
    for i, day in ipairs(history) do lows[i] = day.minSeen + 0 end
    listed = history[1].available or 0
  end)
  if not read then S.changed = true return end
  local low, median = P.History(lows)
  return { now = now, low = low, median = median, days = #lows, listed = listed, single = ns.db.single[id] }
end

function S.VendorPrice(id)
  local seen = ns.db.vendor[id]
  if seen and seen.stock == 0 then return end -- sold out
  if seen then return seen.price, seen.stock end
  return Auctionator.API.v1.GetVendorPriceByItemID(CALLER, id)
end

local HALF_LIFE = 14 * 24 * 3600 -- old sales say less about today

-- What we sold, what expired, the average price before the cut and how many sales it comes from.
-- By name: the mail of a sale does not tell the item ID.
function S.Sales(name)
  local s = ns.db.sales[name]
  if not s then return 0, 0, nil, 0 end
  s.at = s.at or time() -- saved before sales faded
  local fade = 0.5 ^ ((time() - s.at) / HALF_LIFE)
  return s.sold * fade, s.expired * fade, s.unit, (s.priced or 0) * fade
end

function S.AddSales(name, sold, expired, unit)
  local s, e, average, priced = S.Sales(name)
  if unit then average, priced = ((average or 0) * priced + unit * sold) / (priced + sold), priced + sold end
  ns.db.sales[name] = { sold = s + sold, expired = e + expired, unit = average, priced = priced, at = time() }
end

-- Bind on pickup goods cannot be sold. Items the game has not loaded yet are requested, and S.loading tells to try again.
function S.Sellable(id)
  local bind = select(14, C_Item.GetItemInfo(id))
  if bind == nil then C_Item.RequestLoadItemDataByID(id) S.loading = true return false end
  return bind ~= 1 and bind ~= 4
end

function S.ScanAge()
  local t = AUCTIONATOR_SAVEDVARS.TimeOfLastBrowseScan
  return t and time() - t
end

function S.OpenProfession()
  local T = C_TradeSkillUI
  if not T.IsTradeSkillReady() or T.IsTradeSkillLinked() or T.IsTradeSkillGuild() then return end
  if T.IsNPCCrafting and T.IsNPCCrafting() then return end
  local info = T.GetBaseProfessionInfo()
  return info and info.professionName
end

-- The spells of all crafting professions. Gathering ones are left out: they make nothing to sell.
local MINING, SMELTING = 2575, 2656
local CRAFTS = { 2259, 2018, 7411, 4036, 2108, 3908, 2550, 3273, MINING }

-- The spell that opens a profession has its name, except that Mining opens with Smelting.
function S.OpeningSpell(prof)
  return prof == C_Spell.GetSpellName(MINING) and C_Spell.GetSpellName(SMELTING) or prof
end

-- The crafting professions of this character. read: was open once, so its recipes are known.
function S.Professions()
  local has, out, read = {}, {}, ns.char.read
  for i = 1, select("#", GetProfessions()) do
    local index = select(i, GetProfessions()) -- nil for an empty slot
    if index then has[GetProfessionInfo(index) or ""] = true end
  end
  for _, spell in ipairs(CRAFTS) do
    local prof = C_Spell.GetSpellName(spell)
    if prof and has[prof] then
      local opens = S.OpeningSpell(prof)
      -- Its window may go by the name of its spell. Nothing works before all are read, so accept both.
      out[#out + 1] = { name = prof, spell = opens, read = read[prof] or read[opens] or false }
    end
  end
  return out
end

function S.UnreadProfession()
  for _, p in ipairs(S.Professions()) do if not p.read then return p.name end end
end

-- Seconds until a recipe can be made again: 0 when it is ready, or still has a charge. Then the seconds its cooldown runs.
function S.Cooldown(id)
  local left, _, charges = C_TradeSkillUI.GetRecipeCooldown(id)
  return (charges or 0) > 0 and 0 or left or 0, left or 0
end

local function readRecipe(id, prof)
  local s = C_TradeSkillUI.GetRecipeSchematic(id, false)
  if not s or not s.outputItemID or not s.reagentSlotSchematics then return end
  local inputs = {}
  for _, slot in ipairs(s.reagentSlotSchematics) do
    if slot.reagentType == Enum.CraftingReagentType.Basic then
      local first = slot.reagents and slot.reagents[1]
      if not first or not first.itemID or (slot.quantityRequired or 0) < 1 then return end
      inputs[#inputs + 1] = { first.itemID, slot.quantityRequired }
    elseif slot.required then
      return
    end
  end
  if #inputs == 0 then return end
  -- A recipe with a cooldown can be made once per plan: never buy materials for more.
  local cooldown = GetSpellBaseCooldown and GetSpellBaseCooldown(id) or 0
  local waiting, running = S.Cooldown(id)
  local once = (cooldown > 60000 or running > 60) and 1 or nil
  return { key = "r" .. id, stock = once, kind = "craft", recipe = id, prof = prof, output = s.outputItemID,
    ready = waiting > 0 and time() + waiting or nil, -- when its cooldown ends
    yield = math.max(1, s.quantityMin or 1), inputs = inputs }
end

local scanning
local function scanRecipes()
  scanning = nil
  local prof = S.OpenProfession()
  if not prof then return end
  ns.char.read[prof] = true -- even without a usable recipe, or we would ask for ever
  local found, unlearned = {}, {}
  for _, id in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
    local info = C_TradeSkillUI.GetRecipeInfo(id)
    if info and info.learned then found[id] = readRecipe(id, prof) elseif info then unlearned[id] = true end
  end
  if next(found) then -- else the list is not loaded yet
    -- Only what is listed changes: a list that belongs to another profession must never erase this one.
    for id in pairs(unlearned) do ns.char.recipes[id] = nil end
    for id, r in pairs(found) do ns.char.recipes[id] = r end
  end
  ns.Refresh()
end

-- The recipes that are not on cooldown: materials for the others would wait in the bags.
function S.Recipes()
  local out = {}
  for id, r in pairs(ns.char.recipes) do if (r.ready or 0) <= time() then out[id] = r end end
  return out
end

-- Everything we could make or resell, for Planner.Plan.
function S.Opportunities()
  local opps = {}
  S.loading = false
  for _, r in pairs(S.Recipes()) do if S.Sellable(r.output) then opps[#opps + 1] = r end end
  for id, v in pairs(ns.db.vendor) do
    if v.stock ~= 0 and S.Sellable(id) then
      opps[#opps + 1] = { key = "v" .. id, kind = "vendor", output = id, yield = 1, stock = v.stock, inputs = { { id, 1 } } }
    end
  end
  return opps
end

-- What a recipe costs to learn and where: "trainer", "vendor" or "ah". Nil when this character cannot get it.
local function lesson(api, id, need)
  if need.source == "trainer" then return (need.trainerFee or 0) > 0 and need.trainerFee or nil, "trainer" end
  local item = need.recipeItem
  local from, why = api.RecipeSources(id)
  if why == "loading" then S.loading = true return end
  for _, v in ipairs(from and from.vendors or {}) do
    if v.usable then
      -- Vendors ask four times what they pay, until we have seen the real price.
      local seen, sells = S.VendorPrice(item), select(11, C_Item.GetItemInfo(item))
      if not seen and not sells then C_Item.RequestLoadItemDataByID(item) S.loading = true return end
      local cost = seen or sells * 4
      if cost > 0 then return cost, "vendor", not seen end
    end
  end
  local ah = S.Price(item)
  return ah and ah.now, "ah"
end

-- True right after learning it too, before its profession is opened again.
function S.Knows(id) return ns.char.recipes[id] ~= nil or C_SpellBook.IsSpellKnown(id) end

-- Recipes this character has the skill for but does not know, from SkillUpForever when it is installed.
-- Like Opportunities(), each with learn = { recipe, item, cost, from, about }. about: the cost is an estimate.
function S.Learnable()
  local out, api = {}, SkillUpForever and SkillUpForever.API
  if not (api and api.Recipes and api.Recipe and api.RecipeRequirement and api.RecipeSources) then return out end
  for i = 1, select("#", GetProfessions()) do
    local index = select(i, GetProfessions())
    local prof, rank, line, _
    if index then prof, _, rank, _, _, _, line = GetProfessionInfo(index) end
    for _, id in ipairs(line and api.Recipes(line) or {}) do
      local r, need = api.Recipe(id), not S.Knows(id) and api.RecipeRequirement(id)
      if r and r.output and #r.reagents > 0 and need and need.skill <= rank and S.Price(r.output.itemID) and S.Sellable(r.output.itemID) then
        local cost, from, about = lesson(api, id, need)
        if cost then
          local inputs = {}
          for n, x in ipairs(r.reagents) do inputs[n] = { x.itemID, x.quantity } end
          out[#out + 1] = { key = "r" .. id, kind = "craft", recipe = id, prof = prof, output = r.output.itemID, yield = math.max(1, r.output.quantity or 1),
            stock = GetSpellBaseCooldown and (GetSpellBaseCooldown(id) or 0) > 60000 and 1 or nil, -- as in readRecipe
            inputs = inputs, learn = { recipe = id, item = need.recipeItem, cost = cost, from = from, about = about } }
        end
      end
    end
  end
  return out
end

-- This file loads before the window modules, so these run before the window docks.
-- On the next frame: while the player switches professions, the name and the list can be of different ones.
ns.On("TRADE_SKILL_LIST_UPDATE", function()
  if not scanning then scanning = true C_Timer.After(0, scanRecipes) end
end)
