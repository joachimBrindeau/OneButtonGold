-- Exercises crafting intermediate goods for the active plan.
local G, S = ...
local eq = G.eq
local phase, text, open = S.phase, S.text, S.open
local C

---------------------------------------------------------------- craft chains
-- Item3 (recipe 77) needs 2 Item1 and 1 Item2. Item1 costs 100, or is made by a miner (recipe 80) from one Item6.
do
  local function world(window, ore)
    C = G.start(window) G.scan["6"] = ore or 90 G.market[6] = { { ore or 90, 5000 } } G.learn() -- at 90 Item1 is worth making, not selling
    OneButtonGoldCharDB.recipes[80] = { key = "r80", kind = "craft", recipe = 80, prof = "Mining", output = 1, yield = 1, inputs = { { 6, 1 } } }
    C_TradeSkillUI.CraftRecipe = function(id, n)
      for _ = 1, n do
        if id == 80 then G.bag[6] = G.bag[6] - 1 G.add(1, 1) else G.bag[1], G.bag[2] = G.bag[1] - 2, G.bag[2] - 1 G.add(3, 1) end
        G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id)
      end
    end
    G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan()
  end
  local function get(key, part) for _, l in ipairs(C.Lines()) do if l.key == key and (l.part or false) == (part or false) then return l end end end
  local function close() G.profession = nil G.fire("TRADE_SKILL_CLOSE") end

  world(false, 150) eq(#C.Lines(), 1, "dearer to make") eq(get("r77").inputs[1].unit, 100, "so it is bought")

  world() local part, goods = get("r80", true), get("r77")
  local n = goods.left
  eq(#C.Lines(), 2, "one part, one product") eq(goods.unitCost, 230, "two at 90 and one at 50") eq(part.left, 2 * n, "just enough") eq(OneButtonGoldCharDB.plan.spend, n * 230, "what it costs")
  eq(#phase("ah"), 1, "one material") eq(phase("ah")[1].id, 6, "the ore: Item1 is made, not bought") eq(#phase("vendor"), 1, "and one") eq(phase("vendor")[1].id, 2, "from the vendor")
  G.add(6, 2 * n) G.add(2, n) eq(C.NextStep().about, "Opens Mining", "the part first") open("Mining") eq(text(), ("Craft %d Item1"):format(2 * n), "all of it")
  C_TradeSkillUI.CraftRecipe(80, 10) text() eq(part.left, 2 * n - 10, "ten made")
  close() C = G.login() part, goods = get("r80", true), get("r77") eq(C.NextStep().about, "Opens Mining", "goes on after a reload")
  open("Mining") eq(text(), ("Craft %d Item1"):format(2 * n - 10), "with the rest") C.Run()
  eq(part.toPost, 0, "a part is never posted") eq(G.bag[1], 2 * n, "all made") text() eq(part.left, 0, "none left to make")
  G.tick() close() eq(C.NextStep().about, "Opens Leatherworking", "then the product") open("Leatherworking") C.Run() text()
  eq(goods.left, 0, "made") eq(goods.toPost, n, "to be posted") eq(part.left, 0, "used parts are not made again") close() eq(text(), "Go to the Auction House to post", "done")

  world() part = get("r80", true) local runs = part.runs G.add(6, runs) open("Mining") C_TradeSkillUI.CraftRecipe(80, 1)
  eq(part.runs, runs - 1, "one craft less to go") G.add(1, -1) text() eq(part.left, runs - 1, "a part that is gone again is not made twice")

  world() G.add(6, 200) open("Mining")
  local craft = C_TradeSkillUI.CraftRecipe C_TradeSkillUI.CraftRecipe = function() end
  OneButtonGoldCharDB.paid[6] = 110
  C.Run() S.drop() craft(80, 1)
  eq(G.bag[1], 1, "the completed part is in the bags")
  eq(OneButtonGoldCharDB.paid[1], 110, "the part keeps its material cost")
  eq(#C.Lines(), 0, "an orphaned part is not added as goods to sell")

  world() part, goods = get("r80", true), get("r77") G.add(1, 50) text() eq(part.left, 2 * goods.left - 50, "found parts need not be made")
  C.Skip(goods) text() eq(part.left, 0, "nothing needs the part any more") eq(phase("ah") or phase("vendor"), nil, "and nothing is bought for it")
  world() C.Skip(get("r77"), true) C.MakePlan() eq(#C.Lines(), 0, "without the product, no parts either")
  world() G.scan["1"], OneButtonGoldDB.vendor[1] = nil, { price = 50, stock = 0 } C.MakePlan() eq(get("r80", true) ~= nil, true, "made when the vendor is sold out")
  world() OneButtonGoldDB.never.r80 = true C.MakePlan() eq(#C.Lines(), 1, "a recipe never listed makes no parts")
  world() OneButtonGoldCharDB.recipes[81] = { key = "r81", kind = "craft", recipe = 81, prof = "Mining", output = 6, yield = 1, inputs = { { 1, 1 } } }
  G.scan["6"] = nil C.MakePlan() eq(#C.Lines(), 1, "a circle is no source")

  world(false, 20) part, goods = get("r80", true), get("r77") -- cheap ore: Item1 is sold too, made by the same recipe
  local own = get("r80") local want, sell = part.left, own.left
  eq(#C.Lines(), 3, "part, product and goods") G.add(6, want + sell) G.add(2, goods.left) open("Mining")
  for _ = 1, 3 do local s = C.NextStep() if s.run and s.text:find("Item1") then C.Run() G.tick() end end
  eq(own.toPost, sell, "own goods are posted") eq(own.left, 0, "all of them") eq(G.bag[1], want + sell, "all made") eq(part.left, 0, "parts too")
  open("Leatherworking") C.Run() eq(goods.left, 0, "enough parts") eq(G.bag[1], sell, "goods for sale are not used as materials")
  G.profession = nil G.fire("TRADE_SKILL_CLOSE") G.inbox = { { kind = "expired", id = 1, n = 4 } } G.fire("MAIL_SHOW") C.Run() G.deliver() G.closeMail()
  eq(own.toPost, sell + 4, "returned goods are posted again") eq(part.toPost, 0, "and counted once, not for the part too")

  world(false, 20) part, own = get("r80", true), get("r80") want = part.left -- by hand, all at once: one more than the parts
  G.add(6, want + 1) open("Mining") C_TradeSkillUI.CraftRecipe(80, want + 1)
  eq(part.runs, 0, "all parts made") eq(own.toPost, 1, "the one after them is for sale") close()

  -- A material for the part runs out after planning, at either kind of seller.
  for _, source in ipairs({ "ah", "vendor" }) do
    world() G.bag[1], OneButtonGoldCharDB.paid[1], G.bag[2] = 2, 100, 100
    if source == "vendor" then
      S.drop() G.scan["1"], G.scan["6"] = nil, nil G.goods[2] = { id = 6, price = 90, stock = 200 }
      G.fire("MERCHANT_SHOW") C.MakePlan() G.fire("MERCHANT_CLOSED")
      G.goods[2].stock = 0 G.fire("MERCHANT_SHOW")
    else
      C.MakePlan() G.market[6] = { { 1000, 5000 } } G.fire("AUCTION_HOUSE_SHOW")
      S.lookUp(3) S.lookUp(6)
    end
    text()
    eq(get("r77").left, 1, source .. ": only the craft covered by paid parts remains")
    eq(get("r80", true).left, 0, source .. ": no crafts of the short part")
    eq(phase("ah") or phase("vendor"), nil, source .. ": does not ask to buy the part at its make cost")
    eq(G.gold, 1000000, source .. ": nothing spent on the broken chain")
  end

  world() part, goods = get("r80", true), get("r77")
  G.add(1, 2) G.add(2, goods.left) G.add(6, part.left)
  local cooldown = C_TradeSkillUI.GetRecipeCooldown
  -- Another recipe on the same cooldown was made after planning.
  C_TradeSkillUI.GetRecipeCooldown = function(id) if id == 80 then return 3600 end return cooldown(id) end
  open("Mining") text()
  eq(part.left, 0, "the part cannot be made")
  eq(goods.left, 1, "only the product covered by parts in the bags remains")
  eq(phase("ah") or phase("vendor"), nil, "does not ask to buy the part at its make cost")
  eq(S.logged("changed", "On cooldown"), true, "says why")

  world(true) OneButtonGoldFrame:Show() -- every row of the real window can be hovered and clicked
  local phases = {}
  for _, r in ipairs(G.rows) do if r.phase and r.row.sign.atlas:find("list%-plus") then phases[#phases + 1] = r.phase end end
  for _, key in ipairs(phases) do
    local row
    for _, r in ipairs(G.rows) do if r.phase == key then row = r.row break end end
    assert(row, "missing phase " .. key).scripts.OnClick(row, "LeftButton")
  end
  local hovered = 0
  for _, r in ipairs(G.rows) do r.row.scripts.OnEnter(r.row) if r.id then hovered = hovered + 1 r.row.scripts.OnClick(r.row, "RightButton") end end
  assert(hovered >= 4, "only " .. hovered .. " rows seen")
end
