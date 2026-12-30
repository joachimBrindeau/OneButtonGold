-- Exercises bulk posting prices, including missing quotes.
local G, S = ...
local eq, has = G.eq, G.has
local plan, arrive, text, line = S.plan, S.arrive, S.text, S.line
local C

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
    G.clock = G.clock + 4 has(S.checking(), "Checking Item" .. second.output, "the first took too long") G.clock = G.clock + 10 G.throttled = false G.scan[tostring(first.output)] = 900
    local name = "Post 5 Item" .. first.output
    has(text(), name .. " at 900c") has(C.NextStep().about, "from the last scan") eq(first.held, nil, "not on hold: " .. way)
    G.clock = G.clock + 1 has(text(), name, "does not go back to checking")
    G.age = 2 has(text(), name .. " at 1000c") has(C.NextStep().about, "usual price") G.age = 0
    G.scan[tostring(first.output)] = 10 has(text(), "Post 5 Item" .. second.output) eq(first.held ~= nil, true, "never below cost") eq(#G.posted, 0, "nothing posted by itself")
  end
  goods() G.fire("AUCTION_HOUSE_SHOW") text() G.clock = G.clock + 10 text() G.clock = G.clock + 10 local late = C.Lines()[1].output has(text(), "Post 5 Item" .. late)
  G.market[late] = { { 800, 50 } } G.results(late) has(text(), "at 800c") has(C.NextStep().about, "Cheapest now")
  goods() G.thrown = C.Lines()[1].output arrive(G.thrown) S.lookUp(C.Lines()[2].output) has(text(), "Post 5 Item" .. G.thrown) G.thrown = nil -- the fake game refuses the search for gear
end

-- A run of posts: first all prices, then one click each with nothing asked in between.
do
  local function run(ids)
    C = G.start() G.goods = {}
    for i, id in ipairs(ids) do G.scan[tostring(id)], G.market[id], G.goods[i] = 1000, { { 1000, 50 } }, { id = id, price = 50, stock = -1 } end
    plan() G.fire("MERCHANT_CLOSED")
    for _, l in ipairs(C.Lines()) do l.left, l.toPost = 0, 5 G.bag[l.output] = 5 end
    G.fire("AUCTION_HOUSE_SHOW") text() G.second() text()
    return C.Lines()[1].output, C.Lines()[2].output
  end
  local first, second = run({ 5, 6 })
  G.results(second) has(text(), "1 of 2: Post 5 Item" .. second, "what has a price can be posted")
  G.results(first) has(text(), "1 of 2: Post 5 Item" .. first)
  local searches, asked = #G.searches, G.asked
  C.Run() G.fire("AUCTION_HOUSE_AUCTION_CREATED", 1) G.second()
  has(text(), "2 of 2: Post 5 Item" .. second, "the next at once") eq(#G.searches, searches, "no lookup in between") eq(G.asked, asked, "nor a count")
  C.Run() G.fire("AUCTION_HOUSE_AUCTION_CREATED", 2) G.second() eq(#G.posted, 2, "one click each") eq(G.asked, asked + 1, "counted after the last")
  -- One price is slow: the other is posted meanwhile, and nothing is asked between the clicks.
  first, second = run({ 5, 6 }) G.results(second) has(text(), "1 of 2: Post 5 Item" .. second) searches = #G.searches C.Run()
  eq(text(), "Checking prices (2 of 2)...", "only the slow one waits") G.results(first) has(text(), "2 of 2: Post 5 Item" .. first) eq(#G.searches, searches, "asked once")
  -- It never comes: that one is posted at the last scan, as before.
  first, second = run({ 5, 6 }) G.results(second) text() C.Run() text() G.clock = G.clock + 10 has(text(), "Post 5 Item" .. first) has(C.NextStep().about, "from the last scan")
  -- The player pauses until the price of the second is too old.
  first, second = run({ 5, 6 }) G.results(first) G.results(second) text() C.Run() searches = #G.searches
  G.clock = G.clock + 30 eq(text():find("Post", 1, true), nil, "never at an old price") eq(#G.searches, searches + 1, "asked again")
  G.results(second) has(text(), "2 of 2: Post 5 Item" .. second, "the run goes on")
  -- He stops halfway: our auctions are counted all the same.
  first, second = run({ 5, 6 }) G.results(first) G.results(second) text() asked = G.asked C.Run() G.second() eq(G.asked, asked, "not yet")
  G.clock = G.clock + G.ns.ANSWER G.second() eq(G.asked, asked + 1, "but not never")
  -- A late answer that gets too old is asked again, instead of using the last scan.
  first, second = run({ 5, 6 }) G.results(first) text() G.clock = G.clock + 10 text() G.clock = G.clock + 10 has(text(), "Post 5 Item")
  G.results(second) text() G.results(first) has(text(), "Post 5 Item") G.clock = G.clock + 30 has(text(), "Checking prices")
  -- Goods that come after all prices were known: theirs is asked for too, also when the first answer got lost.
  first, second = run({ 5, 6 }) local l = C.Lines()[2] G.bag[second], l.toPost = 0, 0 G.results(first) has(text(), "Post 5 Item" .. first)
  C.Run() G.bag[second], l.toPost = 5, 5 G.clock = G.clock + 40 searches = #G.searches has(text(), "Checking prices") eq(#G.searches, searches + 1, "asked, not only waited for")
  G.results(second) has(text(), "Post 5 Item" .. second)
end

-- Bulk goods go in one auction, however small those of others are: it is paid part by part as it sells.
do
  C = S.bought() G.stack, G.market[5] = 20, { { 1000, 50, 0, 5 } } arrive(5) has(text(), "Post 100 Item5") C.Run() eq(#G.posted, 1, "one click") eq(line().toPost, 0, "all of it")
end
