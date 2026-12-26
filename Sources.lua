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

-- A crafting profession of this character that was never open, so its recipes are unknown.
function S.UnreadProfession()
  local has = {}
  for i = 1, select("#", GetProfessions()) do
    local index = select(i, GetProfessions()) -- nil for an empty slot
    if index then has[GetProfessionInfo(index) or ""] = true end
  end
  for _, spell in ipairs(CRAFTS) do
    local prof = C_Spell.GetSpellName(spell)
    -- Its window may go by the name of its spell. No plan is made before all are read, so accept both.
    if prof and has[prof] and not ns.char.read[prof] and not ns.char.read[S.OpeningSpell(prof)] then return prof end
  end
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

function S.EachMerchantItem(fn)
  for i = 1, GetMerchantNumItems() do
    local id, info = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
    if id and info and not info.hasExtendedCost and info.isPurchasable ~= false and info.price > 0 then
      local stock = info.numAvailable
      if stock and stock < 0 then stock = nil end
      fn(i, id, info.price / info.stackCount, stock)
    end
  end
end

local function scanMerchant()
  local who = UnitName("npc")
  S.EachMerchantItem(function(_, id, unit, stock) ns.db.vendor[id] = { price = unit, stock = stock, who = who } end)
end

---------------------------------------------------------------- where vendors stand, from QuestieDB when it is installed

local quests, zones -- the library, and its tables from area to map. False when it is missing or has changed
local places = {} -- item -> { { name, map, x, y, world } }

-- QuestieDB keeps these tables as text. They hold data only, so they run without access to anything.
local function decode(text)
  local chunk = assert(loadstring(text))
  setfenv(chunk, {})
  return chunk()
end

local function library()
  if quests ~= nil then return quests end
  quests = GetLibQuestieDB and GetLibQuestieDB(6, "NextGold") or false
  local read = quests and pcall(function()
    local z = quests.Support.Get("ZoneDB").private
    zones = { decode(z.areaIdToUiMapIdOverride), decode(z.areaIdToUiMapId) }
  end)
  if not read then quests = false end
  return quests
end

local function vendorsOf(id)
  local out, side = {}, UnitFactionGroup("player") == "Horde" and "H" or "A"
  for _, npc in ipairs(quests.Item.vendors(id) or {}) do
    if (quests.Npc.friendlyToFaction(npc) or ""):find(side) then
      for area, spots in pairs(quests.Npc.spawns(npc) or {}) do
        local map, spot = zones[1][area] or zones[2][area], spots[1]
        if map and map > 0 and spot and spot[1] >= 0 then -- inside a dungeon there is no spot on a map
          local x, y = spot[1] / 100, spot[2] / 100
          local continent, at = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
          if at then out[#out + 1] = { name = quests.Npc.name(npc), map = map, x = x, y = y, continent = continent, at = at } end
        end
      end
    end
  end
  return out
end

-- The nearest vendor of an item on this continent. Nil when unknown.
function S.NearestVendor(id)
  local x, y, _, continent = UnitPosition("player") -- nil inside a dungeon
  if not x or not library() then return end
  if not places[id] then
    local ok, found = pcall(vendorsOf, id)
    places[id] = ok and found or {}
  end
  local best, least
  for _, v in ipairs(places[id]) do
    if v.continent == continent then
      local far = (v.at.x - x) ^ 2 + (v.at.y - y) ^ 2
      if not least or far < least then best, least = v, far end
    end
  end
  return best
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

-- This file loads before the window modules, so these run before the window docks.
-- On the next frame: while the player switches professions, the name and the list can be of different ones.
ns.On("TRADE_SKILL_LIST_UPDATE", function()
  if not scanning then scanning = true C_Timer.After(0, scanRecipes) end
end)
ns.On("MERCHANT_SHOW", scanMerchant)
ns.On("MERCHANT_UPDATE", function() if ns.at.merchant then scanMerchant() end end)
