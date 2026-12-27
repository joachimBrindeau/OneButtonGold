-- Exercises posting goods at the Auction House.
local G, S = ...
local eq, has = G.eq, G.has
local text, line, entry, arrive = S.text, S.line, S.entry, S.arrive
local plan, ask, bought, materials, find = S.plan, S.ask, S.bought, S.materials, S.find
local two = S.two
local C

---------------------------------------------------------------- posting
C = bought() -- not a commodity
G.items[5] = true G.market[5] = { { 900, 1 }, { 800, 1 }, { 950, 1 } }
G.fire("AUCTION_HOUSE_SHOW") has(text(), "Checking Item5") G.results(5)
has(text(), "Post 100 Item5 at 800c") C.Run()
eq(G.posted[1].how, "item", "posted as an item") eq(G.posted[1][3], 800, "at the lowest buyout") eq(line().toPost, 0, "all posted")

for _, how in ipairs({ "commodity", "item" }) do -- Blizzard asks to confirm the post
  C = bought()
  G.items[5], G.asks = how == "item" or nil, true
  arrive(5) C.Run()
  eq(G.cached[how], 1, "handed to Blizzard's " .. how .. " frame") eq(line().toPost, 100, "not posted until it leaves the bags")
  G.add(5, -100) eq(line().toPost, 0, "posted once confirmed")
end

