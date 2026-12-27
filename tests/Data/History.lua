-- Exercises our own scan, the prices it keeps, and what comes along from Auctionator.
local G, S = ...
local eq = G.eq
local C

local function open() G.fire("MERCHANT_CLOSED") G.fire("AUCTION_HOUSE_SHOW") end
local function prices() return OneButtonGoldDB.prices["PvP Horde"] end
local function vendor(n) for id = 1000, 999 + n do OneButtonGoldDB.vendor[id] = { price = 1 } end end
local function row(id, price, n) return { itemKey = { itemID = id }, minPrice = price, totalQuantity = n } end

do -- only what we can use, at most 100 items in one search, each once
  C = G.start() G.learn() vendor(250) for id = 1000, 1249 do G.scan[tostring(id)] = 1 end open() C.Scan()
  local asked, most = {}, 0
  for _ = 1, 3 do
    most = math.max(most, #G.wanted)
    for _, key in ipairs(G.wanted) do eq(asked[key.itemID], nil, "asked once") asked[key.itemID] = true end
    G.answer()
  end
  eq(C.Scanning(), false, "three searches for 253 items") eq(G.scans, 3, "no more") eq(most, 100, "full searches")
  for _, id in ipairs({ 1, 2, 3, 1000, 1249 }) do eq(asked[id], true, "asked for " .. id) end
  eq(OneButtonGoldCharDB.scanned, G.clock, "noted")
end

do -- the lowest price of all variants, and all that is listed
  C = G.start() G.learn() open() C.Scan()
  G.answer({ row(3, 900, 2), row(3, 700, 1), row(3, 0, 5), row(1, 100, 0) })
  eq(prices()[3].now, 700, "the cheapest") eq(prices()[3].listed, 3, "without those that only take bids") eq(prices()[1], nil, "none on sale")
end

do -- an answer in parts counts once all of it is there
  C = G.start() G.learn() open() C.Scan()
  G.answer({ row(3, 900, 2) }, true) eq(prices()[3], nil, "not yet") eq(G.pages, 1, "asks for the rest")
  G.answer({ row(3, 800, 2) }) eq(prices()[3].now, 800, "all of it") eq(prices()[3].listed, 4, "each counted once")
end

do -- the answer to a search by hand is not ours
  C = G.start() G.learn() open() C.Scan() local asked = G.wanted
  G.answer({ row(999, 5, 5) }) eq(C.Scanning(), true, "still waits") eq(prices()[999], nil, "not kept")
  G.wanted = asked G.answer() eq(C.Scanning(), false, "until its own answer")
end

do -- a lost search is asked again, but not for ever
  C = G.start() G.learn() open() C.Scan() eq(G.scans, 1, "asked")
  C.ScanOn() eq(G.scans, 1, "waits for the answer") G.clock = G.clock + 10 C.ScanOn() eq(G.scans, 2, "lost: asked again")
  G.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED") C.ScanOn() eq(G.scans, 3, "refused: asked again without the wait")
  local before = OneButtonGoldCharDB.scanned
  G.clock = G.clock + 10 C.ScanOn() eq(C.Scanning(), false, "gives up") eq(S.said("does not answer"), true, "and says so")
  eq(OneButtonGoldCharDB.scanned, before, "an unfinished scan is not a scan")
end

do -- a search by hand replaces ours, even one that finds nothing or the same items
  C = G.start() G.learn() open() C.Scan()
  C_AuctionHouse.SendBrowseQuery({}) G.answer({ row(3, 5, 5) }) eq(C.Scanning(), true, "not ours") eq(prices()[3], nil, "not kept")
  C.ScanOn() eq(G.scans, 1, "leaves it alone") G.clock = G.clock + 10 C.ScanOn() eq(G.scans, 2, "then asks again")
  G.answer() eq(C.Scanning(), false, "its own answer") eq(S.said("does not answer"), false, "nothing was lost")
end

do -- an empty answer can be a late one to another search
  C = G.start() G.learn() open() C.Scan() G.answer({}) eq(C.Scanning(), true, "not sure yet") eq(G.scans, 2, "asks once more")
  G.answer({}) eq(C.Scanning(), false, "really nothing")
end

do -- the game stays busy after a search got lost
  C = G.start() G.learn() open() C.Scan() G.throttled = true
  G.clock = G.clock + 29 C.ScanOn() eq(C.Scanning(), true, "waits") G.clock = G.clock + 1 C.ScanOn() eq(C.Scanning(), false, "but not for ever")
  G.throttled = false
end

do -- item levels of gear may still load
  C = G.start() G.learn() G.items[3], G.levels[3] = true, false open() C.Scan() eq(G.scans, 0, "waits for it")
  G.levels[3] = 42 C.ScanOn() eq(G.wanted[#G.wanted].itemLevel, 42, "asks with it")
  C = G.start() G.learn() G.items[3], G.levels[3] = true, false open() C.Scan() G.clock = G.clock + 3 C.ScanOn() eq(G.scans, 1, "one item holds up nothing for long")
end

do -- a scan that was cut off goes on where it stopped, unless that was long ago
  local function cut()
    C = G.start() G.learn() vendor(250) for id = 1000, 1249 do G.scan[tostring(id)] = 1 end open() C.Scan()
    G.clock = G.clock + 4 G.answer() G.fire("AUCTION_HOUSE_CLOSED") local n = OneButtonGoldCharDB.scan
    eq(n.ended, "closed", "how it ended") eq(n.took, 4, "how long it took") eq(n.items, 253, "of how many")
  end
  cut() G.clock = G.clock + 60 G.fire("AUCTION_HOUSE_SHOW") C.Scan() local asked = 0
  G.has(S.text(), "(39%)") for _ = 1, 2 do asked = asked + #G.wanted G.clock = G.clock + 1 G.answer() end
  eq(asked, 153, "only the rest") eq(C.Scanning(), false, "done")
  eq(OneButtonGoldCharDB.scan.took, 6, "without the break") eq(OneButtonGoldCharDB.scan.ended, "done", "and says so")
  C.Scan() G.finish() eq(G.scans, 7, "by hand it asks for all again: 2 before the break, 2 after it, 3 now")
  cut() G.clock = G.clock + G.ns.Sources.NEW G.fire("AUCTION_HOUSE_SHOW") C.Scan() G.finish() eq(G.scans, 5, "too long ago: all of them, 3 after the first 2")
end

do -- goods found since the last scan have no prices yet: the next visit asks for those only
  local function visit() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") G.second() end
  C = G.start() G.learn() vendor(150) G.scanner(true) open() G.second() G.finish() local all = G.scans
  visit() eq(G.scans, all, "just scanned")
  G.ns.Sources.live[3], G.scan["2000"] = { price = 5 }, 1
  OneButtonGoldDB.vendor[1000], OneButtonGoldDB.vendor[2000] = nil, { price = 1 }
  visit() eq(G.scans, all + 1, "as many goods as before, but another one") eq(#G.wanted, 1, "only that one") eq(G.wanted[1].itemID, 2000, "the new one")
  G.answer() eq(C.Scanning(), false, "done") eq(G.ns.Sources.live[3].price, 5, "what a check found stays until that item is read again")
  visit() eq(G.scans, all + 1, "nothing new")
  G.clock = G.clock + G.ns.Sources.NEW visit() eq(#G.wanted, 100, "later all of them again") G.finish() eq(G.ns.Sources.live[3], nil, "read again")
end

do -- what is bound is never asked for, also when the game does not know that yet after a reload
  C = G.start() G.learn() G.scanner(true) G.bind = 1 open() G.second() eq(G.scans, 0, "nothing can be sold")
  G.fire("AUCTION_HOUSE_CLOSED") G.bind = nil G.fire("AUCTION_HOUSE_SHOW") G.second() eq(G.scans, 0, "still known")
end

do -- not while the game is busy
  C = G.start() G.learn() open() G.throttled = true C.Scan() eq(G.scans, 0, "waits")
  G.throttled = false G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") eq(G.scans, 1, "at once when it can")
end

do -- gear is asked for by its item level, and last, as that may still load
  C = G.start() G.learn() G.items[3], G.levels[3] = true, 42 open() C.Scan()
  eq(G.wanted[#G.wanted].itemID, 3, "last") eq(G.wanted[#G.wanted].itemLevel, 42, "with its level") eq(G.wanted[1].itemLevel, 0, "others have none")
end

do -- prices per day: the lowest of each, for 21 days
  G.start() local source, day = G.ns.Sources, 86400
  source.Seen(9, 500, 10) source.Seen(9, 400, 30) source.Seen(9, 600, 20)
  local now, listed, lows = G.realHistory(9)
  eq(now, 600, "the last price") eq(listed, 30, "the most listed that day") eq(#lows, 1, "one day") eq(lows[1], 400, "its lowest")
  G.clock = G.clock + day eq((G.realHistory(9)), 600, "yesterday's still counts")
  G.clock = G.clock + day eq(G.realHistory(9), nil, "older does not")
  source.Seen(9, 700, 5) listed, lows = select(2, G.realHistory(9)) eq(#lows, 2, "two days") eq(listed, 5, "listed today")
  G.clock = G.clock + 21 * day source.Seen(9, 800, 5) eq(#select(3, G.realHistory(9)), 1, "old days go")
  G.clock = G.clock + 21 * day source.Prune() eq(prices()[9], nil, "so do goods nobody sells any more")
end

do -- what Auctionator knew comes along once, also when it is enabled later
  G.new() G.clock = 10 * 86400 G.login() eq(next(prices()), nil, "nothing to take over")
  Auctionator = { Database = { db = { version = 2,
    ["5"] = { m = 90, h = { ["10"] = 100, ["9"] = 80, ["11"] = 1 }, l = { ["10"] = 70 }, a = { ["10"] = 12 } }, ["gr:5:1"] = { m = 1, h = { ["10"] = 1 } }, ["6"] = "text" } } }
  AUCTIONATOR_VENDOR_PRICE_CACHE = { ["7"] = 25, __dbversion = 1 }
  G.login()
  local now, listed, lows = G.realHistory(5) table.sort(lows)
  eq(now, 90, "its price") eq(listed, 12, "how many") eq(#lows, 2, "its days") eq(lows[1], 70, "the lowest of a day") eq(lows[2], 80, "or its only one")
  eq(prices()[6], nil, "nothing it cannot read") eq(G.ns.Sources.VendorPrice(7), 25, "vendor prices too")
  Auctionator.Database.db["5"].m = 1 G.login() eq((G.realHistory(5)), 90, "only once") Auctionator, AUCTIONATOR_VENDOR_PRICE_CACHE = nil, nil
  G.login() eq((G.realHistory(5)), 90, "and stays without it")
end
