-- Exercises how long the remaining plan takes.
local G, S = ...
local eq, has = G.eq, G.has
local line, materials = S.line, S.materials
local C

---------------------------------------------------------------- how long the plan takes
do -- A new plan may keep only goods that were bought for the old one.
  C = S.bought() G.scan = {} C.MakePlan()
  local plan = OneButtonGoldCharDB.plan
  eq(plan.spend, 0, "nothing more to spend") eq(plan.profit, 0, "no new profit estimate")
  local rate, left = G.ns.Time.PerHour(plan)
  eq(rate, nil, "no hourly rate for the old goods") eq(left, 50, "the trip to post and the post still take time")
end
do -- the way to a stop does not count while we are there. Each way is 40
  local function at(stop, change)
    materials() G.cast = 0 G.fire("AUCTION_HOUSE_CLOSED") change()
    local away = G.ns.Time.Left() G.ns.at[stop] = true
    return away, G.ns.Time.Left()
  end
  local function both(what, stop, away, there, change) local a, b = at(stop, change) eq(a, away, what .. ": elsewhere") eq(b, there, what .. ": there") end
  both("bank", "bank", 100, 60, function() G.bank[1] = 200 end)
  both("mailbox", "mail", 93, 53, function() OneButtonGoldCharDB.mail[1] = 200 end)
  both("vendor", "merchant", 95, 55, function() G.bag[1], G.bag[2] = 200, 0 end)
  both("mail, nothing to buy", "ah", 93, 93, function() OneButtonGoldCharDB.mail[1] = 200 end)
  both("mail, and more to buy", "ah", 188, 108, function() OneButtonGoldCharDB.mail[1] = 100 end)
end
do -- a skipped trip takes no time, nor do the crafts and posts that need it. A craft is 2 seconds
  local function skipped(what, key, before, after, change)
    C = materials() G.cast = 2000 G.fire("AUCTION_HOUSE_CLOSED") change()
    eq(G.ns.Time.Left(), before, what) C.Pass(key) eq(G.ns.Time.Left(), after, what .. ": skipped")
  end
  skipped("all to buy", "ah", 348, 0, function() end)
  skipped("half to buy", "ah", 348, 100, function() G.bag[1] = 100 end)
  skipped("goods to post", "ah", 50, 0, function() G.bag[3] = 100 line().left, line().toPost = 0, 100 end)
  skipped("purchases in the mail", "mail", 293, 0, function() OneButtonGoldCharDB.mail[1] = 200 end)
  skipped("purchases that will come by mail", "mail", 348, 55, function() end)
  skipped("materials in the bank", "bank", 300, 0, function() G.bank[1] = 200 end)
