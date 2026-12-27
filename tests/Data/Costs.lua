-- Exercises the recorded cost of purchased goods.
local G, S = ...
local eq = G.eq
local line, lookUp, flip, materials = S.line, S.lookUp, S.flip, S.materials
local C

---------------------------------------------------------------- what was really paid
do
  local P = G.planner()
  -- Item3 takes 2 Item1 (Auction House, planned at 100) and 1 Item2 (vendor, 50): 250 as planned.
  local function made(price)
    C = G.start() G.learn() G.fire("MERCHANT_SHOW") C.MakePlan()
    for _ = 1, 20 do local s = C.NextStep() if not (s.run and s.text:find("Item2")) then break end C.Run() end
    G.fire("MERCHANT_CLOSED") G.market[1] = { { price, 5000 } }
    G.fire("AUCTION_HOUSE_SHOW") lookUp(3) lookUp(1) C.Run() G.fire("COMMODITY_PRICE_UPDATED", price, price * G.quote[2]) C.Run()
    G.inbox[#G.inbox].bid = price * G.quote[2]
    G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("AUCTION_HOUSE_CLOSED")
    G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") C.Run() G.deliver() G.fire("MAIL_CLOSED")
    G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") C.Run() G.profession = nil G.fire("TRADE_SKILL_CLOSE")
    eq(line().toPost, 100, "made at " .. price)
    return line()
  end
  eq(P.Floor(made(100)), 264, "bought as planned: 250 / 0.95") eq(P.Floor(made(110)), 285, "bought at the limit: 270 / 0.95")
  -- One of the two identical reagents is already paid at 180c. Buying the other at 100c
  -- looks profitable at 350c, but the craft and posting floor count both at 180c, plus the 50c vendor reagent.
  local function mixed(price)
    C = G.start() G.learn() G.bag[1] = 1 OneButtonGoldCharDB.paid[1] = 180
    G.scan["3"], G.market[3] = price, { { price, 50 } }
    G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan()
    if price == 440 then
      local planned = OneButtonGoldCharDB.plan
      G.fire("AUCTION_HOUSE_SHOW")
      if line() then lookUp(3) end
      for _ = 1, 3 do C.NextStep() G.ns.Auction.Replan() end
      eq(OneButtonGoldCharDB.plan == planned, true, "no replan at the same live price")
    end
    if not line() then return false end
    if price == 500 then
      eq(line().unitCost, 410, "the floor is what crafting will record")
      eq(line().spend, 250 * line().runs - 100, "only the missing reagents cost more gold")
    end
    G.fire("MERCHANT_SHOW") C.Run() G.fire("MERCHANT_CLOSED")
    G.fire("AUCTION_HOUSE_SHOW") lookUp(3) lookUp(1)
    C.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 100) C.Run()
    G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("AUCTION_HOUSE_CLOSED")
    G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") C.Run() G.deliver() G.fire("MAIL_CLOSED")
    G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") C.Run()
    G.profession = nil G.fire("TRADE_SKILL_CLOSE")
    G.fire("AUCTION_HOUSE_SHOW") lookUp(3) C.NextStep()
    return line() and line().held and "held" or line() and line().toPost > 0 and "ready" or "not crafted"
  end
  eq(mixed(500), "ready", "a mixed batch that covers its posting floor still goes ahead")
  eq(mixed(350), false, "do not buy and craft goods that would be held at the unchanged price")
  eq(mixed(440), false, "440c covers the craft but not the unchanged live headroom rule")
  made(110) G.scan["1"] = 40 G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan()
  local kept
  for _, l in ipairs(C.Lines()) do if l.output == 3 and l.toPost > 0 then kept = true assert(P.Floor(l) >= 285, "a new, cheaper plan keeps the floor of goods already made") end end
  eq(kept, true, "the goods are still to be posted")
  G.bag, line().toPost = {}, 0 G.fire("BAG_UPDATE_DELAYED") C.MakePlan() eq(next(OneButtonGoldCharDB.paid), nil, "forgotten once we have none")
  made(110).toPost = 0 G.scan["1"], G.bag[3] = 40, 10 C.MakePlan()
  G.bag[1], G.bag[2] = 200, 100 G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") C.Run()
  assert(P.Floor(line()) >= 285, "old and new goods together keep the higher cost")
  C = flip() G.goods[1].price = 54 C.Run() eq(P.Floor(line()), 57, "goods to resell: 54 / 0.95") eq(OneButtonGoldCharDB.paid[5], 54, "remembered for the next plan")
  -- the price counts from the confirm click, and next to a material we never paid for
  C = materials() C.Run() G.fire("COMMODITY_PRICE_UPDATED", 110, 22000) C.Run() eq(OneButtonGoldCharDB.paid[1], 110, "known before the mail")
  G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("AUCTION_HOUSE_CLOSED") G.fire("MAIL_SHOW") C.Run() G.deliver() G.fire("MAIL_CLOSED")
  G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") C.Run() eq(P.Floor(line()), 285, "own Item2 still has its planned value")
  C = G.start() G.yield = 2 G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan()
  G.bag[1], G.bag[2] = 200, 100 G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") C.Run() eq(line().unitCost, 125, "two for the price of one craft")
  for _, where in ipairs({ "bank", "mail", "listed" }) do
    C = G.start() OneButtonGoldCharDB.paid[1] = 110
    if where == "bank" then G.bank[1] = 1 else OneButtonGoldCharDB[where][1] = 1 end
    C.MakePlan() eq(OneButtonGoldCharDB.paid[1], 110, "not forgotten: " .. where)
  end
  C = flip() line().toPost, line().unitCost, OneButtonGoldCharDB.paid = 5, 90, {} C.MakePlan() eq(line().unitCost, 90, "goods from before prices were remembered")
  C = G.start() G.inbox = { { kind = "buyer", id = 1, n = 10, bid = 1100 }, { kind = "buyer", id = 1, n = 10, bid = 900 } }
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") eq(OneButtonGoldCharDB.paid[1], 110, "the highest price counts, not the last")

  for what, t in pairs({ -- the mail of a purchase: bid is for all of them
    ["ten attachments"] = { { kind = "buyer", id = 1, n = 200, stacks = 10, bid = 20000 }, 100 },
    ["partly collected"] = { { kind = "buyer", id = 1, n = 80, stacks = 4, invoice = 200, bid = 20000 }, 100 },
    ["no count on the invoice: never too low"] = { { kind = "buyer", id = 1, n = 80, stacks = 4, nocount = true, bid = 20000 }, 250 },
    ["no price"] = { { kind = "buyer", id = 1, n = 80 } },
    ["a sale is not a purchase"] = { { kind = "seller", id = 1, n = 80, bid = 20000 } },
  }) do C = G.start() G.inbox = { t[1] } G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") eq(OneButtonGoldCharDB.paid[1], t[2], what) end
