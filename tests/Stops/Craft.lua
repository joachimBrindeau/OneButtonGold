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
C.Run() eq(G.search, "", "search cleared") eq(line().left, 0, "all crafted") eq(line().toPost, 100, "all to post") eq(G.bag[1], 960, "no more than planned")
G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77) eq(line().toPost, 100, "a craft beyond the plan is the player's") eq(line().left, 0, "never negative")
C = bench() open("Leatherworking") G.search = "mine" C.Run() eq(G.search, "mine", "the player's own search stays")
C = bench() open("Tailoring") eq(C.NextStep().run, nil, "another profession")
C = bench() G.bag[1], NextGoldCharDB.mail[1] = 0, 200 open("Leatherworking") eq(C.NextStep().run, nil, "materials in the mail cannot be used")
C = bench() open("Leatherworking") G.cooldown = 100 has(text(), "Make a plan") eq(logged("changed", "On cooldown"), true, "says why") eq(line().left, 0, "left out")
for _, who in ipairs({ "linked", "guild", "npc" }) do
  C = bench() G.viewing = who open("Leatherworking") eq(C.NextStep().run, nil, "not our own window: " .. who)
end

---------------------------------------------------------------- craft chains
-- Item3 (recipe 77) needs 2 Item1 and 1 Item2. Item1 costs 100, or is made by a miner (recipe 80) from one Item6.
do
  local function world(window, ore)
    C = G.start(window) G.scan["6"] = ore or 90 G.market[6] = { { ore or 90, 5000 } } G.learn() -- at 90 Item1 is worth making, not selling
    NextGoldCharDB.recipes[80] = { key = "r80", kind = "craft", recipe = 80, prof = "Mining", output = 1, yield = 1, inputs = { { 6, 1 } } }
    C_TradeSkillUI.CraftRecipe = function(id, n)
      for _ = 1, n do
        if id == 80 then G.bag[6] = G.bag[6] - 1 G.add(1, 1) else G.bag[1], G.bag[2] = G.bag[1] - 2, G.bag[2] - 1 G.add(3, 1) end
        G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id)
      end
    end
    G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  end
  local function get(key, part) for _, l in ipairs(C.Lines()) do if l.key == key and (l.part or false) == (part or false) then return l end end end
  local function close() G.profession = nil G.fire("TRADE_SKILL_CLOSE") end

  world(false, 150) eq(#C.Lines(), 1, "dearer to make") eq(get("r77").inputs[1].unit, 100, "so it is bought")

  world() local part, goods = get("r80", true), get("r77")
  local n = goods.left
  eq(#C.Lines(), 2, "one part, one product") eq(goods.unitCost, 230, "two at 90 and one at 50") eq(part.left, 2 * n, "just enough") eq(NextGoldCharDB.plan.spend, n * 230, "what it costs")
  eq(#phase("ah"), 1, "one material") eq(phase("ah")[1].id, 6, "the ore: Item1 is made, not bought") eq(#phase("vendor"), 1, "and one") eq(phase("vendor")[1].id, 2, "from the vendor")
  G.add(6, 2 * n) G.add(2, n) eq(C.NextStep().about, "Opens Mining", "the part first") open("Mining") eq(text(), ("Craft %d Item1"):format(2 * n), "all of it")
  C_TradeSkillUI.CraftRecipe(80, 10) text() eq(part.left, 2 * n - 10, "ten made")
  close() C = G.login() part, goods = get("r80", true), get("r77") eq(C.NextStep().about, "Opens Mining", "goes on after a reload")
  open("Mining") eq(text(), ("Craft %d Item1"):format(2 * n - 10), "with the rest") C.Run()
  eq(part.toPost, 0, "a part is never posted") eq(G.bag[1], 2 * n, "all made") text() eq(part.left, 0, "none left to make")
  close() eq(C.NextStep().about, "Opens Leatherworking", "then the product") open("Leatherworking") C.Run() text()
  eq(goods.left, 0, "made") eq(goods.toPost, n, "to be posted") eq(part.left, 0, "used parts are not made again") close() eq(text(), "Go to the Auction House to post", "done")

  world() part = get("r80", true) local runs = part.runs G.add(6, runs) open("Mining") C_TradeSkillUI.CraftRecipe(80, 1)
  eq(part.runs, runs - 1, "one craft less to go") G.add(1, -1) text() eq(part.left, runs - 1, "a part that is gone again is not made twice")

  world() part, goods = get("r80", true), get("r77") G.add(1, 50) text() eq(part.left, 2 * goods.left - 50, "found parts need not be made")
  C.Skip(goods) text() eq(part.left, 0, "nothing needs the part any more") eq(phase("ah") or phase("vendor"), nil, "and nothing is bought for it")
  world() C.Skip(get("r77"), true) C.MakePlan() eq(#C.Lines(), 0, "without the product, no parts either")
  world() G.scan["1"], NextGoldDB.vendor[1] = nil, { price = 50, stock = 0 } C.MakePlan() eq(get("r80", true) ~= nil, true, "made when the vendor is sold out")
  world() NextGoldDB.never.r80 = true C.MakePlan() eq(#C.Lines(), 1, "a recipe never listed makes no parts")
  world() NextGoldCharDB.recipes[81] = { key = "r81", kind = "craft", recipe = 81, prof = "Mining", output = 6, yield = 1, inputs = { { 1, 1 } } }
  G.scan["6"] = nil C.MakePlan() eq(#C.Lines(), 1, "a circle is no source")

  world(false, 20) part, goods = get("r80", true), get("r77") -- cheap ore: Item1 is sold too, made by the same recipe
  local own = get("r80") local want, sell = part.left, own.left
  eq(#C.Lines(), 3, "part, product and goods") G.add(6, want + sell) G.add(2, goods.left) open("Mining")
  for _ = 1, 3 do local s = C.NextStep() if s.run and s.text:find("Item1") then C.Run() end end
  eq(own.toPost, sell, "own goods are posted") eq(own.left, 0, "all of them") eq(G.bag[1], want + sell, "all made") eq(part.left, 0, "parts too")
  open("Leatherworking") C.Run() eq(goods.left, 0, "enough parts") eq(G.bag[1], sell, "goods for sale are not used as materials")
  G.profession = nil G.fire("TRADE_SKILL_CLOSE") G.inbox = { { kind = "expired", id = 1, n = 4 } } G.fire("MAIL_SHOW") C.Run() G.deliver() G.fire("MAIL_CLOSED")
  eq(own.toPost, sell + 4, "returned goods are posted again") eq(part.toPost, 0, "and counted once, not for the part too")

  world(true) NextGoldFrame:Show() -- every row of the real window can be hovered and clicked
  local rows = {} for i, r in ipairs(G.rows) do rows[i] = r end
  for _, r in ipairs(rows) do if r.phase and r.row.sign.atlas:find("list%-plus") then r.row.scripts.OnClick(r.row, "LeftButton") end end
  local hovered = 0
  for _, r in ipairs(G.rows) do r.row.scripts.OnEnter(r.row) if r.id then hovered = hovered + 1 r.row.scripts.OnClick(r.row, "RightButton") end end
  assert(hovered >= 4, "only " .. hovered .. " rows seen")
end

-- A batch of crafts: which one is being made, and a list that does not flicker between the events of one craft.
for _, first in ipairs({ "cast", "bags" }) do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
  G.bag[1], G.bag[2] = 100, 50 G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") NextGoldFrame:Show()
  for _, r in ipairs(G.rows) do if r.phase == "ah" then r.row.scripts.OnClick(r.row, "LeftButton") end end
  local function buy() for _, r in ipairs(G.rows) do if r.id == 1 then return r.note end end end
  local function settled() for _, t in ipairs(G.tickers) do if not t.dead and t.every == 0.5 then t.f(t) end end end
  settled() eq(buy(), "100 of 200", "half of it")
  C_TradeSkillUI.CraftRecipe = function() end
  has(text(), "Craft 50 Item3") C.Run() G.casting, G.spell = "Recipe77", 77 G.fire("UNIT_SPELLCAST_START", "player")
  eq(NextGoldFrame.go.text, "Crafting 1 of 50 Item3...", "the first")
  local function cast() G.casting, G.spell = nil, nil G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77) end
  local function bags() G.bag[1], G.bag[2] = 98, 49 G.add(3, 1) end
  local one, two = cast, bags if first == "bags" then one, two = bags, cast end
  one() G.fire("UNIT_SPELLCAST_STOP", "player") G.fire("PLAYER_MONEY") eq(buy(), "100 of 200", "steady, first: " .. first)
  two() eq(buy(), "100 of 200", "still steady, first: " .. first)
  settled() eq(buy(), "98 of 198", "then right") eq(NextGoldFrame.go.text, "Crafting 2 of 50 Item3...", "the second")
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

-- Tools a recipe needs, such as Flint and Tinder: Item9 here, sold by Ann.
do
  local function start(vendor, needs)
    C = G.start(true) G.needs = needs or { { "Item9", 1 } }
    GetLibQuestieDB = function() return { Support = { Get = function() return { private = { areaIdToUiMapIdOverride = "return {}", areaIdToUiMapId = "return { [10] = 11 }" } } end },
      Item = { vendors = function(id) return id == 9 and vendor and { 1 } or nil end, IdsByName = function(n) return n == "Item9" and { 9 } or nil end, BuildNameIndexAsync = function() coroutine.yield() end },
      Object = { IdsByName = function(n) return n == "Anvil" and { 5 } or nil end, BuildNameIndexAsync = function() coroutine.yield() end, name = function() return "The Anvil" end, spawns = function() return { [10] = { { 60, 60 } } } end },
      Npc = { name = function() return "Ann" end, friendlyToFaction = function() return "H" end, spawns = function() return { [10] = { { 30, 40 } } } end } } end
    G.goods = { { id = 9, price = 18, stock = -1 }, { id = 2, price = 50, stock = -1 } }
    G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan() for _ = 1, 3 do G.second() G.retry() end
  end
  local function crafting() G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds() return text() end
  start(true) eq(#C.Lines(), 1, "planned: the tool can be bought") G.bag[1], G.bag[2] = 200, 100
  has(crafting(), "Buy 1 Item9 from Ann") G.profession = nil G.fire("TRADE_SKILL_CLOSE")
  local item = phase("vendor")[1] eq(item.id, 9, "in the list") eq(item.tool, true, "as a tool")
  G.bank[9] = 1 has(text(), "Get 1 Item9 from your bank") G.bank[9] = nil
  G.fire("MERCHANT_SHOW") eq(G.bag[9], 1, "bought once") G.fire("MERCHANT_CLOSED")
  eq(C.NextStep().about, "Opens Leatherworking", "then the craft") has(crafting(), "Craft 100 Item3") eq(phase("vendor"), nil, "nothing more to buy")
  start(true) G.goods = { { id = 9, price = 900000, stock = -1 } } G.fire("MERCHANT_SHOW") eq(C.NextStep().run, nil, "not for more than the plan earns") eq(G.bag[9] or 0, 0, "nor by itself")
  start(false) eq(#C.Lines(), 0, "no vendor: not planned") eq(logged("skipped", "Item9"), true, "says why") G.bag[9] = 1 C.MakePlan() eq(#C.Lines(), 1, "planned once we have it")
  start(true) G.bag[1], G.bag[2], G.bag[9] = 200, 100, 1 crafting() G.bag[9] = nil G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds() has(text(), "Buy 1 Item9") -- sold again
  start(true, { { "Anvil", 0 } }) G.bag[1], G.bag[2] = 200, 100 NextGoldFrame:Show() eq(crafting(), "Missing: Anvil", "a place is named") has(C.NextStep().about, "100 Item3")
  C.Run() eq(G.bag[1], 200, "nothing made without it") G.near = "Anvil" G.second() eq(NextGoldFrame.go.text, "Craft 100 Item3", "there: offered by itself") eq(NextGoldFrame.go.enabled, true, "and can be clicked") G.near = nil
  G.second() eq(NextGoldFrame.go.text, "Missing: Anvil", "gone again, like a fire that burned out")
  -- Known before the profession is open, also when it was read beside one, and the arrow leads there.
  G.profession = nil G.fire("TRADE_SKILL_CLOSE") eq(C.NextStep().about, "Opens Leatherworking. Needed nearby: Anvil", "said before") eq(C.NextStep().near.name, "The Anvil", "where it is") eq(C.NextStep().spell, "Leatherworking", "the click still opens it")
  eq(G.pin.x, 0.6, "on the map") has(crafting(), "Missing: Anvil") eq(C.NextStep().near.name, "The Anvil", "and when it is open") eq(C.NextStep().run ~= nil, true, "a click marks it again")
  G.near = "Anvil" G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds() G.near = nil eq(NextGoldCharDB.recipes[77].places[1], "Anvil", "kept when read beside one")
  local first, other = line(), {} for k, v in pairs(first) do other[k] = v end other.recipe = 78 table.insert(C.Lines(), other)
  has(text(), "Craft 100 Item3") C.NextStep().run() eq(G.bag[1], 0, "what needs no place goes first")
end
