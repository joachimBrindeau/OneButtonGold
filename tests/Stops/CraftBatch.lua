-- Exercises progress reporting for an active crafting batch.
local G, S = ...
local eq, has = G.eq, G.has
local text, bench, open = S.text, S.bench, S.open
local C

-- A batch of crafts: which one is being made, and a list that does not flicker between the events of one craft.
for _, first in ipairs({ "cast", "bags" }) do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  G.bag[1], G.bag[2] = 100, 50 G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") OneButtonGoldFrame:Show()
  for _, r in ipairs(G.rows) do if r.phase == "ah" then r.row.scripts.OnClick(r.row, "LeftButton") end end
  local function buy() for _, r in ipairs(G.rows) do if r.id == 1 then return r.note end end end
  local function settled() for _, t in ipairs(G.tickers) do if not t.dead and t.every == 0.5 then t.f(t) end end end
  settled() eq(buy(), "100 of 200", "half of it")
  C_TradeSkillUI.CraftRecipe = function() end
  has(text(), "Craft 50 Item3") C.Run() G.casting, G.spell = "Recipe77", 77 G.fire("UNIT_SPELLCAST_START", "player")
  eq(OneButtonGoldFrame.go.text, "Crafting 1 of 50 Item3...", "the first")
  local function cast() G.casting, G.spell = nil, nil G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77) end
  local function bags() G.bag[1], G.bag[2] = 98, 49 G.add(3, 1) end
  local one, two = cast, bags if first == "bags" then one, two = bags, cast end
  one() G.fire("UNIT_SPELLCAST_STOP", "player") G.fire("PLAYER_MONEY") eq(buy(), "100 of 200", "steady, first: " .. first)
  two() eq(buy(), "100 of 200", "still steady, first: " .. first)
  settled() eq(buy(), "98 of 198", "then right") eq(OneButtonGoldFrame.go.text, "Crafting 2 of 50 Item3...", "the second")
  local row for _, p in ipairs(C.Phases()) do if p.key == "craft" then row = p.items[1] end end
  eq(row.done, 1, "one made") eq(row.qty, 99, "the rest")
  G.fire("UNIT_SPELLCAST_INTERRUPTED", "player") has(text(), "Craft 49 Item3") -- stopped: offered again
  C.Run() has(text(), "Crafting 1 of 49") G.clock = G.clock + 4 has(text(), "Crafting 1 of 49", "the server may be slow")
  G.casting, G.spell = "Recipe77", 77 G.clock = G.clock + 60 has(text(), "Crafting 1 of 49", "however long a craft takes") G.casting, G.spell = nil, nil has(text(), "Crafting 1 of 49", "between two crafts")
  G.clock = G.clock + 5 has(text(), "Craft 49 Item3", "the game dropped it without a word: offered again") C.Run() has(text(), "Crafting 1 of 49", "and asked again")
  for _, event in ipairs({ "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET" }) do
    G.fire(event, "player", "g", 8690) has(text(), "Crafting 1 of 49") G.fire(event, "player", "g", 77) has(text(), "Craft 49 Item3") C.Run() -- refused
  end
  G.fire("UI_ERROR_MESSAGE", 1, "Requires Anvil") has(text(), "Craft 49 Item3")
  C.Run() G.casting, G.spell = "Hearthstone", 8690 eq(text(), "Casting Hearthstone...", "not a craft") G.casting, G.spell = nil, nil
end

-- The end of a batch can be heard, the end of a single craft cannot.
do
  C = bench() open("Leatherworking") text() C.Run() eq(G.sounds, 1, "once for the batch") eq(G.flashes, 1, "and the icon")
  C = bench() G.bag[1], G.bag[2] = 2, 1 open("Leatherworking") has(text(), "Craft 1 ") C.Run() eq(G.sounds, 0, "not for one craft")
end
