-- Exercises our own scan, and the prices it keeps.
local G, S = ...
local eq = G.eq
local C

local function open() G.fire("MERCHANT_CLOSED") G.fire("AUCTION_HOUSE_SHOW") end
local function prices() return OneButtonGoldDB.prices["PvP Horde"] end
-- variant: another item level, which the game lists in a row of its own.
local function row(id, price, n, variant) return { itemKey = { itemID = id, itemLevel = variant }, minPrice = price, totalQuantity = n } end
local function begin() C = G.start() G.learn() open() C.Scan() end

do -- everything on sale, page by page, also what no recipe needs
  begin()
  G.answer({ row(3, 900, 2), row(700, 5, 1) }, true) eq(C.Scanning(), true, "not yet") eq(G.pages, 1, "asks for the rest")
  eq(prices()[700].now, 5, "what is read is kept")
  G.answer({ row(3, 800, 2, 20) }, true) eq(G.pages, 2, "and the rest of that") G.answer({ row(701, 7, 1) })
  eq(C.Scanning(), false, "all of it") eq(G.scans, 1, "one search")
  eq(prices()[3].now, 800, "the cheapest of all pages") eq(prices()[3].listed, 4, "each counted once") eq(prices()[701].now, 7, "the last page")
  eq(OneButtonGoldCharDB.scanned, G.clock, "noted") eq(OneButtonGoldCharDB.scan.found, 3, "how many goods")
  C.Scan() G.answer({ row(3, 900, 2) }, true) eq(S.text(), "Reading prices (33%)", "compared with the last scan")
  G.answer({ row(700, 5, 1), row(701, 7, 1), row(702, 7, 1) }, true) eq(S.text(), "Reading prices (99%)", "more than last time, and not done yet")
end

do -- the lowest price of all variants, and all that is listed
  begin()
  G.answer({ row(3, 900, 2), row(3, 700, 1, 20), row(3, 0, 5, 30), row(1, 100, 0) })
  eq(prices()[3].now, 700, "the cheapest") eq(prices()[3].listed, 3, "without those that only take bids") eq(prices()[1], nil, "none on sale")
end

