-- Exercises making planned goods at a profession window.
local G, S = ...
local eq, has = G.eq, G.has
local phase, text, line, logged = S.phase, S.text, S.line, S.logged
local bench, open = S.bench, S.open
local C

---------------------------------------------------------------- crafting

C = bench(5) eq(line().left, 20, "runs of five") eq(phase("craft")[1].qty, 100, "a hundred units") open("Leatherworking") has(text(), "Craft 100 Item3")
G.fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "g", 77) G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 99) eq(line().left, 20, "not our craft")
G.search = "Recipe77" G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77) eq(G.search, "Recipe77", "more to make") line().left, line().toPost = 20, 0
G.tick() -- settle the simulated manual cast before asking for the next batch
C.Run() eq(G.search, "", "search cleared") eq(line().left, 0, "all crafted") eq(line().toPost, 100, "all to post") eq(G.bag[1], 960, "no more than planned")
G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77) eq(line().toPost, 100, "a craft beyond the plan is the player's") eq(line().left, 0, "never negative")
C = bench() open("Leatherworking") G.search = "mine" C.Run() eq(G.search, "mine", "the player's own search stays")
C = bench() open("Tailoring") eq(C.NextStep().run, nil, "another profession")
C = bench() G.bag[1], OneButtonGoldCharDB.mail[1] = 0, 200 open("Leatherworking") eq(C.NextStep().run, nil, "materials in the mail cannot be used")
bench() open("Leatherworking") G.cooldown = 100 has(text(), "Nothing to do now") eq(logged("changed", "On cooldown"), true, "says why") eq(line().left, 0, "left out")
for _, who in ipairs({ "linked", "guild", "npc" }) do
  C = bench() G.viewing = who open("Leatherworking") eq(C.NextStep().run, nil, "not our own window: " .. who)
end

C = bench()
local first, second = line(), {}
for key, value in pairs(first) do second[key] = value end
second.recipe, second.output, second.key = 80, 6, "r80"
table.insert(C.Lines(), second)
local runs = second.left
C_TradeSkillUI.GetRecipeCooldown = function(id) if id == 80 then return 3600 end end
open("Leatherworking")
has(text(), "Craft 100 Item3")
eq(second.left, runs, "a later cooling craft stays in the plan while the first can run")
C.Run()
G.tick()
text()
eq(second.left, 0, "the cooling craft is cut when the first is done")
