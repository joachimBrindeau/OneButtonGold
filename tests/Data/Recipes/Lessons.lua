-- Exercises recommendations for recipes worth learning.
local G, S = ...
local eq = G.eq
local phase, plan = S.phase, S.plan
local C

do -- A missing trainer location is not a free trip.
  G.start(false)
  local ns = G.ns
  ns.Sources.Learnable = function()
    return { { learn = { from = "trainer", seconds = 5 } }, { learn = { from = "ah", seconds = 15 } },
      { learn = { from = "bags", seconds = 0 } }, { learn = { from = "quest", farm = true, seconds = 0 } } }
  end
  local options = ns.Recipes.Options({ lines = {} }, function(fn) return fn() end)
  eq(options[1].learn.seconds, 85, "5 seconds to learn and at least 40 seconds each way")
  eq(options[2].learn.seconds, 15, "the plan already goes to the Auction House")
  eq(options[3].learn.seconds, 0, "an owned recipe needs no trip")
  eq(options[4].learn.seconds, 0, "an unplaced quest stays a farming option")
end

do -- Spending a shared balance can change where the earning chain takes us.
  local core = G.start(false)
  local ns = G.ns
  local here, town, shop = { name = "Here" }, { name = "Town" }, { name = "Shop" }
  ns.Here = function() return here end
  ns.Nearest = function() return town end
  ns.SamePlace = function(a, b) return a == b end
  ns.Time.Return = function() return 80 end
  ns.Time.Detour = function(place) return 25, place.name end
  local offer = { from = "vendor", recipe = 90, place = shop, cost = 0, seconds = 5, costs = { { key = "c1", qty = 1 } } }
  local stops = { Shop = true }
  local function earn() return { gold = 0, seconds = 45, stops = stops } end
  local function have() return 0 end
  ns.Sources.Learnable = function() return { { offer = offer, learn = ns.Planner.PriceWay(offer, have, earn) } } end
  local options = ns.Recipes.Options({ lines = {} }, function(fn) return fn() end, earn, have)
  eq(options[1].learn.seconds, 50, "the chain already goes to the lesson vendor")
  ns.Planner.Learn = function() return {} end
  stops = { Elsewhere = true }
  local lessons = core.ShareLessons({}, options, {}, 0, earn, have)
  eq(lessons[1].learn.seconds, 130, "a new chain elsewhere still needs the lesson detour")
  stops = { Shop = true }
  lessons = core.ShareLessons({}, options, {}, 0, earn, have)
  eq(lessons[1].learn.seconds, 50, "a new chain at the vendor already includes travel")
  eq(offer.seconds, 5, "repricing does not change the offer")
end

