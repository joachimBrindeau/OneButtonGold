-- Exercises what older versions saved: it is brought to the form of today once, at login.
local G = ...
local eq = G.eq

G.start()
local form = OneButtonGoldCharDB.form
assert(form and form > 0, "a new character has the form of today")

-- As saved before 27 December: no dearest cost, no price of a sale, no first day, and goods without their ID.
local function old()
  G.start()
  local char, db = OneButtonGoldCharDB, OneButtonGoldDB
  char.form, char.earned = nil, 1000
  db.bags = { 9 }
  char.lessons[78] = { key = "r78", recipe = 78, prof = "Tailoring", items = { 12, 13 }, itemsLocale = "enUS" }
  char.posted = { Item3 = { id = 3, qty = 10, cost = 2000 }, Item5 = { qty = 4, cost = 400 } }
  char.sold = { { key = "7:4:2000", name = "Item3", left = 4, due = G.clock + 60 } }
  char.cash = { copper = 0, at = G.clock - 60, sold = { Item3 = 4 } }
  db.sales["PvP Horde"].Item3 = { sold = 4, expired = 1, unit = 500, priced = 4, at = G.clock }
  db.sales.Item4 = { sold = 2, expired = 0 } -- from before each market had its own
  db.vendor[5] = { price = 100, stock = 0, who = "Vendor" }
  char.log = { { kind = "skipped", name = "2 enchants", why = G.ns.Sources.NO_TARGET, at = G.clock }, { kind = "skipped", name = "Hammer", why = "No vendor known", at = G.clock } }
  G.login(true)
  return OneButtonGoldCharDB, OneButtonGoldDB
end
local function mail(name, n, bid) G.ns.Ledger.Paid({ kind = "seller", item = name, count = n, unit = bid / n, cash = bid * 0.95, deposit = 0 }) end

do
  local char, db = old()
  local L, sale = G.ns.Ledger, db.sales["PvP Horde"].Item3
  eq(db.bags, nil, "nor the list of bags") eq(char.lessons[78].items, nil, "items found by name are forgotten")
  eq(char.form, form, "done") eq(char.log[1].kind, "targetless", "enchants left out for lack of an item say so") eq(char.log[2].kind, "skipped", "a missing tool stays one")
  eq(L.UnitCost("Item3"), 200, "what one cost on average") eq(char.posted.Item5, nil, "goods without an ID are left out")
  eq(sale.since, sale.at, "since the first day we know of") eq(sale.sold, 4, "no sale is lost") eq(sale.unit, 500, "nor its price")
  eq(db.sales.Item4.sold, 2, "nor one of no market") eq(G.ns.Sources.SoldOut(db.vendor[5]), false, "sold out, but nobody knows when")
  local _, _, coming = L.Coming() eq(coming.copper, 1900, "what the sale brings")
  G.ns.UI.Create() G.has(G.tip(OneButtonGoldLogFrame.gold), "Sold, not delivered yet 1900c")
  mail("Item3", 4, 2000) eq(char.earned, 1000, "its money was counted before") eq(db.sales["PvP Horde"].Item3.sold, 4, "and its goods too")
  mail("Item3", 5, 2500) eq(char.earned, 2375, "a new sale of the old goods counts once")
  mail("Item5", 4, 2000) eq(char.earned, 2375, "the cost of the others is unknown") eq(db.sales["PvP Horde"].Item5.sold, 4, "but their sale counts")
  G.ns.Ledger.Returned({ kind = "expired", id = 3, item = "Item3" }, 5) eq(char.posted.Item3, nil, "the rest came back") eq(char.paid[3], 200, "at what it cost")
end
do -- special offers are shared by all characters: the second one finds them in the form of today
  G.start()
  local db = OneButtonGoldDB
  db.special = { [51] = { who = "Ann", price = 5, others = { Bob = { who = "Bob", price = 7 } } }, [52] = { who = "Ann", price = 9 } }
  for _ = 1, 2 do
    OneButtonGoldCharDB.form = 5 G.login(true) -- before special offers were kept by seller
    local S = G.ns.Sources
    eq(S.SpecialOffer(51, "Ann").price, 5, "the seller seen last") eq(S.SpecialOffer(51, "Bob").price, 7, "and the others")
    eq(S.SpecialOffer(52, "Ann").price, 9, "a single seller") eq(S.SpecialOffer(52, "Bob"), nil, "nobody else")
  end
end
do -- once: what a later version saves is not touched again
  local char = old()
  char.posted.Item9 = { qty = 1, cost = 1 } G.login()
  eq(OneButtonGoldCharDB.posted.Item9 ~= nil, true, "not at the next login")
end
