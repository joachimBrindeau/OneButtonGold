-- Exercises goods of vendors nobody has visited yet.
local G = ...
local eq = G.eq
local ns

local sellers -- by item: the NPCs QuestieDB lists
local function world(price)
  G.start() ns = G.ns
  OneButtonGoldDB.vendor = {}
  sellers = { [5] = { 7 } }
  GetLibQuestieDB = function() return { Support = G.zones(), Object = {},
    Item = { vendors = function(id) return sellers[id] end },
    Npc = { name = function(id) return "Npc " .. id end, friendlyToFaction = function() return "H" end,
      spawns = function(id) return { [10] = { { id % 100, 10 } } } end } } end
  ns.Published.prices = { [5] = price or 50 }
  G.scan["5"], G.market[5] = 1000, { { 1000, 50 } }
  OneButtonGoldDB.prices[ns.market][5] = { now = 1000, day = 0, listed = 50, lows = {} } -- a scan found it. G.scan tells its price
end
local function found() return table.concat(ns.Sources.Unvisited(), " ") end

world() eq(found(), "5", "sold by a vendor, and worth more at the Auction House") eq(ns.Sources.VendorPrice(5), 50, "at Blizzard's base price")
eq(select(2, ns.Sources.VendorPrice(5)), 1, "one of them, as he may have only a few")
local offer
for _, o in ipairs((ns.Sources.Opportunities())) do if o.key == ns.VendorKey(5) then offer = o end end
eq(offer and offer.stock, 1, "a plan resells no more than that")
OneButtonGoldDB.vendor[5] = { price = 45, who = "Npc 7", at = time() } eq(ns.Sources.VendorPrice(5), 45, "a price we saw counts more") eq(found(), "", "and needs no first visit")
world() sellers[5] = nil eq(found(), "", "nobody is known to sell it") eq(ns.Sources.VendorPrice(5), nil, "so a base price alone is no offer")
do -- ForeverDB tells whether the seller has a limit. What he has at most is often sold out, so no plan counts on it before we saw it
  local function stock(vlim)
    world() ForeverDBAPI, ForeverDB = { GetDrops = function() end }, { vend = { [5] = { 7 } }, vlim = vlim }
    local goods = found()
    for _, o in ipairs((ns.Sources.Opportunities())) do if o.key == ns.VendorKey(5) then return goods, o.stock, ns.Sources.Supply(5) end end
    return goods, "no offer", ns.Sources.Supply(5)
  end
  local goods, most, price, left = stock({})
  eq(goods, "5", "worth a visit") eq(most, nil, "no limit") eq(price, 50, "also as a material") eq(left, nil, "without a limit")
  goods, most, price = stock({ [7] = { [5] = { 3, 7200 } } })
  eq(goods, "", "a few are not worth a visit") eq(most, "no offer", "nor resold") eq(price, nil, "nor a material")
  ns.char.unseen[5] = true eq(ns.Sources.Supply(5), nil, "nor when an earlier plan counted on them")
  eq(ns.Sources.VendorPrice(5), 50, "though that plan can still buy them")
  ForeverDB.vlim = {} ForeverDB.vend = {} eq(select(2, ns.Sources.Supply(5)), 1, "unknown: one")
  ForeverDBAPI, ForeverDB = nil, nil
end
do -- a limited offer that we saw counts for a day, and only when he had some
  world()
  local function seen(stock, age)
    OneButtonGoldDB.vendor[5] = { price = 45, stock = stock, who = "Npc 7", at = age and time() - age }
    local offered
    for _, o in ipairs((ns.Sources.Opportunities())) do if o.key == ns.VendorKey(5) then offered = o.stock or "any" end end
    local price, left = ns.Sources.Supply(5)
    eq(price and (left or "any"), offered, "resold and used alike")
    return offered
  end
  eq(seen(3, 60), 3, "what he had") eq(seen(3, ns.DAY + 1), nil, "others may have bought them since")
  eq(seen(0, 60), nil, "sold out") eq(seen(0, ns.DAY + 1), nil, "nobody saw him restock") eq(seen(3), nil, "nobody knows when that was")
  eq(seen(nil, 9 * ns.DAY), "any", "no limit: always there")