-- Recipes worth learning. The game lists recipe 90, which makes Item8 from one Item2. Blizzard's data says that Item50 teaches it.
do
  local side
  local TEACHES = { 8, 0, 0, 0, 0, 0 } -- makes Item8
  local function offer(price, stock) G.goods[2] = { id = 50, price = price or 100, stock = stock or -1 } end
  local function advise(change, window)
    C = G.start(window) G.scan["8"] = 1000 G.professions = { "Tailoring" } G.requires = "Requires Tailoring (300)"
    side = "H"
    G.ns.Published.recipes = { [50] = TEACHES }
    local name, schematic = C_Spell.GetSpellName, C_TradeSkillUI.GetRecipeSchematic
    C_Spell.GetSpellName = function(id) return id == 90 and "Robe" or name(id) end
    C_TradeSkillUI.GetRecipeSchematic = function(id, ...)
      return id == 90 and { outputItemID = 8, quantityMin = 1, reagentSlotSchematics = { { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 2 } } } } } or schematic(id, ...)
    end
    GetLibQuestieDB = function() return { Support = G.zones(), Object = {},
      Item = { GetAllIds = function() return {} end, vendors = function(id) return id == 50 and { 1 } or nil end,
        npcDrops = function() end, objectDrops = function() end, questRewards = function() end },
      Npc = { name = function() return "Ann" end, friendlyToFaction = function() return side end, spawns = function() return { [10] = { { 30, 40 } } } end } } end
    G.list = { 77, 90 }
    offer()
    if change then change() end
    G.learn(G.professions[1] == "Mining" and "Smelting" or "Tailoring") plan() G.frameEnds(3) C.MakePlan() G.frameEnds(3)
    local learn = phase("learn") or phase("level")
    return learn and learn[1].learn
  end
  local l = advise() eq(l.from, "vendor", "sold by a vendor") eq(l.cost, 100, "the live merchant price")
  eq(l.gain > l.cost, true, "repays its cost") eq(l.skill, nil, "we have the skill") eq(phase("learn")[1].id, 50, "shows the recipe item") eq(C.Lines()[1].output ~= 8, true, "not planned before it is learned")
  C.PinLesson(l) eq(G.pin, nil, "no trip to a merchant we already have open")
  G.learn("Tailoring") C.MakePlan() G.frameEnds() eq(#phase("learn"), 1, "also when the profession is opened again")
  G.learned[90] = true eq(phase("learn"), nil, "gone once learned") G.learn("Tailoring") eq(OneButtonGoldCharDB.lessons[90], nil, "forgotten") eq(G.ns.Planner.Product(OneButtonGoldCharDB.recipes[90]), 8, "and known")
  advise() G.learned[90] = true C.MakePlan() G.frameEnds(3)
  eq(OneButtonGoldCharDB.lessons[90], nil, "each plan first asks the game what we know, also when it told of no new recipe")
  eq(G.ns.Planner.Product(OneButtonGoldCharDB.recipes[90]), 8, "and can make it")
  eq(advise(function() G.knownItem = 50 end), nil, "not when the item says that we know it")
  eq(OneButtonGoldCharDB.recipes[90], nil, "but it may teach another recipe of that name, so nothing is planned with it")
  l = advise(function() offer(70) end) eq(l.cost, 70, "the price we see")
  local function soldOut() offer(70, 0) end eq(advise(soldOut), nil, "not when the vendor sold out")
  l = advise(function() soldOut() G.scan["50"] = 300 end) eq(l.from, "ah", "then from the Auction House")
  l = advise(function() offer(90000) G.scan["50"] = 300 end) eq(l.from, "ah", "the Auction House is cheaper") eq(l.cost, 300, "its price there")
  eq(advise(function() offer(400) G.scan["50"] = 300 end).from, "vendor", "but not for less than the time of a purchase there is worth")
  l = advise(function() G.goods[2], G.sells, G.scan["50"] = nil, 0, 300 end) eq(l.from, "ah", "what vendors do not buy says nothing about its price") eq(l.cost, 300, "not free")
  eq(advise(function() G.goods[2] = nil end), nil, "a database listing alone is not a lesson")
  l = advise(function()
    local price = G.ns.Sources.Price
    G.ns.Sources.Price = function(id) return id == 50 and { now = 300, low = 200, median = 300, days = 9, listed = 9 } or price(id) end
    G.goods[2], G.scan["50"], G.bag[50] = nil, 300, 1
  end)
  eq(l.from, "bags", "one we have") eq(l.cost, G.ns.Planner.Net(200), "costs what we count on when selling it, as for materials, not the price of a dear day")
  eq(advise(function() G.goods[2] = nil OneButtonGoldDB.vendor[50] = { price = 70, who = "Ann" } end), nil, "old inventory is not a live offer")
  l = advise(function() G.ns.Published.recipes[100] = TEACHES G.goods[2] = nil G.scan["50"], G.scan["100"] = 300, 200 end) eq(l.cost, 200, "the cheaper of two items that teach it")
  eq(advise(function() G.goods[2] = nil G.scan["50"] = 1e8 end), nil, "does not repay its cost")
  l = advise(function() G.requires = "Requires Tailoring (301)" end) eq(l.skill, 301, "worth more skill") eq(l.prof, "Tailoring", "of this profession") eq(phase("learn"), nil, "not to learn yet")
  for _, mode in ipairs({ "leveler", "learner" }) do
    OneButtonGoldCharDB.mode = mode eq(phase("level"), nil, "not listed for a " .. mode)
  end
  eq(advise(function() G.requires = "Requires Cooking (1)" end), nil, "not our profession")
  eq(advise(function() G.ns.Published.recipes[50] = nil end), nil, "not a recipe item")
  eq(advise(function() OneButtonGoldDB.never.r90 = true end), nil, "never suggest")
  eq(advise(function() C_TooltipInfo.GetItemByID = function() end end), nil, "still loading") eq(G.ns.Sources.loading, true, "asked again")
  do -- the game builds a tooltip at each look, and a world drop has hundreds of places
    local built, looks = 0, 0
    local function count(missing)
      built, looks = 0, 0
      advise(function()
        G.goods[2] = nil
        local tip, ways = C_TooltipInfo.GetItemByID, G.ns.Sources.Ways
        local mob = { continent = 1, at = { x = 2000, y = 2000 } }
        C_TooltipInfo.GetItemByID = function(id) if id == 50 then built = built + 1 end if id ~= missing then return tip(id) end end
        G.ns.Sources.Ways = function(id, ...)
          local found = ways(id, ...)
          if id == 90 then
            looks = looks + 1
            for i = 1, 300 do found[#found + 1] = { from = "drop", item = 50, recipe = 90, prof = "Tailoring", cost = 0, seconds = 9, place = mob, title = "Mob", stop = "dropMob" .. i } end
          end
          return found
        end
        if missing == 51 then
          OneButtonGoldDB.vendor[51] = { price = 9 }
          local sellable = G.ns.Sources.BagItems
          G.ns.Sources.BagItems = function() G.ns.Sources.loading = true return sellable() end -- something else never loads
        end
      end)
      for _ = 1, 25 do G.retry() G.frameEnds() end
    end
    count() eq(built > 0 and built < 30, true, "not once for each place: " .. built)
    local once = looks
    count(51) eq(looks, once, "nor again for a recipe that is read, while something else still loads")
    count(50) eq(looks > once, true, "but again for one that still loads itself")
  end
  do -- QuestieDB has changed: shown, and the plan still works
    local errors = 0
    eq(advise(function()
      local lib = GetLibQuestieDB() lib.Item.vendors = function() error("changed") end
      GetLibQuestieDB, CallErrorHandler = function() return lib end, function() errors = errors + 1 end
    end).cost, 100, "what the merchant here sells needs no library")
    eq(#C.Lines() > 0, true, "the plan still works") eq(errors, 1, "the error is shown once")
  end
  local function currencyLesson(held, cost, standing)
    G.goods[2] = nil
    C_CurrencyInfo.GetCurrencyInfo = function() return { quantity = held or 0, maxQuantity = 0 } end
    ATTC = { HeaderConstants = { VENDORS = -1 }, GetRawFieldContainer = function() return {} end, GetRawField = function(field, id)
      if field == "recipeID" and id == 90 then
        local npc = { npcID = 1, parent = { headerID = -1 } }
        return { { itemID = 50, parent = npc, cost = cost or { { "c", 12, 5 } }, minReputation = standing } }
      end
    end }
    local exchanges = G.ns.Exchanges
    exchanges.Ready, exchanges.Missing = function() return true end, function() end
    exchanges.Add({ id = "u51", by = { use = 51 }, takes = { { { key = "i51", qty = 1 } } },
      gives = { { key = "c12", qty = 5 } } })
    G.scan["51"] = 30
  end
  do -- AllTheThings can take longer to load than a plan looks
    local ready
    advise(function()
      G.goods[2].id = 50
      local npc = { npcID = 1, parent = { headerID = -1 } }
      GetLibQuestieDB, G.ns.Published.recipes = nil, nil
      ATTC = { HeaderConstants = { VENDORS = -1 }, GetRawFieldContainer = function() return {} end, GetRelativeField = function() end,
        AddEventHandlerOnce = function(_, fn) ready = fn end,
        GetRawField = function(field, id) return field == "recipeID" and id == 90 and { { itemID = 50, parent = npc } } or nil end }
      assert(loadfile(G.path("src/Addons/AllTheThings.lua")))("OneButtonGold", G.ns) -- it listens from its start
    end)
    for _ = 1, 40 do G.retry() G.frameEnds() end
    eq(phase("learn"), nil, "nothing is known while it loads")
    local made = G.ns.char.plan
    ready() G.second() for _ = 1, 4 do G.frameEnds() end
    eq(phase("learn") and phase("learn")[1].learn.from, "vendor", "the lessons follow once it has loaded")
    eq(G.ns.char.plan, made, "without a new plan")
    ATTC = nil
  end
  do -- something else that loads for long, here the tooltip of the recipe item
    local there, looks
    local function wait(change)
      there = false
      advise(function()
        if change then change() else G.goods[2] = nil G.scan["50"] = 300 end
        local tip, learnable = C_TooltipInfo.GetItemByID, G.ns.Sources.Learnable
        C_TooltipInfo.GetItemByID = function(id) if id ~= 50 or there then return tip(id) end end
        G.ns.Sources.Learnable = function(...) looks = looks + 1 return learnable(...) end
        looks = 0
      end)
      for _ = 1, 50 do G.retry() G.frameEnds() end
      eq(phase("learn"), nil, "not known yet") looks = 0
    end
    local function later() G.second() for _ = 1, 4 do G.frameEnds() end end
    wait() there = true later() eq(phase("learn") ~= nil, true, "found later") looks = 0 later() eq(looks, 0, "then it stops looking")
    wait(currencyLesson) there = true later() eq(phase("learn") ~= nil, true, "also when exchange facts are ready")
    wait() there = true C.MakePlan() for _ = 1, 4 do G.frameEnds() end looks = 0 later() eq(looks, 0, "the look of an old plan ends with it")
    wait() there = true
    local planning = C.Planning
    C.Planning = function() return true end later() eq(looks, 0, "not while a plan is made")
    C.Planning = planning later() eq(phase("learn") ~= nil, true, "but after it")
    wait()
    local W, Src, asked = G.ns.Recipes, G.ns.Sources, 0
    local options, unread = W.Options, Src.UnreadProfession
    local function finish() for _ = 1, 5000 do if not C.Planning() then break end G.frameEnds() end G.lag = 0 G.frameEnds(4) end
    W.Options = function(...) asked = asked + 1 return options(...) end
    local function frames(before)
      G.lag = 6 before() C.MakePlan() eq(C.Planning(), true, "a plan is being made")
      local from = G.turn
      for _ = 1, 5000 do if not C.Planning() then break end G.frameEnds() end
      local took = G.turn - from
      finish() return took
    end
    local alone = frames(function() end)
    eq(frames(C.RefreshLessons) <= alone + 1, true, "a look that goes on takes no more than the frame of the click")
    G.lag = 6 C.MakePlan() asked = 0 Src.UnreadProfession = function() return true end
    C.MakePlan() Src.UnreadProfession = unread finish()
    eq(asked, 1, "and by itself when that plan never comes")
    W.Options = options
    wait() for _ = 1, 20 do C.RefreshLessons() for _ = 1, 30 do G.retry() G.frameEnds() end end
    local longest, waits = 0, 0
    for _, timer in ipairs(G.tickers) do
      if not timer.dead then
        longest = math.max(longest, timer.every)
        if timer.every >= G.ns.ANSWER then waits = waits + 1 end
      end
    end
    eq(waits, 1, "refresh replaces the loading timer instead of leaving old retries behind")
    eq(longest <= 300, true, "it waits for minutes at most, not " .. longest)
  end
  l = advise(currencyLesson)
  eq(l and l.cost, 30, "a currency recipe costs the gold needed to earn its price")
  do -- A closed currency way can change what the remaining lessons cost.
    local src, looks = G.ns.Sources, 0
    local look = src.Learnable
    src.Learnable = function(...) looks = looks + 1 return look(...) end
    G.ns.Recipes.Skip(l, "Not for sale there") G.frameEnds(3)
    eq(looks, 1, "closing a currency way reprices the remaining ways")
    eq(phase("learn"), nil, "the priced currency lesson is gone")
  end
  for _, what in ipairs({ "tooltip", "facts" }) do -- what loads again, as after a reload, says nothing about the delivery we chose
    l = advise(currencyLesson)
    local ns, tip, loads = G.ns, C_TooltipInfo.GetItemByID, true
    ns.Deliveries.Choose(l) eq(ns.KeptAside(51), 1, "its goods are kept aside")
    if what == "facts" then ns.Exchanges.Ready = function() return not loads end
    else C_TooltipInfo.GetItemByID = function(id) if id ~= 50 or not loads then return tip(id) end end end
    C.RefreshLessons() for _ = 1, 30 do G.retry() G.frameEnds() end
    eq(ns.KeptAside(51), 1, "also while this loads: " .. what) eq(ns.char.deliveryEnd, nil, "and it is not skipped")
    loads = false G.second() for _ = 1, 4 do G.frameEnds() end
    eq(phase("learn") and phase("learn")[1].learn.chain ~= nil, true, "the lesson is back by itself") eq(ns.KeptAside(51), 1, "with its delivery")
  end
  l = advise(function()
    currencyLesson(nil, { { "i", 51, 1 } })
    G.bank[51] = 1
  end)
  eq(l, nil, "a Market lesson cannot pay directly from the bank")
  eq(G.ns.Lesson.Away(), nil, "bank-only payment does not prompt a merchant trip")
  G.bank[51], G.ns.char.mail[51] = nil, 1
  C.RefreshLessons()
  G.frameEnds(4)
  eq(phase("learn"), nil, "a Market lesson cannot pay directly from the mail either")
  eq(G.ns.Lesson.Away(), nil, "mail-only payment does not prompt a merchant trip")
  G.ns.char.mail[51], G.bag[51] = nil, 1
  C.RefreshLessons()
  G.frameEnds(4)
  eq(phase("learn")[1].learn.cost, 0, "moving the payment into bags opens the same lesson")
  l = advise(function() currencyLesson() G.bank[51] = 1 end)
  eq(l and l.chain and l.chain.gold, 0, "bank stock still supplies a delivery chain input")
  eq(l.chain.steps[1].id, "u51", "the chain uses the exchange that takes Item51")
  eq(next(l.chain.buys), nil, "the chain does not buy the banked input")
  l = advise(function()
    currencyLesson(nil, { { "g", 10 } }, { 7, 100 })
    C_Reputation.GetFactionDataByID = function() return { currentStanding = 80 } end
    G.ns.Exchanges.Add({ id = "u52", by = { use = 52 }, takes = { { { key = "i51", qty = 1 } } }, gives = { { key = "f7", qty = 20 } } })
  end)
  eq(l and l.cost, 40, "standing-only lessons use the known price and earning cost without a visit")
  do
    local function gated(delivery, skill, unknown, window)
      return advise(function()
        currencyLesson(5, nil, { 7, 100 })
        C_CurrencyInfo.GetCurrencyInfo = function() return { name = "Test Points", quantity = 5, maxQuantity = 0 } end
        C_Reputation.GetFactionDataByID = function() return { name = "Test Faction", currentStanding = not unknown and 80 or nil } end
        if skill then G.requires = "Requires Tailoring (301)" end
        if delivery then
          G.ns.Exchanges.Add({ id = "u52", by = { use = 52 }, takes = { { { key = "i51", qty = 1 } } }, gives = { { key = "f7", qty = 20 } } })
        end
      end, window)
    end
    local earned = gated(true)
    eq(earned and earned.chain.gold, 30, "a delivery opens Worth getting")
    eq(phase("farm"), nil, "a priced standing is not for farming")
    eq(G.ns.Lesson.Away(true).learnWay, earned, "the button can start the delivery")
    eq(gated(false, true, false, true), nil, "a standing we cannot earn is not an errand at any skill")
    local farm = phase("farm")[1].learn
    eq(farm.skill, 301, "a farm way remembers its skill and standing")
    do
      local all, ready = G.ns.Recipes.All, CopyTable(farm, true)
      ready.farm, ready.skill = nil, nil
      G.ns.Recipes.All = function() return { farm, ready } end
      local items
      for _, p in ipairs(C.Phases()) do if p.label == "Worth getting" then items = p.items end end
      eq(#items, 2, "one section for both") eq(items[1].learn, ready, "what we can get now first") eq(items[2].learn, farm, "what to farm last")
      G.ns.Recipes.All = all
    end
    G.rank = 301 G.fire("SKILL_LINES_CHANGED")
    eq(farm.needs.skill, nil, "the skill key is gone too")
    eq(G.ns.Planner.OnlyBalanceNeeds(farm), true, "only the keyed standing remains")
    eq(next(G.ns.Planner.Claims(farm, G.ns.Sources.Have)), nil, "no claim on the held currency")
    eq(G.ns.Planner.WayGold(farm), math.huge, "the missing standing does not make the way free")
    eq(G.ns.Lesson.Away(true), nil, "a farm way gives the button no trip")
    eq(G.ns.Lesson.Here(), nil, "a farm way cannot buy")
    eq(farm.chain, nil, "a farm way does not ask for a delivery")
    G.ns.char.deliveryOwner = { recipe = farm.recipe, stop = farm.stop }
    G.ns.Deliveries.Adopted({ farm })
    eq(G.ns.char.deliveryOwner, nil, "a farm way releases an old lesson delivery")
    local route = G.ns.Planner.Route({ { id = farm.recipe, ways = { farm } } }, {
      wage = 0, pause = function() end, far = function() return 0 end, have = G.ns.Sources.Have,
      earn = function() error("a farm way must not be quoted") end,
    })
    eq(#route.stops, 0, "a farm way gives the route no trip")
    local data
    for _, d in ipairs(G.ns.UI.PlanRows("learn")) do if d.item and d.item.learn == farm then data = d break end end
    G.has(assert(data).note, "5 Test Points")
    local row, font = G.frame(), G.frame()
    row.data, row.note, row.lead, row.GetFontString = data, font, G.frame(), function() return font end
    GameTooltip.lines = {} G.ns.UI.RowTooltip(row)
    local tip = table.concat(GameTooltip.lines, "\n")
    G.has(tip, "5 Test Points") G.has(tip, "100 standing with Test Faction")
    eq(tip:find("c12", 1, true), nil, "no currency key in the tooltip")
    eq(tip:find("f7", 1, true), nil, "no standing key in the tooltip")
    eq(gated(true, false, true), nil, "an unknown standing cannot be priced even with a delivery")
    eq(G.ns.Planner.WayGold(phase("farm")[1].learn), math.huge, "unknown standing is not free")
  end
  l = advise(function()
    currencyLesson(5)
    G.items[105], G.scan["105"] = true, 100000
    G.ns.Exchanges.Add({ id = "v105:1", by = { vendor = { 1 }, item = 105 }, place = { 1 },
      takes = { { { key = "c12", qty = 5 } } }, gives = { { key = "i105", qty = 1 } } })
  end)
  eq(l and l.cost, 0, "the more valuable recipe has first use of the held points")
  local resale = G.ns.Line(105)
  eq(resale and resale.unitCost, 30, "the competing resale must now earn its points")
  ATTC = nil
  -- What a trainer teaches is known once the player was there. It competes with the items by the same rule.
  local function train(service, change)
    return advise(function()
      service.name, G.services = service.name or "Robe", { service } if change then change() end
      G.learn("Tailoring") G.map, G.npc = 1, "Creature-0-0-0-0-9-0" G.fire("TRAINER_SHOW") G.frameEnds()
    end)
  end
  l = train({ cost = 40, skill = 200 }) eq(l.from, "trainer", "cheaper than the vendor") eq(l.cost, 40, "his price") eq(l.who, "Trader Bob", "by name") eq(l.skill, nil, "we have the skill")
  eq(G.filters.unavailable, true, "what we cannot learn yet is listed too") eq(phase("learn")[1].id, 8, "shows what it makes") eq(phase("learn")[1].name, "Recipe: Robe", "but says that it is the recipe")
  G.pin = nil C.PinLesson(l) eq(G.pin ~= nil, true, "marks the trainer")
  eq(train({ cost = 400, skill = 200 }).from, "vendor", "the vendor is cheaper")
  l = train({ cost = 400, skill = 200 }, function() G.requires = "Requires Tailoring (301)" end) eq(l.from, "trainer", "dearer, but we can learn it now")
  l = train({ cost = 1, skill = 310 }, function() offer(1e8) end) eq(l.skill, 310, "what we can learn now is too dear, but not later")
  local function alone() GetLibQuestieDB, G.ns.Published.recipes = nil, nil end
  eq(train({ cost = 40, skill = 200 }, alone).from, "trainer", "without QuestieDB too")
  l = train({ cost = 40, skill = 310 }, alone) eq(l.skill, 310, "needs more skill") eq(phase("learn"), nil, "not to learn yet")
  eq(train({ cost = 40, skill = 200, level = 61 }, alone), nil, "not at our level") eq(train({ cost = 40, skill = 200, ability = "Tribal" }, alone), nil, "nor without the specialization")
  eq(train({ cost = 40, skill = 200, kind = "used" }, alone), nil, "known already") eq(train({ name = "Hat", cost = 40, skill = 200 }, alone), nil, "another recipe")
  eq(train({ cost = 40, kind = "unavailable" }, alone), nil, "refused without a reason") eq(train({ cost = 40 }, alone).cost, 40, "asks for no skill")
  eq(train({ cost = 40, skill = 200 }, function() alone() G.trainer = 0 end), nil, "a class trainer teaches none") eq(next(OneButtonGoldCharDB.taught), nil, "nor is he read")
  eq(train({ cost = 40, skill = 200 }, function()
    alone() local name = C_Spell.GetSpellName C_Spell.GetSpellName = function(id) return id == 91 and "Robe" or name(id) end G.list = { 77, 90, 91 }
  end), nil, "two recipes with this name")
  eq(train({ cost = 1e8, skill = 200 }, alone), nil, "does not repay its cost")
  -- AllTheThings knows who teaches what, before any visit. QuestieDB knows where they stand. Neither knows the price.
  local function known(change)
    return advise(function()
      G.ns.Published.recipes[50] = nil -- no recipe item
      local rank = { recipeID = 3908, rank = 1 }
      local list = { symselector = 7, type = "sr", headerID = 3908 } local header = { parent = list } local r = { recipeID = 90, learnedAt = 200, parent = header }
      list.g = { rank, header }
      local fields = { recipeID = { [90] = { { recipeID = 90, parent = {} }, r } }, symselectorRef = { [7] = { { npcID = 1 } } } }
      ATTC = { GetRawField = function(f, id) return fields[f] and fields[f][id] end, GetRawFieldContainer = function(f) return fields[f] end }
      if change then change(r, list, fields) end
    end)
  end
  l = known() eq(l.from, "trainer", "known without a visit") eq(l.ask, true, "but not his price") eq(l.worth > 0, true, "so what it is worth") G.pin = nil C.PinLesson(l) eq(G.pin.x, 0.3, "marks him")
  eq(known(function(r) r.learnedAt = 310 end).skill, 310, "needs more skill") eq(known(function() side = "A" end), nil, "only on the other side")
  eq(known(function(_, list) list.g = {} end), nil, "a specialization we lack") eq(known(function(_, list) list.g = {} G.learned[3908] = true end).from, "trainer", "or have")
  eq(known(function(_, list) list.g, list.type, list.headerID = {}, nil, -838 end).from, "trainer", "a list of its own")
  eq(known(function(_, list) list.symselector = nil end), nil, "no trainer has it") eq(known(function(_, _, fields) fields.recipeID = nil end), nil, "not loaded yet") eq(G.ns.Sources.loading, true, "asked again")
  eq(known(function() ATTC = {} end), nil, "it has changed")
  local refs known(function(_, _, fields) refs = fields.symselectorRef[7] refs[1] = nil end) eq(G.ns.TaughtBy(90), nil, "AllTheThings still fills its lists")
  refs[1] = { npcID = 1 } eq(#G.ns.TaughtBy(90).who, 1, "a trainer that comes later counts too")
  eq(known(function() G.ns.Published.recipes[50] = TEACHES end).from, "vendor", "a known price comes first") eq(known(function() G.ns.Published.recipes[50] = TEACHES offer(1e8) end).ask, true, "unless it is too dear")
  local function visited(service) return known(function()
    service.name, G.services = "Robe", { service } G.learn("Tailoring") G.fire("TRAINER_SHOW") G.frameEnds()
  end) end
  l = visited({ cost = 40, skill = 200 }) eq(l.cost, 40, "his own price, once there") eq(l.ask, nil, "is known") eq(visited({ cost = 40, skill = 200, ability = "Tribal" }), nil, "and so is his refusal")
  ATTC = nil
  -- The button leads there, learns by a click, and plans with it. The same for every source and profile.
  local text = S.text
  local function replanned() G.frameEnds(2) for _, line in ipairs(C.Lines()) do if line.output == 8 then return true end end return false end
  for _, mode in ipairs({ "earner", "crafter", "leveler" }) do
    train({ cost = 40, skill = 200, recipe = 90 }, function()
      OneButtonGoldCharDB.mode = mode
      if mode == "leveler" then G.rank, G.cap, G.skill = 200, 300, { color = 0 } end -- it only learns what gives skill
    end)
    G.fire("TRAINER_CLOSED") G.fire("MERCHANT_CLOSED")
    G.has(text(), "Learn Robe from Trader Bob") local gold = G.gold
    G.fire("TRAINER_SHOW") G.frameEnds() eq(text(), "Learn Robe, 40c", "his price") eq(G.gold, gold, "never by itself")
    C.Run() eq(G.gold, gold - 40, "one click") eq(S.entry("learned").copper, -40, "in the log") eq(replanned(), true, mode .. ": planned with it")
  end
  train({ cost = 40, skill = 200, recipe = 90 })
  G.fire("MERCHANT_CLOSED")
  local complete, requests = BuyTrainerService, 0
  BuyTrainerService = function() requests = requests + 1 end -- click sent, reply still pending
  C.Run() C.Run() eq(requests, 1, "a double click cannot send a second request for the same lesson")
  eq(text(), "Learning Robe...", "waiting for the game's reply")
  G.clock = G.clock + G.ns.ANSWER eq(text(), "Learn Robe, 40c", "a request that got no reply can be tried again")
  C.Run() eq(requests, 2, "manual retry")
  G.fire("TRAINER_CLOSED") complete(1)
  eq(S.entry("learned").copper, -40, "the game's reply still carries its cost after closing the trainer")
  train({ cost = 40, skill = 200, recipe = 90 }) G.services[1].cost = 1e8 G.fire("TRAINER_UPDATE") G.frameEnds()
  eq(text():find("Robe"), nil, "not for more than it is worth") G.fire("TRAINER_CLOSED") eq(text():find("Robe"), nil, "nor back to him")
  known() G.fire("MERCHANT_CLOSED") G.has(text(), "Learn Robe from Ann") G.has(C.NextStep().about, "Only the trainer tells")
  UnitName = function() return "Ann" end G.services = { { name = "Hat", cost = 1, skill = 1 } } G.fire("TRAINER_SHOW") G.frameEnds() G.fire("TRAINER_CLOSED")
  eq(text():find("Robe"), nil, "he does not teach it after all") UnitName = function() return "Trader Bob" end ATTC = nil
  -- A vendor: buy it, then use it.
  local function vendor(price)
    advise(function() G.goods[2], G.bag[2] = nil, 100 end) G.fire("MERCHANT_CLOSED")
    eq(text():find("Robe"), nil, "no trip for a database listing")
    local current = OneButtonGoldCharDB.plan
    G.fire("MERCHANT_SHOW") eq(text():find("Robe"), nil, "no offer before the inventory update")
    offer(price) G.fire("MERCHANT_UPDATE")
    eq(OneButtonGoldCharDB.plan, current, "a live recipe offer does not restart the plan")
  end
  vendor(100) local gold = G.gold eq(text(), "Buy Item50, 100c", "his recipe") C.Run() eq(G.gold, gold - 100, "one click") eq(G.bag[50], 1, "bought once")
  eq(G.ns.LeftOver()[1], nil, "not left over") G.has(text(), "Close this window") eq(C.NextStep().item, nil, "a vendor would buy it") eq(OneButtonGoldCharDB.plan.counted, nil, "the plan is not begun by it")
  G.fire("MERCHANT_CLOSED") eq(C.NextStep().item, 50, "then use it") eq(text(), "Learn Robe", "by name")
  C.MakePlan() G.frameEnds(3) eq(C.NextStep().item, 50, "a new plan still wants it")
  G.bag[50], G.learned[90] = nil, true G.fire("NEW_RECIPE_LEARNED", 90) eq(replanned(), true, "planned with it")
  vendor(1e8) eq(text():find("Robe") or text():find("Item50"), nil, "too dear") G.fire("MERCHANT_CLOSED") eq(text():find("Robe"), nil, "nor back to him")
  advise(function() G.map, G.npc, G.scan["50"] = 1, "Creature-0-0-0-0-9-0", 300 end)
  G.fire("MERCHANT_CLOSED") G.frameEnds()
  G.has(text(), "Buy the recipe for Robe from Trader Bob")
  do -- A known purchase that cannot fit should not send us to the merchant.
    local ns, limit = G.ns, G.ns.char.limit
    ns.Pay(50, 200)
    C.SetLimit(ns.AtWork() + 150) -- the 100c quote fits, but the recorded 200c cost floor does not
    eq(G.ns.Lesson.Away(), nil, "no trip when there is no room under the gold-at-work limit")
    ns.ForgetPaid(50)
    C.SetLimit(limit)
    G.has(G.ns.Lesson.Away().text, "Buy the recipe for Robe from Trader Bob")
  end
  G.gossip = { { icon = 132060, status = 0, orderIndex = 1 } }
  G.fire("GOSSIP_SHOW") eq(G.selectedGossip, 1, "opens the planned recipe merchant too") eq(G.bag[50], 1, "and buys what we came for") G.bag[50] = nil
  G.fire("MERCHANT_CLOSED") G.frameEnds()
  l = phase("learn")[1].learn
  eq(l.seconds > 0, true, "charges for the trip")
  G.pin = nil C.PinLesson(l) eq(G.pin ~= nil, true, "marks the observed merchant")
  G.place = { 30, 40, 0, 1 } -- closer to the seller listed by QuestieDB than to the one we saw
  G.ns.Sources.Close(l, "Not for sale there")
  for _, o in ipairs(G.ns.Sources.Learnable(G.ns.Line)) do
    eq(o.learn.from, "ah", "only the Auction House remains when the observed merchant way is closed")
  end
  G.place = { 0, 0, 0, 1 }
  G.goods[2] = nil G.meetMerchant() G.frameEnds()
  eq(text():find("Robe"), nil, "does not route back for a recipe no longer listed")
  G.pin = nil C.PinLesson(l) eq(G.pin, nil, "does not mark a stale recipe route")
  eq(phase("learn")[1].learn.from, "ah", "uses the Auction House instead")
  OneButtonGoldCharDB.scanned = OneButtonGoldCharDB.scanned + 1
  offer() G.meetMerchant() G.frameEnds()
  eq(phase("learn")[1].learn.title, "Trader Bob", "restocking restores the merchant route")
  offer(100, 0) G.meetMerchant() G.frameEnds()
  eq(phase("learn")[1].learn.from, "ah", "also reconsiders the source when stock reaches zero")
  -- The limits hold by themselves too, not only because a dearer offer changes the advice.
  vendor(100) local worth = phase("learn")[1].learn
  eq(G.ns.Merchant.Lesson(50, 99), nil, "never above the limit it is given") eq(G.ns.Merchant.Lesson(50, 100) ~= nil, true, "at the limit it is")
  worth.worth = 1e6 C.SetLimit(G.ns.AtWork() + 99) eq(text():find("Item50"), nil, "nor for more than the budget has") C.SetLimit(G.ns.AtWork() + 100) eq(text(), "Buy Item50, 100c", "with room for it") C.SetLimit(nil)
  -- Chosen for another profile, while the plan has work in progress: the next plan tells again what is worth learning.
  vendor(100) OneButtonGoldCharDB.plan.counted = true C.SetProfile("leveler") eq(#(OneButtonGoldCharDB.learn or {}), 0, "advice for the old profile is gone")
  vendor(100) C.Run() OneButtonGoldCharDB.plan.counted = true for prof in pairs(OneButtonGoldCharDB.read) do OneButtonGoldCharDB.read[prof] = "1/75" end -- the next plan waits for its colors
  C.SetProfile("leveler") eq(G.ns.Recipes.Teaches(50), true, "but not that for a recipe already bought")
  advise() G.slots = 0 eq(text():find("Robe"), nil, "not with full bags") G.slots = 1000
  local lesson = phase("learn")[1].learn G.ns.Recipes.Skip(lesson) eq(phase("learn"), nil, "skipped this time") G.ns.Recipes.Refresh() G.frameEnds() eq(phase("learn"), nil, "also when the list is made again for this plan")
  advise() G.fire("MERCHANT_CLOSED") OneButtonGoldCharDB.plan.counted = true eq(text():find("Robe"), nil, "a plan that was begun goes first")
  do -- unless the lesson is worth more than all of that plan, wherever it comes from
    local function begun(mode)
      train({ cost = 40, skill = 200, recipe = 90 }, function()
        OneButtonGoldCharDB.mode = mode
        if mode == "leveler" then G.rank, G.cap, G.skill = 200, 300, { color = 0 } end
      end)
      G.fire("TRAINER_CLOSED") G.fire("MERCHANT_CLOSED")
      local plan, learn = OneButtonGoldCharDB.plan, phase("learn")[1].learn
      plan.counted = true
      return plan, learn
    end
    for _, mode in ipairs({ "earner", "leveler" }) do
      local plan, learn = begun(mode)
      plan.value = learn.worth eq(text():find("Robe"), nil, mode .. ": not for as much as the plan brings")
      plan.value = learn.worth - 1 G.has(text(), "Learn Robe from Trader Bob")
      G.ns.Craft.Busy = function() return true end eq(text():find("Robe"), nil, mode .. ": crafts that run are finished first")
      G.ns.Craft.Busy = function() return false end
      C.SkipStep(C.NextStep()) eq(text():find("Robe"), nil, mode .. ": skipped, the plan goes on")
    end
    local plan, learn = begun("earner") plan.value = learn.worth - 1
    G.fire("TRAINER_SHOW") G.frameEnds() eq(text(), "Learn Robe, 40c", "learned there") C.Run() G.fire("TRAINER_CLOSED")
    G.learn("Tailoring") G.frameEnds(3) eq(OneButtonGoldCharDB.plan ~= plan, true, "opening the profession to go on makes a new plan")
    eq(replanned(), true, "with what was learned")
  end
  -- The Auction House sells the item one by one.
  local function auction(price, listings)
    advise(function() G.goods[2] = nil G.scan["50"], G.items[50] = 300, true end) G.fire("MERCHANT_CLOSED")
    G.market[50] = listings or { { price, 1 } } G.fire("AUCTION_HOUSE_SHOW") for _ = 1, 3 do G.second() G.frameEnds() end
    text() G.results(50)
  end
  auction(300) eq(text(), "Buy 1 Item50, 300c", "at today's price") G.bid = nil C.Run() eq(G.bid[1], 5001, "that auction") eq(G.bid[2], 300, "at that price") G.has(text(), "Buying 1 Item50")
  G.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 5002) G.has(text(), "Buying 1 Item50", "a different auction does not answer this purchase")
  G.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 5001) eq(OneButtonGoldCharDB.mail[50], 1, "comes by mail") G.fire("AUCTION_HOUSE_CLOSED") G.has(text(), "Get Item50 at a mailbox")
  auction(300) C.Run() G.has(text(), "Buying 1 Item50")
  G.clock = G.clock + 31 -- the cached recipe price expired before the close
  local button, searches = nil, #G.searches
  G.ns.UI = { Refresh = function() button = text() end }
  G.fire("AUCTION_HOUSE_CLOSED")
  eq(#G.searches, searches, "closing a pending bid sends no new recipe search")
  eq(button:find("Buying 1 Item50", 1, true), nil, "the button moves on from the closed auction")
  auction(300)
  local looks, openLooks = 0, 0
  G.ns.UI = { Refresh = function()
    looks = looks + 1
    if G.ns.at.ah then openLooks = openLooks + 1 end
  end }
  G.fire("AUCTION_HOUSE_CLOSED")
  eq(looks, 1, "one redraw when closing without a bid")
  eq(openLooks, 0, "which does not treat the closing Auction House as open")
  for _, event in ipairs({ "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_CLOSED" }) do
    auction(300) C.Run() G.has(text(), "Buying 1 Item50")
    button = nil
    G.ns.UI = { Refresh = function() button = text() end }
    G.fire(event, event == "AUCTION_HOUSE_SHOW_ERROR" and Enum.AuctionHouseError.DatabaseError or 5001)
    eq(button:find("Buying 1 Item50", 1, true), nil, event .. " ends the wait on the button")
    if event == "AUCTION_HOUSE_CLOSED" then
      G.ns.UI = nil G.fire("AUCTION_HOUSE_SHOW")
      local step = G.ns.Lesson.Here()
      eq(step and step.text:find("Buying 1 Item50", 1, true), nil, "reopening does not bring back the pending bid")
    end
  end
  auction(300) C.Run() button = nil G.ns.UI = { Refresh = function() button = text() end }
  G.clock = G.clock + G.ns.ANSWER for _, t in ipairs({ unpack(G.tickers) }) do if not t.dead and t.every == G.ns.ANSWER then t.f(t) end end G.frameEnds()
  eq(button and button:find("Buying 1 Item50", 1, true), nil, "no answer: the button moves on") eq(button ~= nil, true, "by itself") G.ns.UI = nil
  auction(1e8) eq(text():find("Item50"), nil, "too dear now")
  do -- Then only that way goes: the others are not looked for again.
    advise(function() offer(90000) G.scan["50"], G.items[50] = 300, true end)
    local Src, looks = G.ns.Sources, 0
    local look = Src.Learnable
    Src.Learnable = function(...) looks = looks + 1 return look(...) end
    local first = phase("learn")[1].learn eq(first.from, "ah", "the cheapest way")
    G.ns.Recipes.Skip(first, "Gone from the Auction House, or dearer") G.frameEnds(3)
    eq(phase("learn")[1].learn.from, "vendor", "the next way to the same recipe") eq(looks, 0, "without a whole new look")
    G.ns.Recipes.Refresh() G.frameEnds(3) eq(looks, 1, "anything else that changes takes one")
    eq(phase("learn")[1].learn.from, "vendor", "which finds the same")
  end
  auction(300) G.ns.Core.Short = function() return "cap" end -- as when a dearer copy raises what those we own count for
  eq(text():find("Item50"), nil, "no room under the limit on gold at work") eq(#phase("learn"), 1, "but it stays worth getting")
  -- The game shows equal listings as one, with how many there are.
  auction(300, { { 300, 3 } }) eq(text(), "Buy 1 Item50, 300c", "one of several at the same price")
  auction(300, { { 290, 2, true }, { 300, 3 }, { 310, 1 } }) eq(text(), "Buy 1 Item50, 300c", "the cheapest that is not our own, not a dearer single one")
  G.bid = nil C.Run() eq(G.bid[1], 5002, "that auction") eq(G.bid[2], 300, "at the price of one")
  auction(300, { { 290, 2, true } }) eq(text():find("Buy 1 Item50"), nil, "never our own")
  -- The Leveler profile gets it for its skill, by the same rule. Points before the skill it needs do not count.
  local function leveler(skill, cap)
    return train({ cost = 40, skill = skill }, function() alone() G.rank, G.cap, G.skill = 200, cap, { color = 0 } OneButtonGoldCharDB.mode = "leveler" end)
  end
  l = leveler(200, 100000) eq(l.points > 0, true, "for its skill")
  eq(select(3, G.ns.Sources.Points()({ prof = "Tailoring", points = 1, grey = 240, learn = { skill = 230 } })), 10, "only the points after it can be learned")
  eq(leveler(200, 200), nil, "not just for its gold")
  -- One that waits for more skill can be learned as soon as we have it, while the plan stays.
  eq(leveler(210, 100000), nil, "not listed before we have the skill") eq(G.ns.Recipes.Found()[1].skill, 210, "waits for skill") G.fire("TRAINER_CLOSED") G.fire("MERCHANT_CLOSED")
  G.rank = 209 G.fire("SKILL_LINES_CHANGED") eq(phase("learn"), nil, "one point short") eq(text():find("Robe"), nil, "so no trip yet")
  local kept = OneButtonGoldCharDB.plan G.rank = 210 G.fire("SKILL_LINES_CHANGED")
  eq(OneButtonGoldCharDB.plan, kept, "the same plan") eq(phase("learn")[1].learn.recipe, 90, "now it can be learned") G.has(text(), "Learn Robe from Trader Bob")
  -- It finds a recipe by the same ways as a collector: here one that only drops, as AllTheThings and ForeverDB tell.
  local function dropped(chance, looted)
    return advise(function()
      G.goods[2], G.requires = nil, "Requires Tailoring (200)" G.rank, G.cap, G.skill = 200, 100000, { color = 0 } OneButtonGoldCharDB.mode = "leveler"
      G.allTheThings({ [90] = { { itemID = 50, cr = 12, parent = {} } } })
      ForeverDBAPI = { GetDrops = function(id) return id == 50 and { { source = "c12", chance = chance, looted = looted } } or {} end }
    end)
  end
  l = dropped(0.5, 500) eq(l and l.from, "drop", "from a creature") eq(l.points > 0, true, "for its skill") eq(l.seconds > 2 * G.ns.Time.KILL, true, "its kills and the trip are paid")
  G.fire("MERCHANT_CLOSED") G.has(text(), "Get Robe from Ann") G.has(C.NextStep().about, "50% chance")
  G.bag[50] = 1 eq(C.NextStep().item, 50, "looted: use it") G.bag[50] = nil
  eq(dropped(0.5, 2), nil, "two bodies tell nothing: left to a collector") eq(dropped(1e-9, 500), nil, "too many kills to be worth it")
  l = advise(function() G.goods[2], G.scan["50"] = nil, 300 end) eq(l.from, "ah", "the Auction House when it is on sale there: no hunt")
  eq(phase("farm"), nil, "nor one to farm")
  -- What the player has to farm himself is shown with what it takes, but the button never leads there.
  local function farmed(source, ready)
    advise(function()
      local lib = GetLibQuestieDB() lib.Item.vendors = function() end GetLibQuestieDB = function() return lib end
      G.goods[2], G.requires = nil, "Requires Tailoring (" .. (ready or 200) .. ")" G.rank, G.cap, G.skill = 200, 100000, { color = 0 } OneButtonGoldCharDB.mode = "leveler"
      G.allTheThings({ [90] = { source } })
      ForeverDBAPI = { GetDrops = function() return {} end }
    end) G.fire("MERCHANT_CLOSED")
    eq(phase("learn"), nil, "nothing to get right away") eq(text():find("Robe"), nil, "no trip")
    local found = phase("farm") return found and found[1].learn
  end
  local seller = { npcID = 1, parent = { headerID = -58 } }
  l = farmed({ itemID = 50, parent = seller }) eq(l.from, "vendor", "a vendor nobody visited") eq(l.ask, true, "his price is unknown") eq(l.points > 0, true, "for its skill")
  l = farmed({ itemID = 50, minReputation = { 576, 9000 }, parent = seller }) G.has(l.needs[1], "9000 standing")
  do -- the item itself asks for the standing, so having it is not enough
    local factions = C_Reputation.GetFactionDataByID
    G.bag[50] = 1 eq(C.NextStep().item, nil, "not used before we have the standing")
    C_Reputation.GetFactionDataByID = function() return { name = "Faction", currentStanding = 9000 } end
    eq(C.NextStep().item, 50, "then use it") eq(phase("farm"), nil, "nothing left to farm")
    C_Reputation.GetFactionDataByID, G.bag[50] = factions, nil
  end
  l = farmed({ itemID = 50, minReputation = { 576, 9000 }, parent = seller }, 210) eq(l.skill, 210, "needs skill too") eq(#l.needs, 2, "both are told")
  G.rank = 210 G.fire("SKILL_LINES_CHANGED") l = phase("farm")[1].learn eq(#l.needs, 1, "the skill is reached") G.has(l.needs[1], "standing", "the standing is not")
  l = farmed({ itemID = 50, cr = 12, parent = {} }) eq(l.from, "drop", "a drop without a known chance")
  ATTC, ForeverDBAPI = nil, nil
  -- A profession at its cap: the next rank comes from the trainer by the same rule, but only where skill counts.
  local function ranked(mode, cost, change)
    known(function(_, list, fields)
      G.rank, G.cap, G.skill = 75, 75, { color = 0, grey = 300 } OneButtonGoldCharDB.mode = mode
      fields.recipeID[3909] = { { recipeID = 3909, rank = 2, learnedAt = 50, lvl = 10, requireSkill = 197, parent = list } }
      G.services = { { name = "Tailoring", cost = cost, skill = 50, cap = 150 } } if change then change(fields) end
    end) G.fire("MERCHANT_CLOSED")
    for _, r in ipairs(OneButtonGoldCharDB.learn or {}) do if r.cap then return r end end
  end
  eq(ranked("earner", 40), nil, "no use without skill points")
  eq(ranked("leveler", 40, function(fields) fields.recipeID[3909][1].requireSkill = 186 end), nil, "the rank of another profession")
  eq(ranked("leveler", 40, function() G.rank = 40 end), nil, "not before he teaches it")
  eq(ranked("leveler", 40, function() G.skill.grey = 75 end), nil, "no recipe gives skill after it")
  eq(ranked("leveler", 40, function() UnitLevel = function() return 9 end end), nil, "not at our level")
  l = ranked("leveler", 40) eq(l and l.room, 75, "worth the points it makes possible") eq(l.ask, true, "price unknown before a visit")
  G.has(text(), "Learn Tailoring up to 150 from Ann")
  local shown = phase("learn") eq(shown[1].name, "Tailoring up to 150", "in the list")
  G.fire("TRAINER_SHOW") G.frameEnds() eq(text(), "Learn Tailoring up to 150, 40c", "his price") gold = G.gold
  C.Run() eq(G.gold, gold - 40, "one click") eq(G.cap, 150, "raised") eq(S.entry("learned").name, "Tailoring up to 150", "in the log") eq(S.entry("learned").copper, -40, "with its cost")
  G.fire("TRAINER_CLOSED") eq(text(), "Open Tailoring", "for the skill its recipes give now")
  local old = OneButtonGoldCharDB.plan G.learn("Tailoring") G.frameEnds() eq(OneButtonGoldCharDB.plan ~= old, true, "then a new plan")
  ranked("leveler", 40, function() G.services[1].skill = 125 end) G.npc = "Creature-0-0-0-0-9-0" UnitName = function() return "Cid" end
  G.fire("TRAINER_SHOW") G.frameEnds() eq(text():find("up to 150, "), nil, "a later rank is not ours yet") G.fire("TRAINER_CLOSED") G.has(text(), "up to 150 from Ann")
  ranked("leveler", 1e8) G.fire("TRAINER_SHOW") G.frameEnds() eq(text():find("up to 150"), nil, "not at any price") G.fire("TRAINER_CLOSED") eq(text():find("up to 150"), nil, "nor back to him")
  l = ranked("leveler", 40, function(fields)
    fields.recipeID[3909] = { { recipeID = 3909, rank = 2, learnedAt = 50, requireSkill = 197, itemID = 50, parent = {} } } G.scan["50"] = 70
  end) eq(l and l.item, 50, "or from a book") eq(l.cost, 70, "at its price")
  l = ranked("leveler", 40, function(fields)
    G.professions = { "Mining" }
    fields.recipeID[2576] = { { recipeID = 2576, rank = 2, learnedAt = 50, lvl = 10, requireSkill = 186, parent = fields.recipeID[3909][1].parent } }
  end) eq(l and l.recipe, 2576, "Mining has ranks too, also when its window goes by Smelting")
  local function book(more, change)
    return ranked("leveler", 40, function(fields)
      local entry = G.soldEntry(50, { recipeID = 3909, rank = 2, learnedAt = 50, requireSkill = 197 })
      for k, v in pairs(more or {}) do entry[k] = v end
      fields.recipeID[3909], G.goods[2] = { entry }, nil if change then change() end
    end)
  end
  l = book() eq(l and l.farm, true, "a book from a vendor we never visited is shown") eq(l.from, "vendor", "with who sells it") eq(l.title, "Ann", "by name")
  eq(l.ask, true, "his price is unknown") eq(text():find("up to 150"), nil, "but the button does not lead there")
  local function seen() offer(30) G.map = 1 UnitName = function() return "Ann" end end -- we stood at the merchant AllTheThings names
  l = book(nil, seen) eq(l and l.farm, nil, "once we saw his price it is a lesson") eq(l.cost, 30, "at that price")
  l = book({ lvl = 61 }, seen) eq(l and l.needs[1], "Level 61", "a book above our level tells that gate") eq(l.farm, true, "and is no trip yet")
  local function quested(quest)
    return ranked("leveler", 40, function(fields)
      fields.recipeID[3909] = { { recipeID = 3909, rank = 2, learnedAt = 50, requireSkill = 197, parent = { questID = 600 } } }
      local lib = GetLibQuestieDB() lib.Enum = { raceMaskById = {} }
      lib.Quest = { requiredRaces = function() end, requiredClasses = function() end, name = function() return "Triage" end, startedBy = function() return { { 1 } } end,
        requiredLevel = function() return quest.level or 0 end, requiredSkill = function() return quest.skill end, requiredMinRep = function() end,
        preQuestSingle = function() end, preQuestGroup = function() end, specialFlags = function() return 0 end }
      GetLibQuestieDB = function() return lib end
    end)
  end
  l = quested({}) eq(l and l.from, "quest", "a rank that only a quest teaches is shown") eq(l.title, "Triage", "by its name") eq(l.farm, true, "for the player to do")
  eq(l.room, 75, "with the points it makes possible") eq(phase("farm")[1].name, "Tailoring up to 150", "in the list")
  l = quested({ level = 61 }) eq(l and l.needs[1], "Level 61", "with the level it asks")
  l = quested({ skill = { 197, 76 } }) eq(l and l.needs[1], "Tailoring 76", "and the skill") eq(text():find("up to 150"), nil, "the button never leads to a quest")
  ATTC = nil
  eq(advise(function() GetLibQuestieDB = nil end).cost, 100, "not installed: the merchant here still counts") eq(#C.Lines() > 0, true, "nor needed")
end
