-- Defines reusable setups for integration scenarios.
local G = ...
local S = {}
local eq, has = G.eq, G.has

-- The items of a step in the window, and its note. Nil when it is not shown.
-- The items of a section and what its header tells. "vendor" and "ah": only what is bought there, of the section Buy.
-- "learn" and "farm": Worth getting without those to farm, and only those.
function S.phase(key)
  local source = (key == "vendor" or key == "ah") and key
  local lesson = key == "learn" or key == "farm"
  local function fits(i)
    if source then return i.source == source end
    local l = lesson and i.learn
    return not l or (key == "farm") == (l.farm and not G.ns.Worthwhile.Owned(l) or false)
  end
  for _, p in ipairs(G.ns.Core.Phases()) do
    if p.key == (source and "buy" or lesson and "learn" or key) then
      local items = {}
      for _, i in ipairs(p.items) do if fits(i) then items[#items + 1] = i end end
      if items[1] then return items, p.note end
    end
  end
end
function S.text() return G.ns.Core.NextStep().text end
-- The same, with the item whose price is being checked, which only the tooltip tells: "Checking Item3: why".
function S.checking()
  local step = G.ns.Core.NextStep()
  local id = step.text:match("^Checking price: (Item%d+)")
  return id and ("Checking %s: %s"):format(id, step.about) or step.text
end
function S.planned() G.ns.Core.MakePlan() return #G.ns.Core.Lines() end
function S.line() return G.ns.Core.Lines()[1] end
function S.said(part)
  for _, t in ipairs(G.said) do if t:find(part, 1, true) then return true end end
  return false
end

-- The newest log entry of this kind, and whether its reason or name has this part.
function S.entry(kind) local log = OneButtonGoldCharDB.log for i = #log, 1, -1 do if log[i].kind == kind then return log[i] end end end
function S.logged(kind, part) local e = S.entry(kind) return e ~= nil and ((e.why or "") .. " " .. (e.name or "")):find(part, 1, true) ~= nil end

-- The reason of an empty plan, as the window shows it.
function S.why(part)
  for _, w in ipairs(OneButtonGoldCharDB.plan.why or {}) do if (w[1] .. " " .. (w[2] or "")):find(part, 1, true) then return true end end
  return false
end

function S.lookUp(id) S.text() G.results(id) end
function S.arrive(id) G.fire("AUCTION_HOUSE_SHOW") S.lookUp(id) end
function S.visit(id) G.fire("AUCTION_HOUSE_CLOSED") S.arrive(id) end
function S.drop() OneButtonGoldCharDB.plan = G.ns.Planner.NewPlan() G.ns.Auction.Reset() end -- an empty plan
function S.meet() -- sees a vendor and his goods, and buys nothing: there is no plan yet
  local plan = OneButtonGoldCharDB.plan
  OneButtonGoldCharDB.plan = nil G.meetMerchant() OneButtonGoldCharDB.plan = plan
end
function S.plan() G.fire("MERCHANT_SHOW") G.ns.Core.MakePlan() end
function S.ask() G.asks = true S.arrive(5) G.ns.Core.Run() end -- Blizzard asks to confirm the post of Item5

-- A vendor sells Item5 for 50c, players sell it for 1000c.
function S.flip(stock)
  G.start()
  G.scan = { ["5"] = 1000 }
  G.market[5] = { { 1000, 50 } }
  G.goods = { { id = 5, price = 50, stock = stock or -1 } }
  S.plan()
  eq(#G.ns.Core.Lines(), 1, "one flip planned") eq(G.ns.Planner.FromVendor(S.line()), true, "a vendor flip")
  return G.ns.Core
end
function S.bought()
  S.flip()
  for _ = 1, 5 do G.ns.Core.Run() end
  G.fire("MERCHANT_CLOSED")
  eq(S.line().toPost, 100, "everything bought is to be posted")
  return G.ns.Core
end

-- A plan that needs Item1 from the Auction House. Item2 is already in the bags.
function S.materials()
  G.start()
  S.planCraft()
  G.bag[2] = 100
  OneButtonGoldCharDB.plan.bought = true -- prices were checked, see the checks before the first purchase
  S.arrive(1)
  has(S.text(), "Buy 200 Item1, 20000c")
  return G.ns.Core
end
function S.quoted() S.materials() G.ns.Core.Run() G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) return G.ns.Core end
function S.purchase()
  S.confirmed()
  G.fire("COMMODITY_PURCHASE_SUCCEEDED") G.fire("AUCTION_HOUSE_CLOSED")
  S.awaited(200, "the purchase is awaited")
  return G.ns.Core
end

function S.inboxUpdate() G.openMail() local n = OneButtonGoldCharDB.mail[1] G.closeMail() G.tick() G.looted = nil return n end -- leaves before anything is collected
function S.find(id) for _, l in ipairs(G.ns.Core.Lines()) do if l.output == id then return l end end end
function S.confirmed() S.quoted() G.ns.Core.Run() eq(G.confirmed, 1, "confirmed") return G.ns.Core end
function S.awaited(n, what) eq(OneButtonGoldCharDB.mail[1], n, what) end

-- A craft of Item3 and a flip of Item5 in one plan.
function S.two(window)
  G.start(window) G.learn()
  G.scan["5"], G.market[5], G.market[3] = 1000, { { 1000, 50 } }, { { 1000, 50 } }
  G.goods[2] = { id = 5, price = 50, stock = -1 }
  S.plan() eq(#G.ns.Core.Lines(), 2, "two products")
  return G.ns.Core
end

-- Learn a recipe and its vendor material price before planning away from the vendor.
function S.planCraft(prof)
  G.learn(prof) G.meetMerchant() G.ns.Core.MakePlan()
end

function S.bench(yield)
  G.start() G.yield = yield or 1 S.planCraft()
  G.bag[1], G.bag[2] = 1000, 1000
  return G.ns.Core
end
function S.open(prof) G.profession = prof G.fire("TRADE_SKILL_LIST_UPDATE") end

return S