do -- our own auctions are no market
  local function mine(id, price, n) local r = row(id, price, n) r.containsOwnerItem = true return r end
  begin() G.answer({ row(3, 900, 5) })
  G.clock = G.clock + 3600 C.Scan() OneButtonGoldCharDB.listed[3] = 2 G.answer({ mine(3, 5000, 2) })
  eq(prices()[3].now, 900, "what only we ask is no price") eq(G.ns.Sources.Price(3).supply, 0, "and we cannot buy from ourselves")
  for _ = 1, 3 do G.clock = G.clock + G.ns.DAY C.Scan() G.answer({ mine(3, 5000, 2) }) end
  eq((G.realHistory(3)), 900, "their last price holds while only we sell, to post ours again") eq(#select(3, G.realHistory(3)), 1, "but is no new day of prices")
  G.clock = G.clock + G.ns.DAY C.Scan() G.answer({ mine(3, 800, 6) })
  eq(prices()[3].now, 800, "others sell too") eq(prices()[3].listed, 4, "only theirs count") eq(G.ns.Sources.IsGone(3), false, "so there is some to buy")
end

do -- what a later scan does not find
  begin() G.answer({ row(1, 100, 50), row(3, 900, 5) })
  local function supply() return G.ns.Sources.Price(1).supply end
  eq(supply(), nil, "on sale: no other limit")
  G.ns.Sources.live[3] = { price = 5 }
  G.clock = G.clock + 3600 C.Scan() G.answer({ row(3, 900, 5) }, true) eq(supply(), nil, "it may be on the next page") G.answer({ row(4, 9, 5) })
  eq((G.realHistory(1)), 100, "nobody sells it now: the price stays, to sell by") eq(G.ns.Sources.live[3], nil, "what a check found is old now")
  eq(supply(), 0, "but there is none to buy") C = G.login() eq(supply(), 0, "after a reload too") open()
  G.clock = G.clock + 3600 C.Scan() G.answer({ row(1, 100, 50), row(3, 900, 5) }) eq(supply(), nil, "until it is back")
end

do -- a scan that was cut off says nothing about what it did not read, and the next one reads all again
  begin() G.answer({ row(1, 100, 50), row(3, 900, 5) })
  local scanned = OneButtonGoldCharDB.scanned
  G.clock = G.clock + 60 C.Scan() G.clock = G.clock + 4 G.answer({ row(3, 800, 5) }, true) G.fire("AUCTION_HOUSE_CLOSED")
  local n = OneButtonGoldCharDB.scan
  eq(n.ended, "closed", "how it ended") eq(n.took, 4, "how long it took") eq(OneButtonGoldCharDB.scanned, scanned, "not a complete scan")
  eq(G.ns.Sources.IsGone(1), false, "it may still be on sale") eq(prices()[3].now, 800, "what it read counts")
  G.scanner(true) OneButtonGoldCharDB.scan = n G.fire("AUCTION_HOUSE_SHOW") G.second() eq(C.Scanning(), true, "the next visit scans") eq(G.scans, 3, "from the start")
  eq(OneButtonGoldCharDB.scan.last, 2, "and still knows what the last complete one found")
end

do -- a lost search is asked again, but not for ever. So is a lost page, without starting over
  begin() eq(G.scans, 1, "asked")
  C.ScanOn() eq(G.scans, 1, "waits for the answer") G.clock = G.clock + 10 C.ScanOn() eq(G.scans, 2, "lost: asked again")
  G.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED") C.ScanOn() eq(G.scans, 3, "refused: asked again without the wait")
  G.clock = G.clock + 10 C.ScanOn() eq(G.scans, 3, "three times at most") eq(C.Scanning(), false, "gives up")
  eq(S.said("does not answer"), true, "and says so")
  begin() local before = OneButtonGoldCharDB.scanned
  G.answer({ row(3, 900, 2) }, true) for i = 2, 3 do G.clock = G.clock + 10 C.ScanOn() eq(G.pages, i, "asks for that page again") end
  eq(G.scans, 1, "not for the first") G.answer({ row(1, 5, 2) }, true) eq(G.pages, 4, "an answer: patient again")
  for _ = 1, 3 do G.clock = G.clock + 10 C.ScanOn() end eq(C.Scanning(), false, "gives up")
  eq(OneButtonGoldCharDB.scanned, before, "an unfinished scan is not a scan")
end

do -- a search by hand replaces ours, even one that finds the same items
  begin()
  C_AuctionHouse.SendBrowseQuery({}) G.answer({ row(3, 5, 5) }) eq(C.Scanning(), true, "not ours") eq(prices()[3], nil, "not kept")
  C.ScanOn() eq(G.scans, 1, "leaves it alone") G.clock = G.clock + 10 C.ScanOn() eq(G.scans, 2, "then asks again")
  G.answer() eq(C.Scanning(), false, "its own answer") eq(S.said("does not answer"), false, "nothing was lost")
end

do -- an answer with far fewer goods than last time can be a late one to another search: it may not make all others gone
  begin() G.answer({}) eq(C.Scanning(), true, "nothing: not sure yet") eq(G.scans, 2, "asks once more")
  G.answer({}) eq(C.Scanning(), false, "really nothing")
  begin() G.answer({ row(1, 100, 1), row(2, 100, 1), row(3, 100, 1), row(4, 100, 1) })
  G.clock = G.clock + 60 C.Scan() G.answer({ row(3, 90, 1), row(4, 90, 1) }) eq(C.Scanning(), true, "half of them: asks once more")
  eq(G.ns.Sources.IsGone(1), false, "none is gone yet")
  G.answer({ row(1, 100, 1), row(2, 100, 1), row(3, 100, 1) }) eq(C.Scanning(), false, "its own answer")
  eq(G.ns.Sources.IsGone(1), false, "on sale") eq(G.ns.Sources.IsGone(4), true, "sold out since") eq(prices()[3].listed, 1, "counted once")
end

do -- a slow page is asked for again, and then both answers come
  local function slow(last) -- the second page comes twice, while the third is still to come
    begin() G.answer({ row(1, 100, 1), row(2, 100, 1), row(3, 100, 1), row(4, 100, 1) })
    G.clock = G.clock + 60 C.Scan() G.answer({ row(1, 100, 1) }, true)
    G.clock = G.clock + 10 C.ScanOn() eq(G.pages, 2, "asked again")
    G.answer({ row(2, 100, 7), row(2, 90, 2, 20) }, true) G.answer({ row(2, 100, 7), row(2, 90, 2, 20) }, not last)
  end
  slow() eq(prices()[2].listed, 9, "each variant counts once") eq(prices()[2].now, 90, "at the lowest price")
  eq(C.Scanning(), true, "goes on") local all = G.scans
  G.answer({ row(3, 100, 1) }) eq(C.Scanning(), true, "a page may be missing: reads all again") eq(G.scans, all + 1, "from the start")
  eq(G.ns.Sources.IsGone(4), false, "none is gone yet")
  G.answer({ row(1, 100, 1), row(2, 100, 7) }, true) G.answer({ row(3, 100, 1) })
  eq(C.Scanning(), false, "a clean answer") eq(G.ns.Sources.IsGone(4), true, "tells what is gone") eq(G.ns.Sources.IsGone(3), false, "and what is not")
  slow(true) eq(C.Scanning(), true, "also when the game takes the repeated page for the last") eq(G.ns.Sources.IsGone(3), false, "what was not read is not gone")
  -- the same again: that is enough, but it still tells nothing about the others
  G.answer({ row(1, 100, 1) }, true) G.clock = G.clock + 10 C.ScanOn() G.answer({ row(2, 100, 7) }, true) G.answer({ row(2, 100, 7) })
  eq(C.Scanning(), false, "not for ever") eq(G.ns.Sources.IsGone(3), false, "still not gone")
end

do -- a late second answer to the search itself starts the list of the game over
  begin() G.answer({ row(1, 100, 1), row(2, 100, 1), row(3, 100, 1) })
  G.clock = G.clock + 60 C.Scan() G.clock = G.clock + 10 C.ScanOn() G.answer({ row(1, 100, 1) }, true) G.answer({ row(2, 100, 1) }, true)
  G.found = { row(1, 100, 1) } G.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") eq(C.Scanning(), true, "goes on")
  local all = G.scans G.answer({ row(4, 100, 1) }) eq(G.scans, all + 1, "reads all again") eq(G.ns.Sources.IsGone(3), false, "none is gone yet")
end

do -- auctions change meanwhile, so a row may move to the next page: no reason to start over
  begin() G.answer({ row(1, 100, 1), row(2, 100, 3) }, true) G.answer({ row(2, 100, 3) })
  eq(C.Scanning(), false, "done") eq(G.scans, 1, "one search") eq(prices()[2].listed, 3, "counted once")
end

do -- our own auctions on a page that comes twice
  local function mine() local r = row(3, 800, 6) r.containsOwnerItem = true return r end
  begin() OneButtonGoldCharDB.listed[3] = 2 G.answer({ row(1, 5, 1) }, true) G.answer({ mine() }, true) G.answer({ mine() }, true)
  eq(prices()[3].listed, 4, "only what others sell, once")
end

do -- the list may be refreshed while we wait for the next page: that is no new answer
  begin() G.answer({ row(3, 900, 2) }, true)
  G.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") eq(C.Scanning(), true, "still reads") eq(prices()[3].listed, 2, "counts nothing twice")
  G.answer({ row(1, 5, 2) }) eq(C.Scanning(), false, "until the last page")
end

do -- Blizzard's list cannot take a failed search before it was shown
  G.start() local results = AuctionHouseFrame.BrowseResultsFrame
  eq(results.events.AUCTION_HOUSE_BROWSE_FAILURE, nil, "not told before") results.ItemList:Show()
  eq(results.events.AUCTION_HOUSE_BROWSE_FAILURE, true, "told from then on")
end

do -- the game stays busy after a search got lost
  begin() G.fire("AUCTION_HOUSE_BROWSE_FAILURE") C.ScanOn() eq(G.scans, 2, "a search that failed is asked again without the wait")
  begin() G.throttled = true
  G.clock = G.clock + 29 C.ScanOn() eq(C.Scanning(), true, "waits") G.clock = G.clock + 1 C.ScanOn() eq(C.Scanning(), false, "but not for ever")
  G.throttled = false
end

do -- a visit soon after a complete scan does not scan again, also with new goods: all prices are known
  C = G.start() G.learn() G.scanner(true) open() G.second() G.finish() local all = G.scans
  local function visit() G.fire("AUCTION_HOUSE_CLOSED") G.fire("AUCTION_HOUSE_SHOW") G.second() end
  OneButtonGoldDB.vendor[2000] = { price = 1 } visit() eq(G.scans, all, "just scanned")
  G.clock = G.clock + G.ns.Sources.NEW visit() eq(G.scans, all + 1, "later again")
end

do -- not while the game is busy
  C = G.start() G.learn() open() G.throttled = true C.Scan() eq(G.scans, 0, "waits")
  G.throttled = false G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") eq(G.scans, 1, "at once when it can")
end