bought() -- nobody else sells it, then one absurd listing, then one just below our floor
G.market[5] = {} arrive(5) has(text(), "at 1000c") G.fire("AUCTION_HOUSE_CLOSED")
G.market[5] = { { 99999, 1 } } arrive(5) has(text(), "at 1500c") G.fire("AUCTION_HOUSE_CLOSED")
G.market[5] = { { 53, 1 } } arrive(5) has(text(), "at 53c") G.fire("AUCTION_HOUSE_CLOSED")
G.market[5] = { { 52, 5 } } arrive(5) has(text(), "Make a plan")
eq(line().held ~= nil, true, "held below cost") has(entry("held").why, G.ns.Money(line().held)) -- the window shows the same loss eq(logged("held", "Would lose"), true, "says why") eq(#G.posted, 0, "nothing posted")
G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") eq(line().held, nil, "looks again on the next visit")

bought() -- soulbound goods cannot be posted
G.bound[5] = true G.fire("AUCTION_HOUSE_SHOW") text() eq(#G.searches, 0, "no lookup for bound goods")

bought() -- goods that arrive while a post is on its way do not hide part of it
ask()
G.add(5, 10) G.add(5, -100)
eq(line().toPost, 0, "all 100 were posted")

C = bought() -- a new plan while a post is on its way
ask()
C.MakePlan() G.add(5, -100)
for _, l in ipairs(C.Lines()) do eq(l.toPost, 0, "a new plan does not forget the post") end

C = bought() -- a second click while the first post is on its way
ask()
has(text(), "Posting ") C.Run() eq(#G.posted, 1, "posted once")
G.clock = G.clock + 10 has(text(), "Checking Item5") -- no answer: offered again
for _, event in ipairs({ "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_POST_ERROR" }) do
  bought() ask() has(text(), "Posting ") G.fire(event) has(text(), "Checking Item5") -- refused: offered again at once
end

for _, cheap in ipairs({ { 40, 1 }, { 40, 30, 30 } }) do -- one cheap unit, then our own cheap ones
  bought()
  G.market[5] = { cheap, { 1000, 50 } } arrive(5)
  has(text(), "Post 100 Item5 at 1000c")
end

---------------------------------------------------------------- posting limits

local function listed(market, item) C = bought() G.items[5] = item G.market[5] = market arrive(5) return text() end

has(listed({ { 40, 6 }, { 1000, 500 } }), "at 1000c") -- 6 of 506 are cheap
has(listed({ { 40, 4 }, { 1000, 10 } }), "at 1000c") -- 4 cheap ones against our 100
has(listed({ { false, 1 }, { 900, 1 } }, true), "at 900c") -- only a bid
has(listed({ { 40, 30, true }, { 1000, 50 } }, true), "at 1000c") -- our own
listed({ { 40, 30 }, { 1000, 50 } }, true) eq(line().held ~= nil, true, "not our own") text() text()
local holds = 0
for _, e in ipairs(NextGoldCharDB.log) do if e.kind == "held" then holds = holds + 1 end end
eq(holds, 1, "says it once")
bought() line().unitCost, G.market[5] = 2000, {} arrive(5) text() -- the usual price is below our cost
eq(line().held ~= nil, true, "held") eq(#G.posted, 0, "never below cost")

bought() G.locked[5] = true G.fire("AUCTION_HOUSE_SHOW") text() eq(#G.searches, 0, "no lookup for locked goods")
C = bought() G.available = 40 arrive(5) has(text(), "Post 40 of 100 Item5") C.Run() eq(line().toPost, 60, "the rest is still to post")
C = bought() G.available = 0 arrive(5) eq(C.NextStep().run, nil, "nothing can be posted")
C = bought() G.bag[5] = 130 G.asks = true arrive(5) has(text(), "Post 100 Item5") -- 30 are the player's own
C.Run() G.add(5, -130) eq(line().toPost, 0, "never negative")

C = two() G.fire("MERCHANT_CLOSED") -- one product at a time
find(3).toPost, G.bag[3], find(5).toPost, G.bag[5] = 10, 10, 20, 20 G.market[5] = { { 10, 500 } }
arrive(5) has(text(), "Checking Item3") eq(find(5).held ~= nil, true, "Item5 is held")
G.results(3) has(text(), "Post 10 Item3") C.Run() eq(find(3).toPost, 0, "posted") eq(find(5).toPost, 20, "the other is untouched")
materials() line().toPost, G.bag[3] = 10, 10 has(text(), "Checking Item3") -- posting comes before buying
C = materials() C.Run() line().toPost, G.bag[3] = 10, 10 has(text(), "Getting final price") -- but not before a pending purchase

bought() -- leaving without confirming the post
ask() G.fire("AUCTION_HOUSE_CLOSED")
arrive(5) has(text(), "Post 100 Item5") eq(line().toPost, 100, "still to post")

C = bought() -- the new plan has its own line for goods that are being posted
NextGoldDB.sales.PvP.Item5 = { sold = 100, expired = 0, at = G.clock } ask()
C.MakePlan() eq(#C.Lines(), 1, "one line") eq(line().left, 100, "more to buy") eq(line().toPost, 100, "goods kept")
G.add(5, -100) eq(line().toPost, 0, "posted") eq(line().left, 100, "still to buy")

---------------------------------------------------------------- deposits lost on goods that expire
do
  -- Item3 costs 200 a craft and sells at 600. made: its material is made from Item6.
  local P = G.load({}, G.only("src/Plan/Planner.lua")).Planner
  local function plan(sold, expired, deposit, yield, made)
    return P.Plan({ { key = "r3", kind = "craft", output = 3, yield = yield or 1, inputs = { { 1, 1 } } } }, { most = function() return math.huge end, errand = function() end, seconds = function() return 0 end, skip = {},
      recipes = made and { { { key = "r1", kind = "craft", output = 1, yield = 1, inputs = { { 6, 1 } } } } } or {},
      sales = function() return sold, expired, nil, 0 end, deposit = function() return deposit end, have = function() return 0 end, free = function() return 0 end,
      vendor = function(id) if id == (made and 6 or 1) then return 200 end end,
      price = function(id) if id == 3 then return { now = 600, low = 600, median = 600, days = 9, listed = 5000 } end end }, 1e6).lines
  end
  local function each(...) local l = plan(...) l = l[#l] return l and math.floor(l.profit / l.left + 0.5) end
  eq(each(0, 0, 100), 370, "nothing expired yet: no deposit lost") eq(each(49, 50, 0), 185, "half sells")
  eq(each(49, 50, 100), 135, "half of the deposits are lost") eq(each(49, 50, 100, 2), 370, "a deposit for each of the two goods")
  eq(each(49, 50, 100, 1, true), 135, "same when the material is made") eq(#plan(49, 50, 400), 0, "deposits eat the profit")
  eq(each(74, 25, 90), 255, "a quarter expires, so a quarter of the deposits")

  -- Posts ten Item3. answer: the deposit for all ten, nil when the game gives none.
  local asked
  local function post(single, answer)
    C = G.start() G.learn() asked = nil
    C_AuctionHouse.CalculateCommodityDeposit = function(id, duration, n) asked = ("commodity %d %d %d"):format(id, duration, n) return answer end
    C_AuctionHouse.CalculateItemDeposit = function(l, duration, n) asked = ("item %d %d %d"):format(l.id, duration, n) return answer end
    G.items[3] = single or nil NextGoldDB.sales.PvP.Item3 = { sold = 49, expired = 50, at = G.clock }
    G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
    local before = line().profit / line().left
    G.bag[3], line().left, line().toPost = 10, 0, 10 arrive(3) C.Run()
    local p = G.posted[1] or {}
    return before, table.concat({ #G.posted, tostring(p[1]), tostring(p[2]), tostring(p[3]), tostring(p.how), line().toPost }, " ")
  end
  for how, single in pairs({ commodity = false, item = true }) do
    local before, posted = post(single, 500)
    eq(asked, how .. " 3 2 10", "asked for what we post") eq(NextGoldDB.deposit[3], 50, "for one: " .. how) eq(posted, "1 3 10 1000 " .. how .. " 0", "posted")
    G.fire("PLAYER_LOGIN") eq(NextGoldDB.deposit[3], 50, "kept after logging in again: " .. how)
    G.fire("AUCTION_HOUSE_CLOSED") G.bag[3], NextGoldCharDB.listed[3], NextGoldCharDB.plan = nil, nil, nil C.MakePlan()
    eq(before - line().profit / line().left, 25, "the next plan loses half of the deposits: " .. how)
    local _, same = post(single, nil) eq(NextGoldDB.deposit[3], nil, "no answer, nothing recorded: " .. how) eq(same, posted, "no answer, same post: " .. how)
  end
end

-- A price that does not come back holds nothing: the last scan counts, then the usual price.
do
  local function goods()
    C = G.start() G.scan = { ["5"] = 1000, ["6"] = 1000 } G.market[5], G.market[6] = { { 1000, 50 } }, { { 1000, 50 } }
    G.goods = { { id = 5, price = 50, stock = -1 }, { id = 6, price = 50, stock = -1 } } plan() G.fire("MERCHANT_CLOSED")
    for _, l in ipairs(C.Lines()) do l.left, l.toPost = 0, 5 G.bag[l.output] = 5 end
  end
  for _, way in ipairs({ "lost", "throttled" }) do
    goods() G.throttled = way == "throttled" G.fire("AUCTION_HOUSE_SHOW") has(text(), "Checking") local first, second = C.Lines()[1], C.Lines()[2]
    if way == "lost" then local n = #G.searches G.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED") text() eq(#G.searches, n + 1, "dropped: asked again at once") end
    local asked = #G.searches G.clock = G.clock + 6 text() if way == "lost" then eq(#G.searches, asked + 1, "asked once more") end
    G.clock = G.clock + 4 G.throttled = false G.scan[tostring(first.output)] = 900
    local name = "Post 5 Item" .. first.output
    has(text(), name .. " at 900c") has(C.NextStep().about, "from the last scan") eq(first.held, nil, "not on hold: " .. way)
    G.clock = G.clock + 1 has(text(), name, "does not go back to checking")
    G.age = 2 has(text(), name .. " at 1000c") has(C.NextStep().about, "usual price") G.age = 0
    G.scan[tostring(first.output)] = 10 has(text(), "Checking Item" .. second.output) eq(first.held ~= nil, true, "never below cost") eq(#G.posted, 0, "nothing posted by itself")
  end
  goods() G.fire("AUCTION_HOUSE_SHOW") text() G.clock = G.clock + 10 local late = C.Lines()[1].output has(text(), "Post 5 Item" .. late)
  G.market[late] = { { 800, 50 } } G.results(late) has(text(), "at 800c") has(C.NextStep().about, "Cheapest now")
  goods() G.thrown = C.Lines()[1].output arrive(G.thrown) has(text(), "Post 5 Item" .. G.thrown) G.thrown = nil -- the fake game refuses the search for gear
end

-- Bulk goods go in one auction, however small those of others are: it is paid part by part as it sells.
do
  C = bought() G.stack, G.market[5] = 20, { { 1000, 50, 0, 5 } } arrive(5) has(text(), "Post 100 Item5") C.Run() eq(#G.posted, 1, "one click") eq(line().toPost, 0, "all of it")
end
