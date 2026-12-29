-- Exercises progress reporting for an active crafting batch.
local G, S = ...
local eq, has = G.eq, G.has
local text, bench, open = S.text, S.bench, S.open
local C

-- A batch of crafts: which one is being made, and a list that does not flicker between the events of one craft.
for _, first in ipairs({ "cast", "bags" }) do
  C = G.start(true) S.planCraft()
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
  C.Run() has(text(), "Crafting 1 of 49") G.clock = G.clock + 2 has(text(), "Crafting 1 of 49", "the server may be slow")
  G.clock = G.clock + 1 has(text(), "Craft 49 Item3", "but an order that never begins is offered again soon") C.Run()
  G.casting, G.spell = "Recipe77", 77 G.clock = G.clock + 60 has(text(), "Crafting 1 of 49", "however long a craft takes") G.casting, G.spell = nil, nil has(text(), "Crafting 1 of 49", "between two crafts")
  G.clock = G.clock + 5 has(text(), "Craft 49 Item3", "the game dropped it without a word: offered again") C.Run() has(text(), "Crafting 1 of 49", "and asked again")
  for _, event in ipairs({ "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET" }) do
    G.fire(event, "player", "g", 8690) has(text(), "Crafting 1 of 49") G.fire(event, "player", "g", 77) has(text(), "Craft 49 Item3") C.Run() -- refused
  end
  C.Run() G.casting, G.spell = "Recipe77", 77 G.fire("UI_ERROR_MESSAGE", 1, "Another error") has(text(), "Crafting 1 of 49", "an error during a craft is about something else")
  G.casting, G.spell = nil, nil G.fire("UI_ERROR_MESSAGE", 1, "Requires Anvil") G.tick() has(text(), "Craft 49 Item3")
  C.Run() G.casting, G.spell = "Hearthstone", 8690 eq(text(), "Casting Hearthstone...", "not a craft") G.casting, G.spell = nil, nil
end

do -- an error about something else, between two crafts
  C = bench() G.bag[1], G.bag[2] = 20, 10 open("Leatherworking")
  C_TradeSkillUI.CraftRecipe = function() end
  C.Run() G.fire("UNIT_SPELLCAST_START", "player", "g", 77)
  G.bag[1], G.bag[2] = 18, 9 G.add(3, 1) G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77)
  G.fire("UI_ERROR_MESSAGE", 1, "Another error") has(text(), "Crafting 2 of 10", "nothing is offered yet")
  G.casting, G.spell = "Recipe77", 77 G.tick() has(text(), "Crafting 2 of 10", "the next craft began: the batch goes on")
  G.casting, G.spell = nil, nil
end

-- The game can end a batch early without an interruption. While its next cast runs, the batch goes on.
for _, goesOn in ipairs({ false, true }) do
  C = bench() G.bag[1], G.bag[2] = 20, 10 open("Leatherworking")
  C_TradeSkillUI.CraftRecipe = function() end
  C.Run() G.fire("UPDATE_TRADESKILL_CAST_STOPPED", false) G.tick() has(text(), "Crafting 1 of 10", "an earlier batch ended, not this one")
  G.fire("UNIT_SPELLCAST_START", "player", "g", 77)
  G.bag[1], G.bag[2] = 18, 9 G.add(3, 1) G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77)
  G.fire("UPDATE_TRADESKILL_CAST_STOPPED", true) G.tick() has(text(), "Crafting 2 of 10", "scrapping is something else")
  G.fire("UPDATE_TRADESKILL_CAST_STOPPED", false)
  if goesOn then G.casting, G.spell = "Recipe77", 77 end
  G.tick() has(text(), goesOn and "Crafting 2 of 10" or "Craft 9 Item3", "the rest is offered at once, unless it goes on")
  G.casting, G.spell = nil, nil
end

do -- the casts of others change nothing here
  bench() open("Leatherworking") local looks = 0
  G.ns.UI = { Refresh = function() looks = looks + 1 end }
  G.fire("UNIT_SPELLCAST_START", "party1") eq(looks, 0, "not ours") G.fire("UNIT_SPELLCAST_START", "player") eq(looks, 1, "ours")
  G.ns.UI = nil
end