end
world(2000) eq(found(), "", "it costs more than it brings")
world() OneButtonGoldDB.never[ns.VendorKey(5)] = true eq(found(), "", "never suggested") OneButtonGoldDB.never[ns.VendorKey(5)] = nil
world() found() OneButtonGoldDB.never[ns.VendorKey(5)] = true eq(ns.Sources.VendorPrice(5), 50, "never to resell, but still a material at that price")
OneButtonGoldDB.never[ns.VendorKey(5)] = nil
world() ns.char.refused[5] = 0 eq(found(), "", "a vendor refused it")
world() OneButtonGoldDB.special[5] = { ["Npc 7"] = { price = 0, at = time() } } eq(found(), "", "he asks something else than gold") OneButtonGoldDB.special[5] = nil
world() sellers[5] = { 263384 } eq(found(), "", "a seller known to ask far more than the base price")
world() ns.Published.prices = nil eq(found(), "", "without the data of the release")

do -- looking again while the game still loads does not search all vendors again, unless the player moved
  world()
  local kept, looks, nearest = {}, 0, ns.NearestVendor
  ns.NearestVendor = function(...) looks = looks + 1 return nearest(...) end
  local function again() looks = 0 return table.concat(ns.Sources.Unvisited(kept), " ") end
  eq(again(), "5", "found") eq(looks, 1, "searched once") eq(again(), "5", "the same") eq(looks, 0, "without a search")
  G.place[1] = G.place[1] + 50 eq(again(), "5", "from elsewhere") eq(looks, 1, "searched from there")
  ns.char.refused[5] = 0 eq(again(), "", "refused meanwhile")
end

-- At the vendor: what he does not sell for gold is gone, and no plan leads back to him for it.
local function visit(npc, goods)
  world() found()
  G.goods, G.npc = goods, "Creature-0-0-0-0-" .. npc .. "-0"
  G.fire("MERCHANT_SHOW")
end
visit(7, { { id = 2, price = 50, stock = -1 } }) eq(OneButtonGoldDB.vendor[5].gone, true, "he does not list it") eq(found(), "", "no second visit")
visit(7, { { id = 5, price = 45, stock = -1 } }) eq(ns.Sources.VendorPrice(5), 45, "he does: now at the price he asks") eq(select(2, ns.Sources.VendorPrice(5)), nil, "and as many as he has")
visit(8, { { id = 2, price = 50, stock = -1 } }) eq(OneButtonGoldDB.vendor[5], nil, "another vendor tells nothing about it")

do -- Goods of an event: no vendor has them before it begins and once it is over, also not one we saw with them.
  local day, entries = 24 * 3600, nil
  local function event(from, to)
    world()
    G.clock = 1000000 * 60
    time = function(t) return t and os.time(t) or G.clock end
    OneButtonGoldDB.vendor[5] = { price = 2, who = "Npc 7", at = G.clock - day }
    entries = { { itemID = 5, e = 14 }, { itemID = 5, parent = { npcID = 7, parent = { e = 14 } } } }
    ATTC = { GetRawFieldContainer = function() return {} end, GetRawField = function(field, id) return field == "itemID" and id == 5 and entries or nil end,
      Modules = { Events = { GetEventActive = function() return true end, -- it begins a week early, and does not see the end
        GetEventNextSchedule = function(e) return e == 14 and { start = G.clock + from, ["end"] = G.clock + to } end } } }
    return ns.Sources.VendorBlocked(5)
  end
  eq(event(-day, 60), nil, "it runs") eq(ns.Sources.VendorPrice(5), 2, "at the price we saw")
  eq(event(-day, 0), ns.NO_EVENT, "over") eq(ns.Sources.VendorPrice(5), nil, "so nobody sells it")
  eq(event(day, 2 * day), ns.NO_EVENT, "not yet")
  entries[3] = { itemID = 5 } eq(ns.Sources.VendorBlocked(5), nil, "also known outside the event")
  entries = {} eq(ns.Sources.VendorBlocked(5), nil, "nothing known of it")
  event(-day, 0) ns.Sources.offers[5] = 2 eq(ns.Sources.VendorBlocked(5), nil, "the open window sells it")
  local function planned(from, to)
    event(from, to)
    local line = ns.Planner.NewLine({ key = ns.VendorKey(5), output = 5, yield = 1 }, { { id = 5, qty = 1, unit = 2, source = "vendor" } }, 2,
      { price = 1000, usual = 1000 })
    line.left, line.runs = 9, 9
    OneButtonGoldCharDB.plan = ns.Planner.NewPlan({ line })
    ns.Merchant.DropBlocked()
    return #ns.ToBuy()
  end
  eq(planned(-day, 60), 1, "a plan buys it while it runs") eq(planned(-day, 0), 0, "and lets go once it is over")
  ATTC = nil
end
GetLibQuestieDB = nil
