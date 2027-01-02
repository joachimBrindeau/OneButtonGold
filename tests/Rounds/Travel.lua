-- Compare the first ETA with a player following the button in the simulated game.
local G, S = ...
local function stop(map, x, name, continent)
  return { map = map, x = x / 100, y = 0, name = name, continent = continent or 1, at = { x = x, y = 0 }, folk = {} }
end
local home = stop(1, 0, "Start")
local bank = stop(2, 100, "Bank")
local vendor = stop(3, 200, "Vendor")
local other = stop(4, 300, "Other vendor")
local ah = stop(5, 500, "Auction House")
local mail = stop(6, 600, "Mailbox")
local anvil = stop(7, 700, "Anvil")
local client = stop(8, 400, "First client")
local second = stop(9, 900, "Second client")
local fire = stop(10, 800, "Fire")
local buyer = stop(11, 650, "Buyer")
local overseas = stop(103, 200, "Overseas vendor", 2)
local function seconds(from, to)
  return math.abs(from.at.x - to.at.x) / 5 + (from.continent == to.continent and 0 or 600)
end
local function leg(from, to, n) return ("%s -> %s (%gs)"):format(from.name, to.name, n) end

local function setup(case)
  local C = case.flip and S.two() or G.start()
  if case.flip then G.fire("MERCHANT_CLOSED") end
  G.cast = 2000
  local ns = G.ns
  local goods = { [vendor] = { G.goods[1] }, [overseas] = { G.goods[1] }, [other] = { { id = 5, price = 50, stock = -1 } } }
  goods[buyer] = {}
  local merchant = case.overseas and overseas or vendor
  local function atShop(place)
    G.goods = goods[place]
    UnitName = function() return place.name end
  end
  if case.anvil then G.needs = { { "Anvil", 2 } } end
  if case.quests then
    ns.Exchanges.Ready = function() return true end
    local steps, makes = {}, {}
    for i, id in ipairs(case.quests) do
      local quest, place = 30 + i, (case.cleaner or i == 2) and second or client
      local key = "q" .. quest
      ns.Exchanges.Add({ id = key, by = { quest = quest }, place = place.name, limits = { once = true },
        takes = { { { key = "i" .. id, qty = 1 } } } })
      G.bag[id], G.questLog[quest] = 1, true
      steps[i] = { id = key, alt = 1, runs = 1 }
    end
    if case.craft then
      G.learn()
      G.bag[1], G.bag[2], G.bag[3] = 2, 1, 0
      makes[3] = { recipe = 77, qty = 1, unit = 250, units = { { id = 1, qty = 2, unit = 100, source = "ah" },
        { id = 2, qty = 1, unit = 50, source = "vendor" } } }
    end
    assert(ns.Deliveries.Set({ steps = steps, buys = {}, makes = makes }, { round = 100 }))
    ns.Deliveries.Began()
    if case.cleaner then
      ns.char.mode, ns.char.banked = "cleaner", {}
      G.bag[5], G.bag[6], G.quality[6] = 1, 1, 0
      G.scan["5"], G.market[5] = 1000, { { 1000, 100 } }
      ns.char.plan = ns.Planner.NewPlan({ ns.GoodsLine(5, 1, 10) })
      G.fire("BAG_UPDATE_DELAYED")
    end
  elseif case.sites then
    G.learn()
    G.list = {} -- the extra recipes and reactions are supplied below by the simulated game
    local P, lines = ns.Planner, {}
    local requirements = { [77] = "Anvil", [78] = "Fire", [79] = "Anvil" }
    C_TradeSkillUI.GetRecipeRequirements = function(id)
      local name = requirements[id]
      return { { name = name, type = 2, met = name == G.near } }
    end
    C_TradeSkillUI.CraftRecipe = function(id, n)
      assert(n == 1 and G.near == requirements[id], "the game requires the correct craft site")
      G.fire("UNIT_SPELLCAST_START", "player", "g", id)
      if id == 79 and case.dependent then
        assert(G.bag[8] == 1, "the crafted part is required")
        G.add(8, -1)
      end
      G.add(id - 70, 1)
      G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id)
    end
    for id = 77, 79 do
      ns.char.recipes[id] = { places = { requirements[id] } }
      local inputs = id == 79 and case.dependent and { { id = 8, qty = 1, unit = 1, recipe = 78 } } or {}
      local part = id == 78 and case.dependent
      local line = P.NewLine({ key = "r" .. id, yield = 1, output = id - 70, recipe = id, prof = "Leatherworking" },
        inputs, 1, not part and { price = 100 } or nil)
      P.Grow(line, 1)
      lines[#lines + 1] = line
    end
    ns.char.plan = P.NewPlan(lines)
    C.Pass("ah")
  else
    ns.db.vendor[2] = { price = 50, who = merchant.name }
    if case.flip then
      ns.db.vendor[5] = { price = 50, who = other.name }
    else
      G.learn()
      C.MakePlan()
    end
    ns.char.plan.bought = true -- don't repeat the prerequisite price checks for a fresh plan
    local craft = assert(S.find(3))
    craft.left = 2
    G.bag[2] = case.vendor and 0 or 2
    if case.bank then G.bank[1] = 4 end
    if case.mail then
      ns.char.mail[1] = 4
      G.inbox[1] = { kind = "buyer", id = 1, n = 4 }
    end
    if case.reagents then G.bag[1] = 4 end
    if case.flip then
      local flip = assert(S.find(5))
      flip.left = case.full and 0 or 2
      if case.full then
        G.trackSlots, G.stack, G.slots, G.bag[5], flip.toPost = true, 20, 0, 60, 60
        if case.skip then craft.left = 0 end
      end
    end
  end

  local shops = { Auctioneer = ah, Mailbox = mail, Banker = bank, Anvil = anvil, Fire = fire, [ns.ANY_VENDOR] = buyer,
    [2] = case.overseas and overseas or vendor,
    [5] = other, [client.name] = client, [second.name] = second }
  local byMap = { [home.map] = home }
  for _, place in pairs(shops) do byMap[place.map] = place end
  local function at(place)
    G.map, G.place, G.near = place.map, { place.at.x, 0, 0, place.continent }, place.name
    G.npc = "Creature-0-1-2-3-" .. place.map .. "-0"
  end
  at(home)
  ns.Nearest = function(id) return shops[id] end
  Polestar = { Nav = { API = { version = 1, Estimate = function(from, _, _, to)
    return seconds(byMap[from or G.map], byMap[to])
  end } } }
  return C, goods, at, byMap, atShop
end

local function replay(case)
  local C, goods, at, byMap, atShop = setup(case)
  local T = G.ns.Time
  if case.skip then
    local shown = C.NextStep()
    G.eq(shown.phase, case.skip, "the player can skip the requested trip")
    assert(shown.to and shown.skip and C.SkipStep(shown) ~= false, "the trip must be skippable")
  end

  local etaLegs, route, work, total, steps = {}, {}, {}, 0, {}
  local way = T.Way
  T.Way = function(from, to)
    local n = way(from, to)
    -- Trace charged ETA legs, not the route planner's candidate quotes. The replay does not use this trace.
    if to and debug.getinfo(2, "n").name == "go" then
      etaLegs[#etaLegs + 1] = leg(byMap[from and from.map or G.map], byMap[to.map], n)
    end
    return n
  end
  local eta = T.Left()
  T.Way = way

  local firstWork
  local function charge(kind, n)
    firstWork = firstWork or kind
    n = n or 1
    work[kind] = (work[kind] or 0) + n
    total = total + n * (kind == "craft" and G.cast / 1000 or T.Pace(kind))
  end
  local function measure(api, name, done)
    local action = api[name]
    api[name] = function(...) local result = action(...) done(...) return result end
  end
  measure(_G, "BuyMerchantItem", function() charge("vendor") end)
  measure(C_AuctionHouse, "ConfirmCommoditiesPurchase", function() charge("ah") end)
  measure(C_AuctionHouse, "PostCommodity", function() charge("post") end)
  measure(C_TradeSkillUI, "CraftRecipe", function(_, n) charge("craft", n) end)
  measure(C_Container, "UseContainerItem", function(b) if b ~= 6 then charge("vendor") end end)
  G.onTurn = function()
    for _, item in ipairs(G.questItems) do G.add(item[1], -item[2]) end
    charge("delivery")
  end

  local place, window = home, nil
  local function close()
    G.leave()
    if window == bank then G.fire("BANKFRAME_CLOSED") end
    window = nil
  end
  local function arrive(to)
    close()
    if place ~= to then
      local n = seconds(place, to)
      route[#route + 1] = { to = to.name, text = leg(place, to, n) }
      total = total + n
      at(to)
      place = to
    end
    window = to
    if to == ah then G.fire("AUCTION_HOUSE_SHOW")
    elseif to == mail then G.openMail()
    elseif to == bank then
      local before = G.bank[1]
      G.fire("BANKFRAME_OPENED")
      if G.bank[1] ~= before then charge("bank") end
    elseif goods[to] then atShop(to) G.fire("MERCHANT_SHOW")
    elseif to == client or to == second then
      local i = (to == client or case.cleaner) and 1 or 2
      G.questItems = { { case.quests[i], 1 } }
      G.questWindow(30 + i, "progress")
    end
  end

  local function routeText(field)
    local entries = {}
    for i, move in ipairs(route) do entries[i] = move[field] end
    return table.concat(entries, ", ")
  end
  local function trace()
    return ("ETA %s, replay %s\nETA legs: %s\nReplay legs: %s\nReplay steps: %s"):format(tostring(eta), total,
      table.concat(etaLegs, ", "), routeText("text"), table.concat(steps, " | "))
  end
  local function deliverMail()
    local letters = #G.inbox
    G.deliver()
    if #G.inbox < letters then charge("collect", letters - #G.inbox) end
  end
  local answered = 0
  for _ = 1, 60 do
    if window == mail then deliverMail() end
    local step = C.NextStep()
    if steps[#steps] ~= step.text then steps[#steps + 1] = step.text end
    if step.to then
      local to = assert(byMap[step.to.map])
      assert(to ~= window or step.spell, "the button sent us back to the same window: " .. step.text)
      arrive(to)
    end
    if step.spell then S.open(step.spell)
    elseif not step.to then
      if step.text:find("^Checking price:") then
        for i = answered + 1, #G.searches do G.results(G.searches[i]) answered = i end
      elseif step.phase == "plan" or not step.here then
        if window then close()
        else
          G.eq(step.phase, "plan", step.text .. "\n" .. trace())
          G.eq(routeText("to"), case.route, "actual stops\n" .. trace())
          G.eq(eta, total, trace())
          for kind, n in pairs(case.work) do G.eq(work[kind], n, "completed " .. kind .. "\n" .. trace()) end
          for kind, n in pairs(work) do G.eq(n, case.work[kind], "unexpected " .. kind .. "\n" .. trace()) end
          if case.first then G.eq(firstWork, case.first, "first work to complete\n" .. trace()) end
          return
        end
      else
        local started, confirmed = G.started, G.confirmed
        assert(C.Run(step), step.text .. "\n" .. trace())
        if G.started ~= started then
          local price = G.market[G.quote[1]][1][1]
          G.fire("COMMODITY_PRICE_UPDATED", price, price * G.quote[2])
        end
        if G.confirmed ~= confirmed then G.fire("COMMODITY_PURCHASE_SUCCEEDED") end
      end
    end
    G.second()
  end
  error("the replay did not finish\n" .. trace())
end

local failures = {}
for _, case in ipairs({
  { name = "AH purchase by mail", route = "Auction House, Mailbox, Auction House", work = { ah = 1, collect = 1, craft = 2, post = 1 } },
  { name = "bank materials", bank = true, route = "Bank, Auction House", work = { bank = 1, craft = 2, post = 1 } },
  { name = "two vendors", vendor = true, flip = true, reagents = true, route = "Vendor, Other vendor, Auction House",
    work = { vendor = 2, craft = 2, post = 2 } },
  { name = "anvil craft", anvil = true, reagents = true, route = "Anvil, Auction House", work = { craft = 2, post = 1 } },
  { name = "post before a purchase with full bags", flip = true, full = true, first = "post", route = "Auction House, Mailbox, Auction House",
    work = { post = 2, ah = 1, collect = 1, craft = 2 } },
  { name = "vendor on another continent", vendor = true, overseas = true, reagents = true, route = "Overseas vendor, Auction House",
    work = { vendor = 1, craft = 2, post = 1 } },
  { name = "delivery with an anvil craft", craft = true, anvil = true, quests = { 3 }, route = "Anvil, First client",
    work = { craft = 1, delivery = 1 } },
  { name = "two quests with no return", quests = { 1, 2 }, route = "First client, Second client", work = { delivery = 2 } },
  { name = "cleaner posts and sells before delivery", cleaner = true, quests = { 1 }, route = "Auction House, Buyer, Second client",
    work = { post = 1, vendor = 1, delivery = 1 } },
  { name = "craft sites A B A with dependency", sites = true, dependent = true, route = "Anvil, Fire, Anvil", work = { craft = 3 } },
  { name = "craft sites A B A without dependency", sites = true, route = "Anvil, Fire", work = { craft = 3 } },
  { name = "skip buying at AH", skip = "ah", route = "", work = {} },
  { name = "skip posting at AH", flip = true, full = true, skip = "post", route = "", work = {} },
  { name = "skip mail", mail = true, skip = "collect", route = "", work = {} },
  { name = "skip bank", bank = true, skip = "bank", route = "", work = {} },
  { name = "skip vendor", vendor = true, reagents = true, skip = "vendor", route = "", work = {} },
  { name = "skip anvil", anvil = true, reagents = true, skip = "craft", route = "", work = {} },
  { name = "skip delivery round", quests = { 1, 2 }, skip = "delivery", route = "", work = {} },
}) do
  local ok, err = pcall(replay, case)
  if not ok then failures[#failures + 1] = case.name .. ": " .. err end
end
assert(#failures == 0, table.concat(failures, "\n\n"))
