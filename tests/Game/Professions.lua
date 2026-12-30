-- Simulates profession windows, recipes, crafting.
local G = ...

function G.closeProfession() G.profession = nil G.fire("TRADE_SKILL_CLOSE") end

-- The player opens the profession once and closes it.
function G.learn(prof)
  G.profession = prof or "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds()
  G.closeProfession()
end

-- Recipe 77 makes Item3 from two Item1 and one Item2. Recipe 78 is not learned.
return function()
  local spells = { [2259] = "Alchemy", [2018] = "Blacksmithing", [7411] = "Enchanting", [4036] = "Engineering", [2108] = "Leatherworking",
    [3908] = "Tailoring", [2550] = "Cooking", [3273] = "First Aid", [2575] = "Mining", [2656] = "Smelting", [2366] = "Herbalism" }
  C_Spell = { GetSpellName = function(id) return spells[id] end, GetSpellInfo = function(id) assert(id, "Usage: C_Spell.GetSpellInfo(spellIdentifier)") return { castTime = G.cast } end }
  GetProfessions = function()
    local t = {}
    for i, p in ipairs(G.professions) do t[i] = p and i or nil end
    return unpack(t, 1, #G.professions)
  end
  GetProfessionInfo = function(i) return G.professions[assert(i, "no profession")], 1, G.rank or 300, G.cap or 300, 0, 0, 100 + i end
  G.knownItem, ITEM_SPELL_KNOWN = nil, "Already known"
  C_SpellBook = { IsSpellKnown = function(id) return G.learned[id] or false end }
  C_TooltipInfo = { GetItemByID = function(id) return G.bags[id] and { lines = { { leftText = "Bag" }, { leftText = CONTAINER_SLOTS:format(G.bags[id], "Bag") } } } or { lines = { { leftText = "Recipe" }, { leftText = G.requires }, G.knownItem == id and { leftText = ITEM_SPELL_KNOWN } or nil } } end }
  G.skill, G.rank, G.cap = nil, nil, nil -- skill: { color, ups, grey } of every recipe, none by default
  G.needs = {} -- what recipe 77 requires: { name, type }, met when the tool is in the bags, or the place is G.near
  C_TradeSkillUI = { GetRecipeRequirements = function(id)
      local out = {}
      for i, n in ipairs(id == 77 and G.needs or {}) do out[i] = { name = n[1], type = n[2], met = n[2] == 1 and C_Item.GetItemCount(n[1]) > 0 or n[1] == G.near } end
      return out
    end, IsTradeSkillReady = function() return G.profession ~= nil end,
    IsTradeSkillLinked = function() return G.viewing == "linked" end, IsTradeSkillGuild = function() return G.viewing == "guild" end,
    IsNPCCrafting = function() return G.viewing == "npc" end,
    GetBaseProfessionInfo = function() return { professionName = G.profession } end, GetAllRecipeIDs = function() return G.list or { 77, 78 } end,
    GetRecipeInfo = function(id) local s = G.skill or {} return { learned = G.learned[id], name = "Recipe" .. id, relativeDifficulty = s.color, canSkillUp = s.color ~= nil and s.color < 3, numSkillUps = s.ups or 1, maxTrivialLevel = s.grey or 0 } end, GetRecipeCooldown = function() return G.cooldown, true, G.charges or 0, 1 end,
    GetRecipeSchematic = function() return { outputItemID = 3, quantityMin = G.yield, quantityMax = G.yield + 4, reagentSlotSchematics = {
      { reagentType = 1, quantityRequired = 2, reagents = { { itemID = 1 } } }, { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 2 } } }, G.slot } } end,
    GetRecipeSourceText = function(id) return id == 92 and "Sold in Blizzard's text" or nil end,
    CraftRecipe = function(id, n)
      for _ = 1, n do
        G.bag[1], G.bag[2] = G.bag[1] - 2, G.bag[2] - 1
        G.add(3, G.yield)
        G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id)
      end
    end }
end
