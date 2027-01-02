-- Exercises how posting deposits affect future plans.
local G, S = ...
local eq = G.eq
local line, arrive = S.line, S.arrive
local C

---------------------------------------------------------------- deposits lost on goods that expire
do
  -- Item3 costs 200 a craft and sells at 600. made: its material is made from Item6.
  local P = G.planner()
  local function plan(sold, expired, deposit, yield, made)
    return P.Plan({ { key = "r3", recipe = 1, takes = { { { key = "i" .. 1, qty = 1 } } }, gives = { { key = "i" .. 3, qty = yield or 1 } } } }, G.env({
      recipes = made and { { { key = "r1", recipe = 1, takes = { { { key = "i" .. 6, qty = 1 } } }, gives = { { key = "i" .. 1, qty = 1 } } } } } or {},
      sales = function() return sold, expired, nil, 0 end, deposit = function() return deposit end,
      vendor = function(id) if id == (made and 6 or 1) then return 200 end end,
      prices = { [3] = { now = 600, low = 600, median = 600, days = 9, listed = 5000 } } }), 1e6).lines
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
    C_AuctionHouse.CalculateCommodityDeposit = function(id, duration, n) asked = ("commodity %d %d %d"):format(id, duration, n) return not single and answer and answer * n / 10 or nil end
    C_AuctionHouse.CalculateItemDeposit = function(l, duration, n) asked = ("item %d %d %d"):format(l.id, duration, n) return answer end
    G.items[3] = single or nil OneButtonGoldDB.sales["PvP Horde"].Item3 = { sold = 49, expired = 50, priced = 0, at = G.clock, since = G.clock }
    G.meetMerchant() C.MakePlan()
    local before = line().profit / line().left
    G.bag[3], line().left, line().toPost = 10, 0, 10 arrive(3) C.Run()
    local p = G.posted[1] or {}
    return before, table.concat({ #G.posted, tostring(p[1]), tostring(p[2]), tostring(p[3]), tostring(p.how), line().toPost }, " ")
  end
  for how, single in pairs({ commodity = false, item = true }) do
    local before, posted = post(single, 500)
    eq(asked, how .. " 3 2 10", "asked for what we post") eq(OneButtonGoldDB.deposit[3], 50, "for one: " .. how) eq(posted, ("1 3 10 %d %s 0"):format(single and 999 or 1000, how), "posted, gear for 1 copper less")
    G.fire("PLAYER_LOGIN") eq(OneButtonGoldDB.deposit[3], 50, "kept after logging in again: " .. how)
    G.fire("AUCTION_HOUSE_CLOSED") G.bag[3], OneButtonGoldCharDB.listed[3], OneButtonGoldCharDB.plan = nil, nil, nil C.MakePlan()
    eq(before - line().profit / line().left, single and 25 or 0, "half of the deposits are lost: in the next plan for gear, in the first one too for bulk goods: " .. how)
    local _, same = post(single, nil) eq(OneButtonGoldDB.deposit[3], nil, "no answer, nothing recorded: " .. how) eq(same, posted, "no answer, same post: " .. how)
  end
end

do -- what posting one will cost is not what the last post cost
  C = G.start()
  local ns, db = G.ns, OneButtonGoldDB
  local answer, asked
  C_AuctionHouse.CalculateCommodityDeposit = function(id, duration, n) asked = ("%d %d %d"):format(id, duration, n) return answer and math.max(1, math.floor(answer * n)) end -- as the game rounds it
  db.deposit[3] = 50 -- posted by hand, for longer than we do
  answer = 7
  eq(ns.Sources.Deposit(3), 7, "what the game asks") eq(asked, "3 2 1000", "for as long as we post")
  answer = 0.2
  eq(ns.Sources.Deposit(3), 0.2, "cheap goods: not the whole copper that a single one costs")
  eq(db.deposit[3], 50, "what was paid stays: an auction that expires lost that much")
  answer = nil
  eq(ns.Sources.Deposit(3), 50, "no answer: the last one paid")
  db.deposit[3] = nil
  eq(ns.Sources.Deposit(3), nil, "unknown, not free")
  local P = ns.Planner
  eq(P.Expected(100, 0.5, nil, 0), P.Expected(100, 0.5, 0, 0), "a plan counts nothing for an unknown one")
  eq(P.Expected(100, 0.5, 20, 0), P.Expected(100, 0.5, 0, 0) - 10, "half of them lose a known one")
  eq(P.Expected(100, 0.5, 0, 40), P.Expected(100, 0.5, 0, 0) + 20, "a vendor still pays for what comes back")
end
