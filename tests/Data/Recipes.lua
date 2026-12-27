-- Exercises discovery of the player’s recipes.
local G, S = ...
local eq = G.eq
local line = S.line
local C

---------------------------------------------------------------- what we learn
local function known() local n = 0 for _ in pairs(OneButtonGoldCharDB.recipes) do n = n + 1 end return n end
for _, who in ipairs({ "linked", "guild", "npc" }) do G.start() G.viewing = who G.learn() eq(known(), 0, "recipes of others: " .. who) end
G.start() G.slot = { reagentType = 2, required = true } G.learn() eq(known(), 0, "a special reagent is needed")
G.slot.required = false G.learn() eq(known(), 1, "or not")
G.learned, G.list = { [78] = true }, { 78 } G.learn("Tailoring") eq(known(), 2, "one more profession") G.list = nil
G.learned = {} G.learn() eq(known(), 2, "an empty list is not loaded yet") G.learned = { [79] = true, [78] = true } G.learn() eq(OneButtonGoldCharDB.recipes[77], nil, "unlearned")
G.start() G.cooldown = 100 G.learn() eq(OneButtonGoldCharDB.recipes[77].stock, 1, "waiting for its cooldown: once")
-- Totem requirements remain in Blizzard's list when met. The tool can leave the bags while the profession is closed.
do
  G.start() G.bag[9], G.needs = 1, { { "Item9", 1 } }
  G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED")
  eq(S.planned(), 1, "can plan while carrying the tool")
  G.bag[9] = nil
  eq(S.planned(), 0, "no materials planned after removing the required tool")
  G.bag[9] = 1
  eq(S.planned(), 1, "can plan again when the tool is back")
end
do
  C = G.start() G.bag[10], G.bag[1], G.bag[2], G.needs = 1, 200, 100, { { "Item9", 1 } }
  local requirements = C_TradeSkillUI.GetRecipeRequirements
  C_TradeSkillUI.GetRecipeRequirements = function(id)
    local all = requirements(id)
    if all[1] and G.bag[10] then all[1].met = true end
    return all
  end
  G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED")
  eq(S.planned(), 1, "a different tool that meets the requirement still allows planning")
  C.MakePlan()
  eq(G.ns.Craft.Craftable(line()) > 0, true, "the alternative tool still allows crafting")
end
-- A recipe on cooldown is not planned until it is ready again, so that no materials are bought for it.
do
  C = G.start() G.cooldown = 600 G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetLimit(80000)
  eq(S.planned(), 0, "on cooldown") G.clock = G.clock + 599 eq(S.planned(), 0, "still") G.clock = G.clock + 1 eq(S.planned(), 1, "ready again, without opening it") eq(line().left, 1, "once")
  G.charges = 1 G.learn() eq(S.planned(), 1, "it has a charge left") eq(line().left, 1, "and only one") G.charges = 0 G.learn() eq(S.planned(), 0, "none left") G.cooldown = nil G.learn() eq(S.planned(), 1, "over") eq(line().left > 1, true, "no limit")
  -- Making it starts the cooldown, also for the next plan.
  G.cooldown = 600 G.charges = 1 G.learn() C.MakePlan() G.charges = 0 G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77) G.fire("SPELL_UPDATE_COOLDOWN") eq(line().toPost > 0, true, "made")
  G.cooldown = nil G.fire("SPELL_UPDATE_COOLDOWN") G.cooldown = 600 -- of another spell: ours is not forgotten
  G.bag[3] = 0 line().toPost = 0 eq(S.planned(), 0, "not twice")
end
-- The player switches professions without closing the window: for a moment the name and the list are of different ones.
for _, first in ipairs({ "name", "list" }) do
  G.start() G.learned = { [77] = true, [88] = true, [99] = true }
  local lists, old = { Leatherworking = { 77 }, ["First Aid"] = { 88 }, Cooking = { 99 } }, nil
  local function event(prof, list) G.profession, G.list = prof, lists[list] G.fire("TRADE_SKILL_LIST_UPDATE") end
  for _, new in ipairs({ "Leatherworking", "First Aid", "Cooking" }) do
    if old then if first == "name" then event(new, old) else event(old, new) end end
    event(new, new) G.frameEnds() old = new
  end
  local r = OneButtonGoldCharDB.recipes
  eq(known(), 3, "nothing lost, new first: " .. first) eq(r[77].prof, "Leatherworking", first) eq(r[88].prof, "First Aid", first) eq(r[99].prof, "Cooking", first)
  -- Even when they differ for longer, nothing is lost, and the next event puts it right.
  event("Cooking", "Leatherworking") G.frameEnds() eq(known(), 3, "kept") event("Leatherworking", "Leatherworking") G.frameEnds() eq(r[77].prof, "Leatherworking", "put right")
end
