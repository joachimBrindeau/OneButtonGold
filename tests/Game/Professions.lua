-- Simulates profession windows, recipes, crafting.
local G = ...

-- The player answers whether an enchant may replace another.
function G.answerEnchant(yes)
  local q = G.question
  G.question = nil
  _G.StaticPopup_OnHide(q)
  if yes then q.accept() end
end

function G.closeProfession() G.profession = nil G.fire("TRADE_SKILL_CLOSE") end

-- The player opens the profession once and closes it.
function G.learn(prof)
  G.profession = prof or "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds()
  G.closeProfession()
end

-- Recipe 77 makes Item3 from two Item1 and one Item2. Recipe 78 is not learned.
-- Those in G.enchants take the same and make no item.
return function()
  local spells = { [2259] = "Alchemy", [2018] = "Blacksmithing", [7411] = "Enchanting", [4036] = "Engineering", [2108] = "Leatherworking",
    [3908] = "Tailoring", [2550] = "Cooking", [3273] = "First Aid", [2575] = "Mining", [2656] = "Smelting", [2366] = "Herbalism" }
  C_Spell = { GetSpellName = function(id) return spells[id] end, GetSpellInfo = function(id) assert(id, "Usage: C_Spell.GetSpellInfo(spellIdentifier)") return { castTime = G.cast } end }
  GetProfessions = function()
    local t = {}
    for i, p in ipairs(G.professions) do t[i] = p and i or nil end
    return unpack(t, 1, #G.professions)
  end
  -- Each profession has two spells in the book: one without a window, then the one that opens it. Gathering ones have only the first.
  local lines = { Alchemy = 171, Blacksmithing = 164, Enchanting = 333, Engineering = 202, Leatherworking = 165, Tailoring = 197,
    Cooking = 185, ["First Aid"] = 129, Mining = 186, Herbalism = 182, Fishing = 356 }
  local gathers = { Herbalism = true, Fishing = true }
  GetProfessionInfo = function(i)
    local name = G.professions[assert(i, "no profession")]
    return name, 1, G.rank or 300, G.cap or 300, gathers[name] and 1 or 2, 2 * i, lines[name]
  end
  G.knownItem, ITEM_SPELL_KNOWN = nil, "Already known"
  C_SpellBook = { IsSpellKnown = function(id) return G.learned[id] or false end,
    GetSpellBookItemInfo = function(slot, bank)
      assert(bank == Enum.SpellBookSpellBank.Player, "no spell bank")
      local prof = G.professions[math.floor((slot - 1) / 2)]
      return prof and { spellID = slot, name = slot % 2 == 1 and "Find " .. prof or prof == "Mining" and "Smelting" or prof }
    end }
  C_TooltipInfo = { GetItemByID = function(id) return G.bags[id] and { lines = { { leftText = "Bag" }, { leftText = CONTAINER_SLOTS:format(G.bags[id], "Bag") } } } or { lines = { { leftText = "Recipe" }, { leftText = G.requires }, G.knownItem == id and { leftText = ITEM_SPELL_KNOWN } or nil } } end }
  G.skill, G.rank, G.cap = nil, nil, nil -- skill: { color, ups, grey } of every recipe, none by default
  G.enchants, G.gear, G.casts, G.question, G.unlisted = {}, {}, {}, nil, nil -- by recipe
  Enum.TradeskillRecipeType = { Item = 1, Salvage = 2, Enchant = 3, Gathering = 4 }
  G.needs = {} -- what recipe 77 requires: { name, type }, met when the tool is in the bags, or the place is G.near
  C_TradeSkillUI = { GetRecipeRequirements = function(id)
      local out = {}
      for i, n in ipairs(id == 77 and G.needs or {}) do out[i] = { name = n[1], type = n[2], met = n[2] == 1 and C_Item.GetItemCount(n[1]) > 0 or n[1] == G.near } end
      return out
    end, IsTradeSkillReady = function() return G.profession ~= nil end,
    IsTradeSkillLinked = function() return G.viewing == "linked" end, IsTradeSkillGuild = function() return G.viewing == "guild" end,
    IsNPCCrafting = function() return G.viewing == "npc" end,
    CanTradeSkillShowCraftingUI = function(spell) return spell % 2 == 0 end, -- the second of each, as in the book above
    GetBaseProfessionInfo = function() return { professionName = G.profession } end, GetAllRecipeIDs = function() return G.list or { 77, 78 } end,
    GetRecipeInfo = function(id) local s = G.skill or {} return { learned = G.learned[id], name = "Recipe" .. id, relativeDifficulty = s.color, canSkillUp = s.color ~= nil and s.color < 3, numSkillUps = s.ups or 1, maxTrivialLevel = s.grey or 0 } end, GetRecipeCooldown = function() return G.cooldown, true, G.charges or 0, 1 end,
    GetRecipeSchematic = function(id) return { outputItemID = not G.enchants[id] and 3 or nil, recipeType = G.enchants[id] and 3 or 1, quantityMin = G.yield, quantityMax = G.yield + 4, reagentSlotSchematics = {
      { reagentType = 1, quantityRequired = 2, reagents = { { itemID = 1 } } }, { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 2 } } }, G.slot } } end,
    GetRecipeSourceText = function(id) return id == 92 and "Sold in Blizzard's text" or nil end,
    -- Worn items: { [guid] = { bound, enchant } }. G.unlisted: the game tells none now, for this recipe or for all (true). An enchant on top of another one asks first.
    GetEnchantItems = function(id) local out = {} for guid in pairs(G.enchants[id] and G.unlisted ~= true and G.unlisted ~= id and G.gear or {}) do out[#out + 1] = guid end table.sort(out) return out end,
    CraftEnchant = function(id, n, _, loc)
      assert(n == 1, "one at a time") local g = assert(G.gear[loc.guid], "no such item")
      G.casts[#G.casts + 1] = loc.guid
      local function cast()
        local uses = type(G.enchants[id]) == "table" and G.enchants[id] or { 2, 1 }
        for item, used in pairs(uses) do -- the player can use them up before he answers the question
          if (G.bag[item] or 0) < used then return G.fire("UNIT_SPELLCAST_FAILED", "player", "g", id) end
        end
        G.fire("UNIT_SPELLCAST_START", "player", "g", id)
        for item, used in pairs(uses) do G.bag[item] = G.bag[item] - used end
        g.enchant, g.his = id, nil -- the player agreed to replace his own
        if G.rank then G.rank = math.min(G.cap, G.rank + 1) end -- each gives a point
        G.fire("BAG_UPDATE_DELAYED") G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id)
      end
      if not g.enchant then return cast() end
      G.question = { which = "REPLACE_TRADESKILL_ENCHANT", accept = cast }
    end,
    CraftRecipe = function(id, n)
      for _ = 1, n do
        G.bag[1], G.bag[2] = G.bag[1] - 2, G.bag[2] - 1
        G.add(3, G.yield)
        G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id)
      end
    end }
end