do -- materials bought for less than planned: the goods count at what was spent, and are still not posted for less than planned
  bench(5) open("Leatherworking")
  local planned = S.find(3).unitCost
  OneButtonGoldCharDB.paid[1], OneButtonGoldCharDB.paid[2] = 80, 50
  local before = G.ns.AtWork()
  C_TradeSkillUI.CraftRecipe(77, 1)
  eq(OneButtonGoldCharDB.paid[3], 42, "two at 80 and one at 50 make five") eq(G.ns.AtWork(), before, "crafting spends nothing")
  eq(S.find(3).unitCost, planned, "the floor stays")
end

-- Resetting or replanning does not cancel a cast already accepted by the game.
for _, replace in ipairs({ false, true }) do
  C = bench(5) open("Leatherworking")
  local old = OneButtonGoldCharDB.plan
  local craft = C_TradeSkillUI.CraftRecipe
  C_TradeSkillUI.CraftRecipe = function() end
  OneButtonGoldCharDB.paid[1] = 400
  C.Run() G.casting, G.spell = "Recipe77", 77 G.fire("UNIT_SPELLCAST_START", "player", "g", 77)
  if replace then G.scan["3"] = 1 C.MakePlan() else S.drop() end
  eq(S.find(3), nil, "the old work is no longer planned")
  G.casting, G.spell = nil, nil craft(77, 1)
  local goods = S.find(3)
  eq(goods and goods.toPost or 0, 5, "a completed cast still leaves all its goods to post")
  eq(goods.left, 0, "only the completed work comes back")
  eq(goods.unitCost, 170, "the material cost follows the goods")
  eq(G.ns.AtWork(), 998 * 400 + 850, "the finished goods and remaining materials count at their cost")
  eq(S.entry("crafted").qty, 5, "logged once for the cast that completed")
  eq(old.counted, true, "counts as work for the original round")
  G.casting, G.spell = "Recipe77", 77
  G.profession = nil G.fire("TRADE_SKILL_CLOSE") G.clock = G.clock + 6
  has(text(), "Crafting 10 of 100", "a cast still running past the wait for an answer")
  G.casting, G.spell = nil, nil craft(77, 1)
  eq(goods.toPost, 10, "the next cast of the batch counts too")
  G.fire("UNIT_SPELLCAST_INTERRUPTED", "player", "g", 77)
  G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77)
  eq(goods.toPost, 10, "a subsequent manual cast is the player's own")
end

do -- the game dropped the order without a word, and nobody looked at the button since: a much later craft is the player's own
  C = bench(5) open("Leatherworking")
  local craft = C_TradeSkillUI.CraftRecipe C_TradeSkillUI.CraftRecipe = function() end
  C.Run() S.drop() G.clock = G.clock + 3600
  G.casting, G.spell = "Recipe77", 77 G.fire("UNIT_SPELLCAST_START", "player", "g", 77)
  G.casting, G.spell = nil, nil craft(77, 1)
  eq(S.find(3), nil, "not to post")
end

-- Replacing the plan with the same recipe does not count the same cast twice.
do
  C = bench() open("Leatherworking")
  local craft = C_TradeSkillUI.CraftRecipe C_TradeSkillUI.CraftRecipe = function() end
  C.Run() C.MakePlan()
  local goods = S.find(3)
  craft(77, 1)
  eq(goods.left, 99, "one fewer craft remains in the new plan") eq(goods.toPost, 1, "one item to post")
end

-- The end of a batch can be heard, the end of a single craft cannot.
do
  C = bench() open("Leatherworking") text() C.Run() eq(G.sounds, 1, "once for the batch") eq(G.flashes, 1, "and the icon")
  C = bench() G.bag[1], G.bag[2] = 2, 1 open("Leatherworking") has(text(), "Craft 1 ") C.Run() eq(G.sounds, 0, "not for one craft")
end

-- Skipped during its batch: the goods made before and after that all come back with the next plan.
for _, posted in ipairs({ 0, 10 }) do
  C = bench(5) open("Leatherworking")
  local craft = C_TradeSkillUI.CraftRecipe C_TradeSkillUI.CraftRecipe = function() end
  C.Run() craft(77, 1) C.Skip(S.find(3)) craft(77, 2)
  eq(S.find(3).toPost, 10, "made after the skip")
  G.ns.Planner.Posted(S.find(3), posted) G.bag[3] = 15 - posted
  C.MakePlan()
  eq(S.find(3).toPost, 15 - posted, "all goods in the bags, after posting " .. posted)
end