end

do -- goods bought at two prices look the same: those that come back count at the dearest, not at the average
  S.bought() local mail = G.ns.Mail
  mail.Posted(5, 100, 50) mail.Posted(5, 50, 65)
  mail.Paid({ kind = "seller", item = "Item5", count = 90, unit = 1000, cash = 85500, deposit = 0 })
  mail.Returned({ kind = "expired", id = 5, item = "Item5" }, 50)
  eq(S.find(5).unitCost, 65, "never posted for less than the dearest cost") eq(OneButtonGoldCharDB.paid[5], 65, "nor counted for less")
  eq(mail.UnitCost("Item5"), 65, "the others too") mail.Returned({ kind = "expired", id = 5, item = "Item5" }, 10) eq(mail.UnitCost("Item5"), nil, "until none are left")
end

-- The Auction House stops showing an expired lot before the player collects it.
do
  C = S.bought() S.arrive(5) C.Run()
  G.owned = { { 5, 100 } } G.second()
  eq(G.ns.AtWork(), 5000, "the posted vendor stock counts at what it cost")
  G.fire("AUCTION_HOUSE_CLOSED")
  G.owned, G.inbox = {}, { { kind = "expired", id = 5, n = 100 } }
  G.fire("AUCTION_HOUSE_SHOW") G.second() C.MakePlan() G.fire("AUCTION_HOUSE_CLOSED")
  eq(G.ns.AtWork(), 0, "the expired auction is no longer listed")
  eq(S.find(5).left > 0, true, "so the new plan buys more")
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.deliver() G.fire("MAIL_CLOSED")
  eq(S.find(5).toPost, 100, "the returned stock is ready to post again")
  eq(S.find(5).left, 0, "and replaces what was still to buy")
  eq(G.ns.AtWork(), 5000, "returned stock counts toward the next plan's budget")
  C.SetLimit(5000) eq(C.Budget(), 0, "that gold is not available to spend again")
  S.arrive(5) C.Run() G.fire("AUCTION_HOUSE_CLOSED")
  eq(G.ns.AtWork(), 5000, "reposted goods count just once")
  G.inbox = { { kind = "seller", id = 5, n = 100, bid = 100000, cash = 95100, deposit = 100 } }
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.deliver() G.fire("MAIL_CLOSED")
  eq(G.ns.AtWork(), 0, "sold goods no longer count")
  C.MakePlan()
  G.inbox = { { kind = "expired", id = 5, n = 1 } }
  G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.deliver() G.fire("MAIL_CLOSED")
  eq(G.ns.AtWork(), 0, "a return from an untracked auction has no known cost")
end
