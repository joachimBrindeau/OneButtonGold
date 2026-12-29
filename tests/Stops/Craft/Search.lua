-- Exercises finding a planned craft in Blizzard's recipe list.
local G, S = ...
local eq = G.eq

G.start() S.planCraft("Mining")
G.bag[1], G.bag[2], G.professions = 200, 100, { "Mining", "Tailoring" }
local craft = S.phase("craft")[1].craft
local function opens(prof) S.open(prof) G.frameEnds() end
local function closes() G.profession = nil G.fire("TRADE_SKILL_CLOSE") end
G.ns.Craft.Find(craft) eq(G.search, nil, "still closed") opens("Mining") eq(G.search, "Recipe" .. craft.recipe, "found once open")
G.search = nil opens("Mining") eq(G.search, nil, "only once: the player may search for something else")
G.ns.Craft.Find(craft) eq(G.search, "Recipe" .. craft.recipe, "at once when open") closes()
G.search = nil G.ns.Craft.Find(craft) opens("Tailoring") eq(G.search, nil, "not in another profession") closes()
G.clock = G.clock + 10 opens("Mining") eq(G.search, nil, "forgotten after ten seconds") closes()
G.search, C_TradeSkillUI.GetRecipeInfo = "Copper", function() end
G.ns.Craft.Unfind(craft) eq(G.search, "Copper", "a recipe the game no longer tells about")
