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
    G.items[3] = single or nil OneButtonGoldDB.sales.PvP.Item3 = { sold = 49, expired = 50, at = G.clock }
    G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.SetBudget(500000) C.MakePlan()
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
    eq(before - line().profit / line().left, 25, "the next plan loses half of the deposits: " .. how)
    local _, same = post(single, nil) eq(OneButtonGoldDB.deposit[3], nil, "no answer, nothing recorded: " .. how) eq(same, posted, "no answer, same post: " .. how)
  end
end