end
do
  materials() local T = G.ns.Time
  G.cast = 2000
  -- one purchase 15, its mail 3, the way to the mailbox 40, 100 crafts of 2 seconds, back to the Auction House 40, one post 10
  OneButtonGoldCharDB.plan.time = nil eq(T.Left(), 308, "all that is left")
  G.fire("AUCTION_HOUSE_CLOSED") eq(T.Left(), 348, "elsewhere: also the way there")
  G.bag[1] = 200 eq(T.Left(), 250, "nothing to buy or collect") line().left, line().toPost = 50, 50 eq(T.Left(), 150, "less with every craft")
  G.bag[3] = 100 line().left, line().toPost = 0, 100 G.fire("AUCTION_HOUSE_SHOW") eq(T.Left(), 10, "there: only the post") line().toPost = 0 eq(T.Left(), 0, "done") eq(OneButtonGoldCharDB.plan.time, 308, "the time of the whole plan stays")
  -- Polestar: each way from the stop before it, the first from where we stand
  C = materials() T = G.ns.Time G.cast = 0 G.bag[2] = 0 G.fire("AUCTION_HOUSE_CLOSED")
  local at, asked, busy = { Auctioneer = 1, Mailbox = 2, [2] = 9 }, {}, false
  G.ns.Nearest = function(id) return at[id] and { name = "N" .. at[id], map = at[id], x = 0.5, y = 0.5, continent = 1, at = { x = at[id] * 100, y = 0 } } end
  Polestar = { Nav = { API = { version = 1, Estimate = function(from, _, _, to)
    if busy then return nil, "busy" end
    asked[#asked + 1] = (from or "me") .. ">" .. to
    return 100
  end } } }
  -- vendor 5, purchase 15, mail 3, post 10, and four ways of 100
  busy = true eq(T.Left(), 0, "nothing to show before the planner has answered") busy = false
  eq(T.Left(), 433, "way by way") eq(table.concat(asked, " "), "me>9 9>1 1>2 2>1", "vendor, Auction House, mailbox, Auction House")
  T.Left() eq(#asked, 4, "asked once") G.place = { 500, 0, 0, 1 } T.Left() eq(asked[5], "me>9", "again from elsewhere") eq(#asked, 5, "only the first way")
  local trip = T.Trip(2) eq(trip.seconds, 100, "a product pays for what its vendor adds to the way to the Auction House") eq(asked[6], "me>1", "the ways by the vendor are known") eq(#asked, 6, "so one question")
  asked = {} G.clock = G.clock + 301 T.Left() eq(table.concat(asked, " "), "me>9", "between two places the way is kept longer than from where we stand")
  ERR_NEWTAXIPATH = "New flight path discovered!" asked = {} G.fire("UI_INFO_MESSAGE", 1, "Something else") T.Left() eq(#asked, 0, "other messages change no way")
  G.fire("UI_INFO_MESSAGE", 1, ERR_NEWTAXIPATH) T.Left() eq(#asked, 4, "with a new flight path all are asked again") ERR_NEWTAXIPATH = nil
  G.clock = G.clock + 3601 Polestar.Nav.API.Estimate = function() return nil, "unknown" end local walk = T.Left() eq(walk > 193 and walk < 433, true, "no way known: on foot")
  Polestar = nil G.clock = G.clock + 3601 eq(T.Left(), walk, "the same without a planner")
  local why = "loading" ShortestPathForever = { API = { version = 2, minor = 18, Estimate = function(from) if why then return nil, why end return from == "player" and 50 or 100 end } }
  eq(T.Left(), walk, "Shortest Path Forever is still loading") why = nil eq(T.Left(), 383, "then its times count")
  ShortestPathForever.API.version = 3 G.clock = G.clock + 3601 eq(T.Left(), walk, "not a version we do not know") ShortestPathForever = nil G.place = { 0, 0, 0, 1 }
  -- Two vendors: the nearest first, whatever the order of the list
  do
    local all, near, far = G.ns.Shortages, { id = 4, qty = 1, unit = 50, limit = 55, source = "vendor" }, { id = 2, qty = 1, unit = 50, limit = 55, source = "vendor" }
    at[4] = 5
    G.ns.db.vendor[4] = { price = 50 }
    G.ns.Shortages = function() return { far, near } end
    local left = T.Left() has(C.NextStep().text, "from N5") eq(C.NextStep().about, nil, "nothing more to say")
    G.ns.Shortages = function() return { near, far } end eq(T.Left(), left, "the time follows the same order")
    G.place = { 900, 0, 0, 1 } has(C.NextStep().text, "from N9")
    G.ns.Shortages, at[4], G.place = all, nil, { 0, 0, 0, 1 }
    G.ns.db.vendor[4] = nil
  end
  -- No other addon: the places are those where the player opened a window
  materials() T, G.map = G.ns.Time, 11
  local function open(x, event, npc) G.place, G.npc = { x, 0, 0, 1 }, npc G.fire(event) end
  open(0, "AUCTION_HOUSE_CLOSED") open(0, "AUCTION_HOUSE_SHOW", "Creature-0-1-2-3-55-0") open(0, "AUCTION_HOUSE_CLOSED") open(560, "MAIL_SHOW") G.closeMail()
  local auctioneer = G.ns.Nearest("Auctioneer") eq(auctioneer.x, 0, "knows where it was") eq(G.ns.Nearest("Mailbox").at.x, 560, "the mailbox too")
  G.reach = "Creature-0-1-2-3-55-9" eq(G.ns.InReach(auctioneer), true, "and who serves there") G.reach, G.npc = nil, nil
  G.ns.Opened("craft") eq(G.ns.char.spots[UnitName("npc")], nil, "a profession window is no place")
  open(580, "MAIL_SHOW") G.closeMail() eq(#G.ns.char.spots.Mailbox, 1, "20 yards away: the same one")
  open(581, "MAIL_SHOW") G.closeMail() eq(#G.ns.char.spots.Mailbox, 2, "farther: another") table.remove(G.ns.char.spots.Mailbox)
  G.place = { 0, 0, 0, 1 } local before = T.Left() eq(before, 268, "purchase 15, mail 3, post 10, the least to the Auction House, and 100 to the mailbox and back")
  G.clock = G.clock + 5000 G.fire("PLAYER_REGEN_DISABLED") G.fire("PLAYER_REGEN_ENABLED") eq(T.Left(), before, "whatever the player did meanwhile")
  G.login() eq(G.ns.Nearest("Mailbox").at.x, 560, "kept after a /reload")
end
for _, why in ipairs({ "combat", "loading", "unavailable", "floor" }) do
  S.bought()
  local ns = G.ns
  ns.Nearest = function(id)
    if id == "Auctioneer" then return { map = 1, x = 0.5, y = 0.5, continent = 1, at = { x = 560, y = 0 } } end
  end
  local answer, plan = why, ns.char.plan
  Polestar = { Nav = { API = { version = 1, Estimate = function() if answer then return nil, answer end return 60 end } } }
  plan.time = nil
  eq(ns.Time.Left(), 110, why .. ": show the time on foot for now")
  eq(plan.time, nil, why .. ": do not keep the provisional estimate as the plan's time")
  answer = nil
  eq(ns.Time.Left(), 70, why .. ": ask again when there is an answer")
  eq(plan.time, 70, why .. ": keep the first full estimate")
  Polestar = nil
end
do -- the mailbox, the bank and a vendor have no order of their own: the one that takes the least time on the way to the Auction House
  C = materials() G.cast = 0 G.fire("AUCTION_HOUSE_CLOSED") OneButtonGoldCharDB.mail[1], G.bank[1], G.bag[2] = 100, 100, 0
  local at, T = { Auctioneer = 9, Banker = 2, Mailbox = 5, [2] = 7 }, G.ns.Time
  G.ns.Nearest = function(id) return at[id] and { name = "N" .. at[id], map = at[id], x = 0.5, y = 0.5, continent = 1, at = { x = at[id] * 100, y = 0 } } end
  Polestar = { Nav = { API = { version = 1, Estimate = function(from, _, _, to) return math.abs((from or 0) - to) * 10 end } } }
  local nearest, bankLooks = G.ns.Nearest, 0
  G.ns.Nearest = function(id, ...) if id == "Banker" then bankLooks = bankLooks + 1 end return nearest(id, ...) end
  local step = C.NextStep()
  has(step.text, "from your bank", "the bank is on the way to the mailbox")
  eq(step.to.map, 2, "the button uses the ordered bank's destination")
  eq(bankLooks, 1, "a button look does not choose the same stop twice")
  -- bank 10, mail 3, vendor 5, post 10, and the ways: 20 to the bank, 30 to the mailbox, 20 to the vendor, 20 to the Auction House
  eq(T.Left(), 118, "the time follows the same order")
  at.Banker, at.Mailbox = 5, 2 has(C.NextStep().text, "at a mailbox", "the mailbox is on the way to the bank") eq(T.Left(), 118, "either way")
  at.Mailbox, at[2] = 8, 1 has(C.NextStep().text, "from N1", "a vendor before both") eq(T.Left(), 118, "10 to him, 40 to the bank, 30 to the mailbox, 10 on")
  C.Pass("bank") has(C.NextStep().text, "from N1", "a skipped stop is no part of the way") at[2] = 9 has(C.NextStep().text, "at a mailbox", "nor is it led to")
  Polestar = nil G.clock = G.clock + 3601
end
do -- the planner answers one way a frame: until it has told all, its answers are not compared with ways on foot
  C = materials() G.cast = 0 G.fire("AUCTION_HOUSE_CLOSED") G.bank[1], G.bag[2] = 200, 0
  local at, asked = { Auctioneer = { -1213, 97 }, Banker = { -1256, 22 }, [2] = { -1161, 60 } }, nil
  for id, p in pairs(at) do at[id] = { name = "N" .. id, map = 1, x = p[1], y = p[2], continent = 1, at = { x = p[1], y = p[2] } } end
  G.ns.Nearest = function(id) return at[id] end
  local slow = 1 -- how much longer the way from us to the vendor takes than it looks
  Polestar = { Nav = { API = { version = 1, Estimate = function(_, x, y, _, tx, ty)
    if asked == G.clock then return nil, "busy" end
    asked = G.clock
    return CalculateDistance(x or G.place[1], y or G.place[2], tx, ty) / 7 * (not x and tx == -1161 and slow or 1)
  end } } }
  local function look(part, what) for _ = 1, 12 do G.clock = G.clock + 1 eq(C.NextStep().text:find(part, 1, true) ~= nil, true, what) end end
  G.place = { -1146, 80, 0, 1 } look("from N2", "the vendor beside us, from the first look on")
  G.place = { -1156, 62, 0, 1 } look("from N2", "still while we walk to him, as each new place is asked again")
  slow, G.clock = 20, G.clock + 3601 for _ = 1, 12 do G.clock = G.clock + 1 C.NextStep() end
  look("from your bank", "the planner knows that his way is long") G.place = { -1180, 62, 0, 1 } look("from your bank", "and we do not turn back while it is asked again")
  Polestar = nil G.clock = G.clock + 3601
end
do -- the way to an anvil, unless we stand beside it
  materials() G.fire("AUCTION_HOUSE_CLOSED") G.cast, G.bag[1], G.bag[2], G.place = 0, 200, 100, { 0, 0, 0, 1 }
  G.ns.Nearest = function(id) return id == "Anvil" and { name = id, continent = 1, at = { x = 560, y = 0 } } or nil end
  local without = G.ns.Time.Left() OneButtonGoldCharDB.recipes[77].places = { "Anvil" }
  eq(G.ns.Time.Left() - without, 100, "560 yards") G.place = { 560, 0, 0, 1 } eq(G.ns.Time.Left(), without, "there") G.place = { 0, 0, 0, 1 }
end
do -- The second anvil craft can batch with the first only if it has its material already.
  materials() G.fire("AUCTION_HOUSE_CLOSED") G.cast = 0
  local ns = G.ns
  local function lineAt(id, site, input, part)
    ns.char.recipes[id] = { places = { site } }
    local l = ns.Planner.NewLine({ key = "r" .. id, yield = 1, output = id, recipe = id }, input and { input } or {}, 1,
      not part and { price = 100 } or nil)
    ns.Planner.Grow(l, 1)
    return l
  end
  ns.Nearest = function(site)
    local x = ({ Anvil = 560, Fire = 1120 })[site]
    if x then return { name = site, continent = 1, at = { x = x, y = 0 } } end
  end
  ns.Core.Pass("ah")
  ns.char.plan.lines = { lineAt(8, "Anvil"), lineAt(9, "Fire", nil, true), lineAt(10, "Anvil", { id = 9, qty = 1, unit = 1 }) }
  eq(ns.Time.Left(), 300, "anvil, fire to make the part, then back to the anvil")
  G.bag[9], ns.char.plan.lines[2] = 1, lineAt(11, "Fire")
  eq(ns.Time.Left(), 200, "with the part already in the bags both anvil crafts fit in one visit")
end
do -- returned goods wait until the goods in the bags have been posted
  S.bought() OneButtonGoldCharDB.returning = { [6] = 1 }
  local T = G.ns.Time
  local withBags = T.Left()
  line().toPost, G.bag[5] = 0, 0
  eq(withBags - T.Left(), T.Pace("trip") + T.Pace("post"), "first Auction House trip and post before collecting returns")
end
do -- The first Auction House visit can handle both posting and buying.
  C = S.two() G.fire("MERCHANT_CLOSED")
  local ns, sale = G.ns, S.find(5)
  sale.left, sale.toPost, G.bag[5] = 0, 100, 100
  G.cast, G.bag[2], ns.char.returning = 0, 100, { [6] = 1 }
  has(S.text(), "Auction House to post", "returned mail waits for the goods in the bags")
  local at = { Auctioneer = 1, Mailbox = 2 }
  ns.Nearest = function(id)
    local map = at[id]
    if map then return { map = map, x = 0.5, y = 0.5, continent = 1, at = { x = map * 100, y = 0 } } end
  end
  Polestar = { Nav = { API = { version = 1, Estimate = function() return 100 end } } }
  local T = ns.Time
  eq(T.Left(), 300 + 3 * T.Pace("post") + 2 * T.Pace("collect") + T.Pace("ah"),
    "post and buy, collect returns and purchases together, then go back to post")
  Polestar = nil
end
do -- every vendor on the way counts
  S.two() G.fire("MERCHANT_CLOSED") G.cast, G.bag[2] = 0, 0 local T = G.ns.Time
  G.ns.Nearest = function(id) return (id == 2 or id == 5) and { name = "N" .. id, continent = 1, at = { x = id, y = 0 } } or nil end
  local first, second = S.find(5), S.find(3) eq(first.left > 0 and second.left > 0, true, "Item2 for a craft, and Item5 to resell")
  local both = T.Left() first.left, first.toPost, G.bag[5] = 0, first.left, first.left
  eq(both - T.Left(), 45, "the purchase, and the way to its vendor")
end
do -- a vendor whose place nobody knows is not on the way: he costs the least there and on, however far the Auction House is
  G.start() G.map = 11
  OneButtonGoldCharDB.spots = { Auctioneer = { { name = "Auctioneer", continent = 1, map = 11, x = 1, y = 1, at = { x = 5000, y = 0 }, folk = {} } } }
  eq(G.ns.Time.Trip(5).seconds, 80, "far from the Auction House") G.place = { 5000, 0, 0, 1 } eq(G.ns.Time.Trip(5).seconds, 80, "as beside it")
  G.place = { 0, 0, 0, 1 }
end
do -- vendors on one way share it
  G.start() G.map = 11
  G.place = { 0, 0, 0, 1 }
  OneButtonGoldCharDB.spots = { Auctioneer = { { name = "Auctioneer", continent = 1, map = 11, x = 1, y = 1, at = { x = 0, y = 0 }, folk = {} } } }
  local T = G.ns.Time
  local town = G.ns.Nearest("Auctioneer")
  local function trip(x)
    local place = { name = "N" .. x, continent = 1, at = { x = x, y = 0 } }
    return { place = place, seconds = 2 * T.Rough(town, place) }
  end
  local near, far, behind = trip(5000), trip(5200), trip(-5000)
  eq(T.Saved({ near }), 0, "one has nothing to share")
  eq(math.floor(T.Saved({ near, far }) + 0.5), math.floor(near.seconds / 2 + far.seconds / 2 - T.Rough(near.place, far.place) + 0.5), "side by side: one way there and back")
  eq(math.floor(T.Saved({ near, behind }) + 0.5), 0, "on opposite sides: nothing")
  eq(T.Saved({ near, { place = false, seconds = 80 } }), 0, "nor with one whose place nobody knows")
  eq(T.Saved({ near, { place = far.place, seconds = 50 } }), 50, "never more than the shorter trips cost")
end
do -- a trip to who takes balances counts the way on to the Auction House, as one to who takes gold, and apart from the runs
  G.start() G.map, G.place = 11, { 0, 0, 0, 1 }
  local ns, T = G.ns, G.ns.Time
  local function at(x) return { name = "Bob", map = 11, x = 0, y = 0, continent = 1, at = { x = x, y = 0 } } end
  local near = { Auctioneer = at(0), [2] = at(5600), [5] = at(11200) }
  ns.Nearest = function(id) return near[id] end
  local run, trip = ns.Exchanges.Seconds({ by = { vendor = 1 }, place = 2 })
  eq(run, T.Pace("vendor"), "one run") eq(trip, T.Way(nil, near[2]) + T.Way(near[2], near.Auctioneer), "there and on")
  eq(trip, T.Trip(2).seconds, "the same as for gold") eq(T.Trip(2).stop ~= T.Trip(5).stop, true, "two vendors of one name are two stops")
  G.place = { 5600, 0, 0, 1 } eq(math.floor(select(2, ns.Exchanges.Seconds({ by = { vendor = 1 }, place = 2 })) + 0.5), T.Pace("trip"), "there: no more than the least, as we go to the Auction House anyway")
  G.place = { 0, 0, 0, 1 }
end
do -- what every plan takes: to the Auction House from where we stand, then to the mailbox beside it and back
  G.start() G.map, G.place = 11, { 0, 0, 0, 1 }
  local ns, T = G.ns, G.ns.Time
  local function at(x) return { name = "N" .. x, map = 11, x = 0, y = 0, continent = 1, at = { x = x, y = 0 } } end
  local near = { Auctioneer = at(5600), Mailbox = at(6160) }
  ns.Nearest = function(id) return near[id] end
  eq(T.Base(), 1200, "1000 to the Auction House, and 100 each way") G.place = { 5600, 0, 0, 1 } eq(T.Base(), 240, "beside it")
  near = {} eq(T.Base(), 3 * T.Pace("trip"), "no known place: the least for each") G.place = { 0, 0, 0, 1 }
end
do -- the vendor name alone does not identify a stop
  S.two() G.fire("MERCHANT_CLOSED") G.cast, G.bag[2] = 0, 0
  local ns, x = G.ns, 570
  ns.Nearest = function(id)
    if id == 2 or id == 5 then return { name = "Trader Bob", continent = 1, at = { x = id == 2 and 560 or x, y = 0 } } end
  end
  local same = ns.Time.Left()
  x = 1120
  eq(ns.Time.Left() - same, 100, "same name at another place adds the trip between vendors")
end
