-- Exercises which tools or nearby places a recipe needs.
local G, S = ...
local eq, has = G.eq, G.has
local phase, text, line, logged = S.phase, S.text, S.line, S.logged
local C

-- Tools a recipe needs, such as Flint and Tinder: Item9 here, sold by Ann.
do
  local function start(vendor, needs)
    C = G.start(true) G.needs = needs or { { "Item9", 1 } }
    GetLibQuestieDB = function() return { Support = G.zones(),
      Item = { vendors = function(id) return id == 9 and vendor and { 1 } or nil end, IdsByName = function(n) return n == "Item9" and { 9 } or nil end, BuildNameIndexAsync = function() coroutine.yield() end },
      Object = { IdsByName = function(n) return n == "Anvil" and { 5 } or nil end, BuildNameIndexAsync = function() coroutine.yield() end, name = function() return "The Anvil" end, spawns = function() return { [10] = { { 60, 60 } } } end },
      Npc = { name = function() return "Ann" end, friendlyToFaction = function() return "H" end, spawns = function() return { [10] = { { 30, 40 } } } end } } end
    G.goods = { { id = 9, price = 18, stock = -1 }, { id = 2, price = 50, stock = -1 } }
    S.planCraft() for _ = 1, 3 do G.second() G.retry() end
  end
  local function crafting() S.open("Leatherworking") G.frameEnds() return text() end
  start(true) eq(#C.Lines(), 1, "planned: the tool can be bought") G.bag[1], G.bag[2] = 200, 100
  has(crafting(), "Buy 1 Item9 from Ann") G.closeProfession()
  local item = phase("vendor")[1] eq(item.id, 9, "in the list") eq(item.tool, true, "as a tool")
  G.bank[9] = 1 has(text(), "Get 1 Item9 from your bank") eq(phase("bank")[1].use, "tool", "fetched as a tool") G.bank[9] = nil
  do -- two recipes with the same tool
    local twin = {} for k, v in pairs(line()) do twin[k] = v end
    table.insert(C.Lines(), twin)
    local tools = 0 for _, s in ipairs(G.ns.Shortages()) do if s.tool then tools = tools + 1 end end
    eq(tools, 1, "one tool for both") table.remove(C.Lines())
  end
  G.fire("MERCHANT_SHOW") eq(G.bag[9], 1, "bought once") G.fire("MERCHANT_CLOSED")
  eq(C.NextStep().about, "Opens Leatherworking", "then the craft") has(crafting(), "Craft 100 Item3") eq(phase("vendor"), nil, "nothing more to buy")
  start(true) G.goods = { { id = 9, price = 900000, stock = -1 }, { id = 2, price = 50, stock = -1 } } G.bag[1], G.bag[2] = 200, 100 G.fire("MERCHANT_SHOW") has(text(), "Nothing to do now") eq(G.bag[9] or 0, 0, "not for more than the plan earns") eq(line().left, 0, "nor is its craft kept")
  for name, goods in pairs({ ["not listed"] = {}, ["sold out"] = { { id = 9, price = 18, stock = 0 } } }) do
    start(true) goods[#goods + 1] = { id = 2, price = 50, stock = -1 } G.goods = goods G.fire("MERCHANT_SHOW") has(text(), "Nothing to do now") eq(line().left, 0, name .. ": no craft without its tool")
    eq(phase("changes")[1].why, "Sold out", name .. ": says why") G.fire("MERCHANT_CLOSED") has(text(), "Nothing to do now") eq(S.planned(), 0, name .. ": nor in the next plan")
  end
  start(false) eq(#C.Lines(), 0, "no vendor: not planned") eq(logged("skipped", "Item9"), true, "says why") G.bag[9] = 1 C.MakePlan() for _ = 1, 3 do G.second() G.retry() end eq(#C.Lines(), 1, "planned once we have it")
  start(true) G.bag[1], G.bag[2], G.bag[9] = 200, 100, 1 crafting() G.bag[9] = nil G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds() has(text(), "Buy 1 Item9") -- sold again
  start(true, { { "Anvil", 0 } }) G.bag[1], G.bag[2] = 200, 100 OneButtonGoldFrame:Show() eq(crafting(), "Missing: Anvil", "a place is named") has(C.NextStep().about, "100 Item3")
  C.Run() eq(G.bag[1], 200, "nothing made without it") G.near = "Anvil" G.second() eq(OneButtonGoldFrame.go.text, "Craft 100 Item3", "there: offered by itself") eq(OneButtonGoldFrame.go.enabled, true, "and can be clicked") G.near = nil
  G.second() eq(OneButtonGoldFrame.go.text, "Missing: Anvil", "gone again, like a fire that burned out")
  -- Known before the profession is open, also when it was read beside one, and the arrow leads there.
  G.closeProfession() eq(C.NextStep().about, "Opens Leatherworking. Needed nearby: Anvil", "said before") eq(C.NextStep().near.name, "The Anvil", "where it is") eq(C.NextStep().spell, "Leatherworking", "the click still opens it")
  eq(G.pin.x, 0.6, "on the map") has(crafting(), "Missing: Anvil") eq(C.NextStep().near.name, "The Anvil", "and when it is open") eq(C.NextStep().run ~= nil, true, "a click marks it again")
  G.near = "Anvil" G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds() G.near = nil eq(OneButtonGoldCharDB.recipes[77].places[1], "Anvil", "kept when read beside one")
  local first, other = line(), {} for k, v in pairs(first) do other[k] = v end other.recipe = 78 table.insert(C.Lines(), other)
  has(text(), "Craft 100 Item3") C.NextStep().run() eq(G.bag[1], 0, "what needs no place goes first")
end

-- Two anvils about as far: opening the profession does not lead to the other one.
do
  C = G.start(true) G.needs = { { "Anvil", 0 } }
  local spots = { [5] = { 20, 20 }, [6] = { 80, 80 } }
  GetLibQuestieDB = function() return { Support = G.zones(),
    Item = { vendors = function() end, IdsByName = function() end, BuildNameIndexAsync = function() coroutine.yield() end },
    Object = { IdsByName = function(n) return n == "Anvil" and { 5, 6 } or nil end, BuildNameIndexAsync = function() coroutine.yield() end,
      name = function(id) return "Anvil " .. id end, spawns = function(id) return { [10] = { spots[id] } } end },
    Npc = { name = function() return "Ann" end, friendlyToFaction = function() return "H" end, spawns = function() return {} end } } end
  S.planCraft() for _ = 1, 3 do G.second() G.retry() end
  G.bag[1], G.bag[2] = 200, 100
  S.open("Leatherworking") G.frameEnds() G.closeProfession()
  local one, two = unpack(G.ns.Vendors("Anvil"))
  local function at(part) G.place = { one.at.x + (two.at.x - one.at.x) * part, one.at.y + (two.at.y - one.at.y) * part, 0, one.continent } end
  at(0.48) eq(C.NextStep().near.name, one.name, "the nearest")
  at(0.52) S.open("Leatherworking") G.frameEnds() has(text(), "Missing: Anvil") eq(C.NextStep().near.name, one.name, "still the same once it is open")
end
