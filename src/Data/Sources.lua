-- What we know about the world: prices, own sales, recipes and vendor goods.
local _, ns = ...
local P = ns.Planner
local CALLER = "NextGold"
local S = {}
ns.Sources = S
S.live = {} -- what our checks found since the last scan: { [id] = { price, supply } }, supply within our limit

function S.Price(id)
  local api = Auctionator.API.v1
  local now, age = api.GetAuctionPriceByItemID(CALLER, id), api.GetAuctionAgeByItemID(CALLER, id)
  if not now or not age or age > 1 then return end -- not seen lately: that price means nothing
  local lows = {}
  -- Internal to Auctionator, not its public API, so it can change. An item with an age always has a history.
  local read, listed = pcall(function()
    local history = Auctionator.Database:GetPriceHistory(tostring(id))
    for i, day in ipairs(history) do lows[i] = day.minSeen + 0 end
    return history[1].available or 0
  end)
  if not read then S.changed = true return end
  local live, low, median = S.live[id] or {}, P.History(lows)
  return { now = math.min(now, live.price or now), low = low, median = median, days = #lows, listed = listed, single = ns.db.single[id], supply = live.supply }
end

-- True when the vendor had none left the last time we looked. The game tells only while his window is open.
function S.SoldOut(id) return (ns.db.vendor[id] or {}).stock == 0 end

local function vendorBlocked(id) return S.SoldOut(id) or ns.char.refused[id] end

function S.VendorPrice(id)
  local seen = ns.db.vendor[id]
  if vendorBlocked(id) then return end
  if seen then return seen.price, seen.stock end
  return Auctionator.API.v1.GetVendorPriceByItemID(CALLER, id)
end

local HALF_LIFE = 14 * 24 * 3600 -- old sales say less about today

-- What we sold, what expired, the average price before the cut and how many sales it comes from.
-- By name: the mail of a sale does not tell the item ID.
function S.Sales(name)
  local s = ns.db.sales[ns.market][name]
  if not s then return 0, 0, nil, 0 end
  local fade = 0.5 ^ ((time() - s.at) / HALF_LIFE)
  return s.sold * fade, s.expired * fade, s.unit, (s.priced or 0) * fade
end

function S.AddSales(name, sold, expired, unit)
  local s, e, average, priced = S.Sales(name)
  if unit then average, priced = ((average or 0) * priced + unit * sold) / (priced + sold), priced + sold end
  ns.db.sales[ns.market][name] = { sold = s + sold, expired = e + expired, unit = average, priced = priced, at = time() }
end

local function tsm(source, id) return TSM_API and TSM_API.GetCustomPriceValue(source, "i:" .. id) end

-- The part of what is listed that sells in the whole region, from 0 to 1. Nil without TradeSkillMaster or its app's data.
-- Its API gives whole numbers, so ask for thousandths. It gives none for zero: then the region has a price but no sales.
function S.SaleRate(id)
  local rate = tsm("DBRegionSaleRate * 1000", id) or tsm("DBRegionMarketAvg", id) and 0
  return rate and rate / 1000
end

-- How many sell a day in an Auction House of the region, on average.
function S.SoldPerDay(id) return (tsm("DBRegionSoldPerDay * 1000", id) or 0) / 1000 end

-- Tell planning to retry after requesting missing item data.
local function requestItem(id)
  C_Item.RequestLoadItemDataByID(id)
  S.loading = true
end

-- Bind on pickup goods cannot be sold.
function S.Sellable(id)
  local bind = select(14, C_Item.GetItemInfo(id))
  if bind == nil then requestItem(id) return false end
  return bind ~= 1 and bind ~= 4
end

S.OLD = 86400 -- seconds after which scanned prices are too old to plan with
-- Auctionator keeps one time for all markets, so ns.db.scans has the time of each.
local function lastScan() return math.max(AUCTIONATOR_SAVEDVARS.TimeOfLastBrowseScan or 0, AUCTIONATOR_SAVEDVARS.TimeOfLastReplicateScan or 0) end
function S.Scanned() ns.db.scans[ns.market], S.live = lastScan(), {} end
-- True when the last scan was of another market, or was not finished.
function S.ScannedElsewhere() return ns.db.scans[ns.market] ~= lastScan() end
function S.ScanAge()
  local t = ns.db.scans[ns.market]
  return t and time() - t
end

function S.OpenProfession()
  local T = C_TradeSkillUI
  if not T.IsTradeSkillReady() or T.IsTradeSkillLinked() or T.IsTradeSkillGuild() or T.IsNPCCrafting() then return end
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

local function professionRanks(...)
  local ranks = {}
  for _, index in pairs({ ... }) do -- not ipairs: an empty slot is nil
    local prof, _, rank = GetProfessionInfo(index)
    ranks[prof] = rank
  end
  return ranks
end

-- The crafting professions of this character. read: was open once, so its recipes are known.
function S.Professions()
  local ranks, out, read = professionRanks(GetProfessions()), {}, ns.char.read
  for _, spell in ipairs(CRAFTS) do
    local prof = C_Spell.GetSpellName(spell)
    if prof and ranks[prof] then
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
  left = left or 0
  return (charges or 0) > 0 and 0 or left, left
end

-- When its cooldown ends, nil when it is ready.
function S.ReadyAt(id)
  local left, running = S.Cooldown(id)
  return left > 0 and time() + left or nil, running
end

-- Names of what the game says is not met now, or all. Tools are carried, like Flint and Tinder. Else places, like an anvil.
function S.Unmet(id, tools, all)
  local out
  for _, r in ipairs(C_TradeSkillUI.GetRecipeRequirements(id) or {}) do
    if (all or not r.met) and (r.type == Enum.RecipeRequirementType.Totem) == tools then out = out or {} table.insert(out, r.name) end
  end
  return out
end

-- The tools of a recipe that are not in the bags: { name, id }. id: what a vendor sells, nil when unknown.
function S.MissingTools(recipe)
  local out, r = {}, ns.char.recipes[recipe]
  for _, name in ipairs(r and r.tools or {}) do
    if ns.Bags(name) == 0 then out[#out + 1] = { name = name, id = ns.VendorItem(name) } end
  end
  return out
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
  local ready, running = S.ReadyAt(id)
  local once = (cooldown > 60000 or running > 60) and 1 or nil
  return { key = ns.RecipeKey(id), stock = once, kind = "craft", recipe = id, prof = prof, output = s.outputItemID,
    ready = ready, yield = math.max(1, s.quantityMin or 1), inputs = inputs,
    tools = S.Unmet(id, true), places = S.Unmet(id, false, true) }
end

local scanning
local function scanRecipes()
  scanning = nil
  local prof = S.OpenProfession()
  if not prof then return end
  ns.char.read[prof] = true -- even without a usable recipe, or we would ask for ever
  local found, unlearned, lessons = {}, {}, ns.char.lessons
  for _, id in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
    local info = C_TradeSkillUI.GetRecipeInfo(id)
    if info and info.learned then found[id] = readRecipe(id, prof) elseif info then unlearned[id] = true end
  end
  if next(found) then -- else the list is not loaded yet
    -- Only what is listed changes: a list that belongs to another profession must never erase this one.
    for id in pairs(unlearned) do
      local r, before = readRecipe(id, prof), lessons[id]
      if r and before then r.items = before.items end
      ns.char.recipes[id], lessons[id] = nil, r
    end
    for id, r in pairs(found) do ns.char.recipes[id], lessons[id] = r, nil end
  end
  ns.Refresh()
end

-- Without a tool that no vendor sells, materials would wait in the bags for ever.
local told = {}
local function hasTools(recipe)
  for _, tool in ipairs(S.MissingTools(recipe)) do
    if not tool.id then
      if not S.loading and not told[tool.name] then
        told[tool.name] = true
        ns.Log("skipped", { name = tool.name, why = "No vendor known" })
      end
      return false
    end
  end
  return true
end

-- Seconds one craft takes.
function S.CastTime(recipe)
  local info = C_Spell.GetSpellInfo(recipe)
  return info and info.castTime / 1000 or 0
end

-- The recipes that are not on cooldown, or materials would wait too: { [item] = { recipe, ... } }.
function S.Recipes()
  local out = {}
  for id, r in pairs(ns.char.recipes) do
    if (r.ready or 0) <= time() and hasTools(id) then out[r.output] = out[r.output] or {} table.insert(out[r.output], r) end
  end
  return out
end

-- Everything we could make or resell, for Planner.Plan.
function S.Opportunities()
  local opps = {}
  S.loading = false
  for id, recipes in pairs(S.Recipes()) do
    for _, r in ipairs(S.Sellable(id) and recipes or {}) do opps[#opps + 1] = r end
  end
  for id, v in pairs(ns.db.vendor) do
    if not vendorBlocked(id) and S.Sellable(id) then
      opps[#opps + 1] = { key = "v" .. id, kind = "vendor", output = id, yield = 1, stock = v.stock, inputs = { { id, 1 } } }
    end
  end
  return opps
end

-- The skill a recipe item asks for, as in "Requires Leatherworking (130)", and whether we have it. Nil when it is not our profession.
local function skillFor(item, ranks)
  local tip = C_TooltipInfo.GetItemByID(item)
  if not tip or not tip.lines or #tip.lines < 2 then S.loading = true return end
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
  if #ns.Vendors(item) > 0 and not vendorBlocked(item) then
    -- Vendors ask four times what they pay, until we have seen the real price.
    local seen = S.VendorPrice(item)
    local cost = seen or select(11, C_Item.GetItemInfo(item))
    if not cost then requestItem(item) return end
    if not seen then cost = cost * 4 end
    if cost > 0 then return cost, "vendor", not seen end
  end
  local ah = S.Price(item)
  return ah and ah.now, "ah"
end

-- True right after learning it too, before its profession is opened again.
function S.Knows(id) return ns.char.recipes[id] ~= nil or C_SpellBook.IsSpellKnown(id) end

-- Recipes of our professions that this character does not know: listed by the game, their items and vendors by QuestieDB.
-- Like Opportunities(), each with learn = { recipe, item, cost, from, about, skill, prof }. about: the cost is an estimate.
-- skill: what the profession must reach first, nil when it already has.
function S.Learnable()
  local out = {}
  if ns.FindRecipeItems(ns.char.lessons) then S.loading = true return out end
  local ranks = professionRanks(GetProfessions())
  for id, r in pairs(ns.char.lessons) do
    local best
    for _, item in ipairs(not S.Knows(id) and S.Price(r.output) and S.Sellable(r.output) and r.items or {}) do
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

-- This file loads before the window modules, so these run before the window docks.
-- On the next frame: while the player switches professions, the name and the list can be of different ones.
ns.On("TRADE_SKILL_LIST_UPDATE", function()
  if not scanning then scanning = true C_Timer.After(0, scanRecipes) end
end)
