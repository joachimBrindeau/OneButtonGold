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
    G.clock = G.clock + 4 G.throttled = false G.scan[tostring(first.output)] = 900
    local name = "Post 5 Item" .. first.output
    has(text(), name .. " at 900c") has(C.NextStep().about, "from the last scan") eq(first.held, nil, "not on hold: " .. way)
    G.clock = G.clock + 1 has(text(), name, "does not go back to checking")
    G.age = 2 has(text(), name .. " at 1000c") has(C.NextStep().about, "usual price") G.age = 0
    G.scan[tostring(first.output)] = 10 has(S.checking(), "Checking Item" .. second.output) eq(first.held ~= nil, true, "never below cost") eq(#G.posted, 0, "nothing posted by itself")
  end
  goods() G.fire("AUCTION_HOUSE_SHOW") text() G.clock = G.clock + 10 local late = C.Lines()[1].output has(text(), "Post 5 Item" .. late)
  G.market[late] = { { 800, 50 } } G.results(late) has(text(), "at 800c") has(C.NextStep().about, "Cheapest now")
  goods() G.thrown = C.Lines()[1].output arrive(G.thrown) has(text(), "Post 5 Item" .. G.thrown) G.thrown = nil -- the fake game refuses the search for gear
end

-- Bulk goods go in one auction, however small those of others are: it is paid part by part as it sells.
do
  C = S.bought() G.stack, G.market[5] = 20, { { 1000, 50, 0, 5 } } arrive(5) has(text(), "Post 100 Item5") C.Run() eq(#G.posted, 1, "one click") eq(line().toPost, 0, "all of it")
end
