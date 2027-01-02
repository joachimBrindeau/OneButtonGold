-- Plays whole rounds at random, and compares what we count with what the market really has.
-- A failure names its run and what was done.
local G, S = ...
local RUNS, STEPS = tonumber(os.getenv("ONEBUTTONGOLD_RUNS")) or 150, 100 -- more runs find what is rare

local random -- new for each run
local function char() return OneButtonGoldCharDB end

---------------------------------------------------------------- the market

local lastAuction, unanswered -- unanswered: cancels the game still has to confirm: { auction, at } each
local paid, sales -- the money of all sales mailed in this run, and how many
local late -- vendor goods still on their way to the bags: { id, quantity } each
local cheapest, loss -- the least one of our Item5 cost, nil when we have none. loss: a post for less than that
local jump, total, dear -- jump: how the price moves between lookup and quote. total: the last quote. dear: a purchase that cannot pay
local lastBought -- the item of the newest purchase
local boughtAt -- when the newest one at a vendor was made
-- byHand: the player buys or posts in Blizzard's own window. failures: of mail and scans
local byHand, handBuys, failures = false, 0, 0
local own -- what that added to the gold at work since the plan was made, as a higher price counts for all we have
local scans, parts = 0, 0 -- searches of a scan that were answered, and Item1 made from Item6
local unwanted -- products refused for ever in this run, by ID: their goods are left to the player
local stopsAfter -- crafts made before the next batch is interrupted, nil when it is not
local refusals, stops = 0, 0 -- purchases a vendor refused, and batches that were interrupted
local leveled, lossy = 0, 0 -- steps with a plan that gives skill points, and posts of Item3 for less than it cost
local refusePost, refusing, refused = false, false, 0 -- the next post is refused, the game still has to say so, and how many were
local enchants, questions = 0, 0 -- casts of an enchant that makes no item, and questions about one that were answered
local checked, leveling = 0, 0 -- purchases by the button that were checked, and those of them while only leveling
-- Why the button should not have bought this now, nil when it should. Counted here from the plan, the bags and the profile,
-- not with what the addon buys by: a mistake there must not excuse itself.
local function needless(id, n, unit)
  local need, toPost, useful, held = 0, 0, char().mode ~= "leveler", char().mode ~= "cleaner"
  checked = checked + 1
  if char().mode == "leveler" then leveling = leveling + 1 end
  for _, l in ipairs(char().plan and char().plan.lines or {}) do
    if l.output == id and not l.part then toPost = toPost + l.toPost end
    for _, i in ipairs(l.left > 0 and l.inputs or {}) do
      if i.id == id and G.ns.Planner.FromVendor(l) then
        if char().mode == "leveler" then return ("bought %d Item%d to resell while only leveling"):format(n, id) end
        if char().mode == "cleaner" then return ("bought %d Item%d to resell while cleaning"):format(n, id) end
        if n > l.left then return ("bought %d Item%d to resell, planned %d"):format(n, id, l.left) end
        return unit > i.unit * 1.1 + 0.001 and ("bought Item%d at %s, planned at %s"):format(id, unit, i.unit) or nil
      elseif i.id == id then
        need = need + i.qty * l.left
        for _, other in ipairs(l.inputs) do -- Item1 can be made from Item6
          for _, of in ipairs({ other.id, other.id == 1 and 6 or nil }) do held = held or (G.bag[of] or 0) + (G.bank[of] or 0) + (char().mail[of] or 0) > 0 end
        end
        held = held or l.part
        useful = useful or l.part or (char().recipes[l.recipe].points or 0) > 0
        for _, other in ipairs(l.inputs) do useful = useful or (char().paid[other.id] or 0) > 0 end -- it was begun
      end
    end
  end
  if not useful then return ("bought %d Item%d for a craft without skill while only leveling"):format(n, id) end
  if not held then return ("bought %d Item%d for a craft that uses nothing we have"):format(n, id) end
  local have = math.max(0, (G.bag[id] or 0) + (G.bank[id] or 0) - toPost)
  for _, m in ipairs(G.inbox) do if m.kind == "buyer" and m.id == id then have = have + m.n end end
  if n > need - have then return ("bought %d Item%d, needed %d and had %d"):format(n, id, need, have) end
end
-- With G.slow, vendor goods arrive later. Once per run: a login keeps the vendor.
local function openVendor()
  local buy = BuyMerchantItem
  BuyMerchantItem = function(i, n)
    local g = G.goods[i]
    if not byHand then dear = dear or needless(g.id, n, g.price) end
    if g.refused then refusals = refusals + 1 return buy(i, n) end
    lastBought, boughtAt = g.id, G.clock
    if g.id == 5 then cheapest = math.min(cheapest or g.price, g.price) end
    buy(i, n)
    if G.slow then table.insert(late, { G.goods[i].id, n }) end
  end
end
-- Each stack that arrives can start the next one.
local function deliverGoods() while late[1] do G.add(unpack(table.remove(late, 1))) end end
local quotes, payments = 0, {} -- of this visit to the Auction House, still without an answer: how many quotes, and the payments, { id, quantity } each
local answerCancels
-- Posts become auctions, and cancelled goods come back by mail. Again after each login, which makes a new Auction House.
local function openMarket()
  quotes, payments = 0, {}
  local start = C_AuctionHouse.StartCommoditiesPurchase
  C_AuctionHouse.StartCommoditiesPurchase = function(...) quotes = quotes + 1 return start(...) end
  local post, cancel = C_AuctionHouse.PostCommodity, C_AuctionHouse.CancelAuction
  local craft = C_TradeSkillUI.CraftRecipe
  C_TradeSkillUI.CraftRecipe = function(id, n)
    local made = math.min(n, stopsAfter or n)
    stopsAfter = nil
    if id ~= 80 then craft(id, made) end
    for _ = 1, id == 80 and made or 0 do
      G.bag[6], parts = G.bag[6] - 1, parts + 1
      G.add(1, 1) G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id)
    end
    if made < n then stops = stops + 1 G.fire("UNIT_SPELLCAST_INTERRUPTED", "player", "g", id) end
  end
  local enchant = C_TradeSkillUI.CraftEnchant
  C_TradeSkillUI.CraftEnchant = function(id, n, reagents, loc) -- recipe 90 takes one Item1
    local g = G.gear[loc.guid]
    if not g.bound or g.his then dear = "enchanted what it must leave alone" end
    enchants = enchants + 1
    return enchant(id, n, reagents, loc)
  end
  local confirm = C_AuctionHouse.ConfirmCommoditiesPurchase
  C_AuctionHouse.ConfirmCommoditiesPurchase = function(id, n)
    local l = G.ns.Line(3) -- two Item1, bought here or made from one Item6 each, and Item2 at 50 from the vendor
    local pays = l and l.left > 0 and total / n * 2 + 50 <= (l.price * 0.95 + (l.loss or 0)) * l.yield + 0.001
    local skill = G.ns.Line(nil, "r90")
    pays = pays or skill and skill.left > 0 and total / n <= char().loss + 0.001
    if not pays and not byHand and not G.ns.Line(1) then dear = "bought materials for more than the product earns" end
    if not byHand then dear = dear or needless(id, n, total / n) end
    lastBought, G.gold = id, G.gold - total
    payments[#payments + 1] = { id, n }
    return confirm(id, n)
  end
  C_AuctionHouse.PostCommodity = function(loc, duration, n, unit)
    if refusePost then -- the addon still sees the call, but nothing leaves the bags
      local asks = G.asks
      refusePost, refusing, refused, G.asks = false, true, refused + 1, true
      post(loc, duration, n, unit)
      G.asks = asks
      table.remove(G.posted)
      return
    end
    lastAuction = lastAuction + 1
    if G.quest[loc.id] then dear = "posted a quest item" end
    if loc.id == 5 and unit * 0.95 < cheapest - 0.001 then loss = ("posted at %d what cost %d"):format(unit, cheapest) end
    local under = loc.id == 3 and (char().paid[3] or 0) - unit * 0.95 or 0 -- each gives one skill point
    if under > 0.001 then lossy = lossy + 1 end
    if not byHand and under > (char().loss or 0) + 0.001 then loss = ("posted at %d what cost %d, with %d to lose"):format(unit, char().paid[3], char().loss or 0) end
    table.insert(G.owned, { loc.id, n, total = unit, auction = lastAuction })
    return post(loc, duration, n, unit)
  end
  C_AuctionHouse.CancelAuction = function(auction)
    cancel(auction)
    for i, o in ipairs(G.owned) do
      if o.auction == auction and not o.sold then
        table.remove(G.owned, i)
        table.insert(G.inbox, { kind = "cancelled", id = o[1], n = o[2] })
        table.insert(unanswered, { auction = auction, at = G.clock })
        return
      end
    end
    answerCancels() -- the server answers in the order it was asked
    G.fire("AUCTION_HOUSE_SHOW_ERROR", Enum.AuctionHouseError.ItemNotFound) -- sold meanwhile: refused
  end
end
function answerCancels()
  local cancels = unanswered
  unanswered = {}
  for _, c in ipairs(cancels) do G.fire("AUCTION_CANCELED", c.auction % 2 == 0 and c.auction or 0) end -- the game may not say which
end
-- New mail about our auctions, and the game tells.
local function send(mail)
  table.insert(G.inbox, mail)
  G.fire("UPDATE_PENDING_MAIL")
  if G.ns.at.mail then G.fire("MAIL_INBOX_UPDATE") end -- an open inbox shows it
end
local function answerPost() if refusing then refusing = false G.fire("AUCTION_HOUSE_POST_ERROR") end end
local function answerLookup() -- in the order they were asked
  while G.searches[1] do
    local id = table.remove(G.searches, 1)
    if G.market[id] then G.results(id) end
  end
end
local function answerQuote()
  local unit = math.floor(G.market[G.quote[1]][1][1] * jump)
  total = unit * G.quote[2]
  quotes = math.max(0, quotes - 1)
  G.fire("COMMODITY_PRICE_UPDATED", unit, total)
end
local function pay(o, total)
  local cash = math.floor(total * 0.95)
  paid, sales = paid + cash, sales + 1
  send({ kind = "seller", id = o[1], n = o[2], bid = total, cash = cash })
end
-- One of our running auctions, and its place in the list. Nil when there is none.
local function running()
  local places = {}
  for i, o in ipairs(G.owned) do if not o.sold then places[#places + 1] = i end end
  local i = #places > 0 and places[random(#places)]
  if i then return G.owned[i], i end
end
-- It ends before we look at the Auction House again: only the mail tells.
local function ends(sold)
  local o, i = running()
  if not o then return end
  table.remove(G.owned, i)
  if sold then return pay(o, o.total * o[2]) end
  send({ kind = "expired", id = o[1], n = o[2] })
  if G.ns.at.ah then G.fire("AUCTION_HOUSE_AUCTIONS_EXPIRED", o.auction) end -- told only while we are there
end
-- It sells, and the Auction House shows that until the money is mailed. The price is then for all of them.
local function sells()
  local o = running()
  if not o then return end
  o.sold, o.total, o.wait = true, o.total * o[2], 3600
  G.fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION")
end
local function payout()
  deliverGoods() answerCancels()
  for i = #G.owned, 1, -1 do if G.owned[i].sold then pay(G.owned[i], G.owned[i].total) table.remove(G.owned, i) end end
  G.clock = G.clock + 3600
end

---------------------------------------------------------------- the player

local function leave()
  answerPost()
  G.looted = nil -- no mail is taken once the mailbox is closed
  quotes, payments = 0, {}
  G.leave()
  deliverGoods() -- they are faster than the way to the next place
end
local function auctionHouse() leave() G.fire("AUCTION_HOUSE_SHOW") G.second() G.finish() end
-- Mail leaves the inbox, and the game tells.
local function takeMail()
  G.deliver()
  if G.ns.at.mail then G.fire("MAIL_INBOX_UPDATE") end
end
local function mailbox() leave() G.openMail() takeMail() end
local vendorSales = 0 -- goods that the button sold to a vendor while cleaning
-- Nothing that must stay is sold: the game sells a stack when it is used at a vendor.
local function guardSales()
  local use = C_Container.UseContainerItem
  C_Container.UseContainerItem = function(b, s)
    local info = b ~= 6 and C_Container.GetContainerItemInfo(b, s)
    if info and char().mode == "cleaner" then
      vendorSales = vendorSales + 1
      if info.isBound or G.quest[info.itemID] or G.ns.db.never["v" .. info.itemID] then dear = "sold Item" .. info.itemID .. ", which must stay" end
    end
    return use(b, s)
  end
end
local function vendor() leave() G.fire("MERCHANT_SHOW") end
local function profession() leave() S.open("Leatherworking") end
local function wait(seconds)
  if unanswered[1] and G.clock + seconds - unanswered[1].at >= G.ns.ANSWER then answerCancels() end -- the server is never that late
  G.clock = G.clock + seconds G.second() G.tick()
end
-- A scan takes a few steps, so that other things can happen meanwhile.
local function answerScan()
  if not (G.ns.Core.Scanning() and G.wanted) then return wait(1) end
  scans = scans + 1
  G.answer()
end
local function toBank(id) -- some or all of them. What is soulbound stays in the bags
  local n = G.unbound(id)
  if n == 0 then return end
  if random(2) == 1 then n = random(n) end
  G.bank[id] = (G.bank[id] or 0) + n
  G.add(id, -n)
end
local wears = 0 -- goods the player put on, which nobody can post any more
local function wear(id)
  if G.unbound(id) == 0 then return end
  G.bound[id], wears = (G.bound[id] or 0) + 1, wears + 1
  G.fire("BAG_UPDATE_DELAYED")
end
-- The player sells or uses some by hand. Not while a post is on its way: the game could not tell which of them left.
local gone, uses = {}, 0 -- goods to sell that left so, by ID: only the next visit to the Auction House finds out
local swapped = {} -- how many were used while more came from a vendor, by ID: those that came look like the same goods coming back
local function use(id)
  local n = math.min(G.unbound(id), random(30))
  if n == 0 or refusing then return end
  gone[id], uses = (gone[id] or 0) + n, uses + 1
  local coming = 0
  for _, l in ipairs(late) do if l[1] == id then coming = coming + l[2] end end
  swapped[id] = (swapped[id] or 0) + math.min(n, coming)
  G.add(id, -n)
end
local function fromBank()
  for id = 1, 5 do G.bag[id], G.bank[id] = (G.bag[id] or 0) + (G.bank[id] or 0), 0 end
  G.fire("BAG_UPDATE_DELAYED")
end
local function openBank() leave() G.fire("BANKFRAME_OPENED") G.fire("BANKFRAME_CLOSED") end
local function click() G.ns.Core.Run() end
local function someFromBank()
  local id = random(5)
  local n = G.bank[id] or 0
  if n == 0 then return end
  n = random(n)
  G.bank[id] = G.bank[id] - n
  G.add(id, n)
end

-- What the player spends by hand is at work from then on. It can be more: the highest price counts for all we have.
local function atWork(worked, spent)
  local missing = worked + spent - G.ns.AtWork()
  if missing > 1 then error("of " .. spent .. " spent by hand, " .. missing .. " is not at work", 0) end
end
-- The player buys some Item1 in Blizzard's own window. That may cost more than the plan allows.
local function buyByHand()
  local text = S.text()
  if not G.ns.at.ah or G.ns.Core.Scanning() or text:find("^Buying ") or text:find("^Getting ") then return end
  local n = random(20)
  C_AuctionHouse.StartCommoditiesPurchase(1, n) answerQuote()
  if total > G.gold then return end
  byHand, handBuys = true, handBuys + 1
  local worked, gold = G.ns.AtWork(), G.gold
  C_AuctionHouse.ConfirmCommoditiesPurchase(1, n)
  byHand = false
  atWork(worked, gold - G.gold)
end
-- The player posts some goods in Blizzard's own window: of the plan, skipped, or others we paid for.
local handPosts = 0
local function postable(id) return math.min(char().paid[id] and math.huge or G.ns.ToPost(id), G.unbound(id)) end
local function postByHand()
  local id = ({ 1, 3, 5 })[random(3)]
  local n = postable(id)
  if n == 0 or not G.ns.at.ah or refusePost or S.text():find("^Posting ") then return end
  local worked, p = G.ns.AtWork(), char().posted["Item" .. id]
  -- Some ended, and only their mail will tell: until then the average cost is over those too.
  local ended = p and p.qty > (char().listed[id] or 0) + G.ns.Returning(id)
  n, handPosts, G.asks = random(n), handPosts + 1, true -- they leave the bags a moment later
  byHand = true
  C_AuctionHouse.PostCommodity({ id = id }, 2, n, 1000)
  G.asks, byHand = nil, false
  G.add(id, -n)
  local lost = worked - G.ns.AtWork()
  if not ended and math.abs(lost) > 1 then error("posting " .. n .. " Item" .. id .. " by hand took " .. lost .. " from the gold at work", 0) end
end
-- Two posts by hand before the first goods leave the bags. The game may refuse one, without saying which.
local quickPosts = 0
local function postTwice()
  if refusePost or refusing then return end
  if not G.ns.at.ah then auctionHouse() end
  if S.text():find("^Posting ") then return end
  local sent = {}
  for _, id in ipairs({ 1, 3, 5 }) do
    local n = postable(id)
    if n > 0 and #sent < 2 then sent[#sent + 1] = { id = id, n = random(n) } end
  end
  if #sent == 1 and sent[1].n > 1 then -- the same goods, in two parts
    local p = sent[1]
    local part = random(p.n - 1)
    p.n, sent[2] = p.n - part, { id = p.id, n = part }
  end
  if #sent < 2 then return end
  quickPosts = quickPosts + 1
  local fails = random(3) -- the third: none
  G.asks, byHand = true, true
  for i, p in ipairs(sent) do
    refusePost = i == fails
    C_AuctionHouse.PostCommodity({ id = p.id }, 2, p.n, 1000)
  end
  G.asks, byHand = nil, false
  answerPost()
  for i, p in ipairs(sent) do
    local before = char().listed[p.id] or 0
    if i ~= fails then
      G.add(p.id, -p.n)
      if (char().listed[p.id] or 0) < before + p.n then error("a quick post of Item" .. p.id .. " was not counted", 0) end
    end
  end
end
-- How many of an item the plan still needs from a vendor, to resell or as a material.
local function wanted(id)
  local l = G.ns.Line(id)
  if l and G.ns.Planner.Resells(l) then return l.left end
  for _, s in ipairs(G.ns.Shortages()) do if s.id == id then return s.qty end end
  return 0
end
-- How many of these goods the player buys by hand.
local function handful(g)
  local stock = g.stock or -1
  return math.min(wanted(g.id), random(20), stock < 0 and 20 or stock) -- nothing left when it became too dear
end
-- He buys these by hand: { i = place at the vendor, g = goods, n } each. The goods reach the bags a moment later.
-- refused: the one the vendor then refuses, without saying which.
local function buysByHand(goods, refused)
  local slow, worked, gold = G.slow, G.ns.AtWork(), G.gold
  G.slow, byHand = true, true
  for _, b in ipairs(goods) do BuyMerchantItem(b.i, b.n) end
  byHand, G.slow = false, slow
  if refused then
    for i, l in ipairs(late) do if l[1] == refused.g.id then table.remove(late, i) break end end
    G.gold = G.gold + refused.n * refused.g.price
    G.fire("UI_ERROR_MESSAGE", 1, ERR_INV_FULL)
  end
  deliverGoods()
  atWork(worked, gold - G.gold)
  own = own + math.max(0, G.ns.AtWork() - worked)
end
-- The player buys some of the planned Item5 or Item2 in the vendor's own window: the bags were full on arrival, so we could not.
local vendorBuys = 0
local function vendorByHand()
  local id = wanted(5) > 0 and 5 or 2
  if wanted(id) == 0 then return end
  for i, g in ipairs(G.goods) do
    if g.id == id and not g.refused then
      g.refused = ERR_INV_FULL vendor() g.refused = nil
      local n = handful(g)
      if n <= 0 or n * g.price > G.gold or S.text():find("^Buying ") then return end
      vendorBuys = vendorBuys + 1
      return buysByHand({ { i = i, g = g, n = n } })
    end
  end
end
-- Two purchases by hand at the vendor, of Item5 and Item2, before the first goods arrive. He may refuse one, without saying which.
local quickBuys = 0
local function vendorTwice()
  if wanted(5) == 0 or wanted(2) == 0 then return end
  local goods = {}
  for i, g in ipairs(G.goods) do if (g.id == 5 or g.id == 2) and not g.refused then goods[#goods + 1] = { i = i, g = g } end end
  if #goods < 2 then return end
  for _, b in ipairs(goods) do b.g.refused = ERR_INV_FULL end
  vendor()
  for _, b in ipairs(goods) do b.g.refused = nil end
  local cost = 0
  for _, b in ipairs(goods) do
    b.n = handful(b.g)
    if b.n <= 0 then return end
    cost = cost + b.n * b.g.price
  end
  if cost > G.gold or late[1] or S.text():find("^Buying ") then return end
  if random(2) == 1 then goods[1], goods[2] = goods[2], goods[1] end
  quickBuys = quickBuys + 1
  buysByHand(goods, goods[random(3)]) -- the third: none
end
-- The player sells some goods to the vendor by hand, and buys them back at once.
local buybacks = 0
local function buyBack()
  if refusing or late[1] then return end
  vendor()
  if late[1] or S.text():find("^Buying ") then return end
  local id = ({ 1, 3, 5 })[random(3)]
  local n = math.min(G.unbound(id), random(30))
  if n == 0 then return end
  local worked, line = G.ns.AtWork(), G.ns.Line(id)
  local left, toPost = line and line.left, line and line.toPost
  buybacks = buybacks + 1
  G.add(id, -n) S.text() G.add(id, n)
  if math.abs(G.ns.AtWork() - worked) > 1 then error("selling and buying back Item" .. id .. " changed the gold at work", 0) end
  if line and G.ns.Line(id) == line and (line.left ~= left or line.toPost ~= toPost) then error("selling and buying back Item" .. id .. " changed its line", 0) end
end
-- The player crafts some of a planned product or part in Blizzard's own window.
local handCrafts = 0
local function craftByHand()
  local lines = {}
  for _, l in ipairs(G.ns.Lines()) do if l.output and l.recipe and G.ns.Craft.Craftable(l) > 0 then lines[#lines + 1] = l end end
  if #lines == 0 then return end
  local l = lines[random(#lines)]
  leave() S.open(l.prof)
  local n = G.ns.Craft.Craftable(l) -- opening it can change the plan
  if n == 0 then return end
  handCrafts = handCrafts + 1
  local worked = G.ns.AtWork()
  C_TradeSkillUI.CraftRecipe(l.recipe, random(n))
  local lost = worked - G.ns.AtWork() -- it can rise: the highest price counts for all we have
  if lost > 1 then error("crafting Item" .. l.output .. " by hand took " .. lost .. " from the gold at work", 0) end
end
-- The player takes a mail himself, or one of its attachments, while we wait for another one or have no room for it.
local handMails = 0
local function mailByHand()
  leave() G.openMail()
  local i = #G.inbox > 0 and random(#G.inbox)
  if not i or i == G.looted then return takeMail() end
  local m = G.inbox[i]
  handMails = handMails + 1
  local looted = G.looted
  TakeInboxItem(i, 1) G.looted = looted -- the mail window calls it for each click. Its goods come below
  if m.kind ~= "seller" and m.n > 1 and random(2) == 1 then
    local part = random(m.n - 1)
    m.invoice, m.n = m.invoice or m.n, m.n - part -- the invoice still tells how many were bought
    G.add(m.id, part)
  else
    table.remove(G.inbox, i)
    if G.looted and G.looted > i then G.looted = G.looted - 1 end -- the others move up
    if m.kind ~= "seller" then G.add(m.id, m.n) end
  end
  G.fire("MAIL_INBOX_UPDATE")
  if random(2) == 1 then takeMail() end
end
-- The mailbox closes while a mail is being taken, and is opened again before the next look. The mail may have left just before.
local reopened = 0
local function reopenMail()
  leave() G.openMail()
  local i = G.looted
  if not i then return end
  reopened = reopened + 1
  G.looted = nil
  G.closeMail()
  if random(2) == 1 then
    local m = table.remove(G.inbox, i)
    if m.kind ~= "seller" then G.add(m.id, m.n) end
  end
  local inbox = G.inbox
  G.inbox = {} G.fire("MAIL_SHOW") G.tick() -- not loaded yet
  G.inbox = inbox G.fire("MAIL_INBOX_UPDATE")
  if random(2) == 1 then takeMail() end
end
local function mailFails()
  leave() G.openMail()
  if not G.looted then return end
  G.looted, failures = nil, failures + 1
  G.fire("MAIL_FAILED") G.tick()
end
local function scanFails()
  if not (G.ns.Core.Scanning() and G.wanted) then return end
  G.wanted, failures = nil, failures + 1
  G.fire("AUCTION_HOUSE_BROWSE_FAILURE")
end

-- A payment goes through. The game names it before or after it says so.
local function answerPay()
  local p = table.remove(payments, 1)
  local first = p and random(2) == 1
  if first then G.fire("COMMODITY_PURCHASED", p[1], p[2]) end
  G.fire("COMMODITY_PURCHASE_SUCCEEDED")
  if p and not first then G.fire("COMMODITY_PURCHASED", p[1], p[2]) end
end
-- The server refuses the purchase we wait for, sometimes only after the button stopped waiting.
-- It does not say which one it refused: the answers to the others tell.
local lateRefusals, unclear = 0, 0
local function refuse()
  local m, p = G.inbox[#G.inbox], payments[#payments]
  if not (p and G.ns.at.ah and S.text():find("^Buying ") and m and m.kind == "buyer" and m.id == p[1] and m.n == p[2]) then return end
  table.remove(G.inbox)
  table.remove(payments)
  if random(2) == 1 then C_AuctionHouse.StartCommoditiesPurchase(1, random(20)) end -- the player asks for another price meanwhile
  if random(2) == 1 then lateRefusals = lateRefusals + 1 wait(11) S.text() end
  if quotes > 0 or payments[1] then unclear = unclear + 1 end
  G.fire("COMMODITY_PURCHASE_FAILED")
  while quotes > 0 do answerQuote() end
  while payments[1] do answerPay() end
end
local function price(id, copper, n) G.market[id], G.scan[tostring(id)] = { { copper, n } }, copper end
-- Something changes at the vendor of Item5, who shows it when we are there.
local function vendorChanges(change)
  for _, g in ipairs(G.goods) do if g.id == 5 then change(g) end end
  if G.ns.at.merchant then G.fire("MERCHANT_UPDATE") end
end
local function serverReady()
  G.throttled = false
  G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
end

-- Does what the button says.
local PLACES = { { "^No answer yet", auctionHouse }, { "^Collecting mail", function() takeMail() wait(1) end }, { "^Reading prices", answerScan },
  { "^Go to the Auction House", auctionHouse }, { "at the Auction House$", auctionHouse }, { "at a mailbox$", mailbox }, { "from your bank$", fromBank },
  { "^Open your bank", openBank }, { "^Sell .+ to ", vendor }, { "^Buy ", vendor }, { "^Free ", function() G.slots = 60 end }, { "^Getting final price", answerQuote },
  { "^Buying ", function()
    if late[1] then return deliverGoods() end
    if G.ns.at.ah and random(5) == 1 then refuse() end -- when it did, the button no longer waits
    if not S.text():find("^Buying ") then return end
    if G.ns.at.ah then answerPay() else wait(1) end -- some were used as they came: it gives up on those
  end }, { "^Cancelling ", answerCancels }, { "^Posting ", answerPost } }
local agrees -- the player says yes to every question
local function answerEnchant()
  if G.question then questions = questions + 1 G.answerEnchant(agrees or random(3) > 1) end
end
local function follow()
  local step = G.ns.Core.NextStep()
  if step.text:find("^Answer the question") then return answerEnchant() end
  if step.text:find("^Craft ") and G.ns.Settling() then return wait(1) end -- the button waits for the last craft
  if step.text:find("^Craft ") and random(3) == 1 then return craftByHand() end -- materials rarely wait for long
  if step.run then return click() end
  local unread = step.text:match("^Open (%a+)$") -- the Leveler mode reads each profession again
  if unread then leave() S.open(unread) return G.frameEnds() end
  if step.spell then leave() S.open(step.about:match("Opens (%a+)")) return click() end
  for _, p in ipairs(PLACES) do if step.text:find(p[1]) then return p[2]() end end
  answerLookup() wait(1)
end

-- What can happen, and how often.
local ACTS = {
  { 60, "follow", follow }, { 6, "click", click }, { 6, "lookup", answerLookup },
  { 3, "Auction House", auctionHouse }, { 3, "mailbox", mailbox }, { 3, "vendor", vendor }, { 3, "profession", profession }, { 1, "leave", leave },
  { 3, "wait", function() wait(1) end }, { 1, "long wait", function() deliverGoods() answerCancels() wait(11) end }, { 2, "answer cancels", answerCancels },
  { 4, "sold", function() ends(true) end }, { 4, "expired", function() ends() end }, { 5, "sale shows", sells }, { 3, "payout", payout },
  { 1, "undercut", function()
    local o = running()
    if o then G.market[o[1]] = { { math.max(60, o.total - random(50)), 50 } } G.scan[tostring(o[1])] = G.market[o[1]][1][1] end
  end },
  { 4, "cancel by hand", function() local o = running() if G.ns.at.ah and o then C_AuctionHouse.CancelAuction(o.auction) end end },
  { 2, "to the bank", function() leave() G.fire("BANKFRAME_OPENED") toBank(random(5)) G.fire("BANKFRAME_CLOSED") end }, { 1, "from the bank", function() leave() fromBank() end }, { 2, "some from the bank", function() leave() someFromBank() end },
  { 3, "slow vendor", function() G.slow = not G.slow end }, { 4, "purchase refused", refuse },
  { 2, "another addon searches", function() if G.ns.at.ah then C_AuctionHouse.SendBrowseQuery({}) G.wanted = nil end end },
  { 2, "scan answer lost", function() if G.ns.Core.Scanning() then G.wanted = nil end end },
  { 1, "price crash", function() price(random(2) == 1 and 3 or 5, 20, 500) end }, { 2, "prices recover", function() price(3, 1000, 50) price(5, 1000, 50) end },
  { 8, "bags", function() G.slots = random(7) - 1 end }, { 4, "wear", function() wear(random(2) == 1 and 3 or 5) end },
  { 3, "use goods", function() use(random(2) == 1 and 3 or 5) end }, { 2, "use materials", function() use(random(2)) end },
  { 3, "post refused", function() refusePost = true end },
  { 3, "buy by hand", buyByHand }, { 8, "post by hand", postByHand }, { 6, "post twice", postTwice }, { 6, "vendor by hand", vendorByHand }, { 14, "vendor twice", vendorTwice }, { 3, "buy back", buyBack }, { 12, "mail by hand", mailByHand }, { 3, "mail reopened", reopenMail }, { 3, "mail fails", mailFails }, { 2, "scan fails", scanFails },
  { 2, "no quote", function() if S.text():find("^Getting final price") then quotes = math.max(0, quotes - 1) G.fire("COMMODITY_PRICE_UNAVAILABLE") end end },
  { 2, "lookup dropped", function() if G.ns.at.ah then G.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED") end end },
  { 3, "loot", function() -- Item4 is worth more at a vendor or at the Auction House, Item7 is for a quest
    G.quest[7] = true price(4, random(2) == 1 and 20 or 300, 500) price(7, 1000, 50)
    G.add(4, random(30)) G.add(7, 1)
  end },
  { 3, "skip", function() local l = G.ns.Lines()[1] if l then G.ns.Core.Skip(l) end end },
  { 4, "skip the step", function() G.ns.Core.SkipStep(G.ns.Core.NextStep()) end },
  { 1, "never", function() local l = G.ns.Lines()[1] if l and not l.part then unwanted[l.output or l.key] = true G.ns.Core.Skip(l, true) end end },
  { 2, "allow again", function() for key in pairs(G.ns.db.never) do G.ns.Core.Never(key) end end },
  { 3, "refresh", function() G.ns.Core.RefreshPlan() end }, -- the button in the settings
  { 3, "mode", function() G.ns.Core.SetProfile(({ "crafter", "earner", "leveler", "learner", "cleaner" })[random(5)]) end },
  { 2, "recipes turn grey", function() if G.skill then G.skill.color = 3 end end }, { 2, "recipes give skill", function() if G.skill then G.skill.color = 0 end end },
  { 1, "plan", function() G.ns.Core.MakePlan() end },
  { 3, "vendor price", function() vendorChanges(function(g) g.price = 40 + random(30) end) end },
  { 2, "few in stock", function() vendorChanges(function(g) g.stock = random(40) - 1 end) end },
  { 2, "stock is back", function() vendorChanges(function(g) g.stock = -1 end) end },
  { 2, "vendor refuses", function()
    local why = random(2) == 1 and ERR_INV_FULL or ERR_PURCHASE_LEVEL_TOO_LOW:format(20)
    vendorChanges(function(g) g.refused = why end)
  end },
  { 2, "vendor sells again", function() vendorChanges(function(g) g.refused = nil end) G.fire("PLAYER_LEVEL_UP") end },
  { 10, "craft stops", function() stopsAfter = random(6) - 1 end },
  { 1, "his own enchant", function() local g = G.gear.b if g then g.enchant, g.his = 7, true end end },
  { 2, "new gear", function() if G.gear.b then G.gear.b = { bound = random(3) > 1 } end end }, { 2, "answer", answerEnchant },
  { 2, "server busy", function() G.throttled = true end }, { 4, "server ready", serverReady },
  { 2, "ore price", function() price(6, 20 + random(120), 5000) end },
  { 3, "product near cost", function() price(3, 150 + random(250), 5000) end },
  { 3, "price near cost", function() price(5, 45 + random(35), 500) end },
  { 1, "material price", function() price(1, 60 + random(900), 500) end }, { 2, "material price recovers", function() price(1, 100, 500) end },
  { 2, "quote jumps", function() jump = 0.5 + random(20) / 10 end }, { 2, "quote calm", function() jump = 1 end },
  { 4, "reload", function() -- changes nothing
    leave()
    -- A vendor purchase keeps its line until its wait ends, also when some were used as they came. A reload ends that wait.
    if boughtAt and G.clock - boughtAt < G.ns.ANSWER then wait(G.ns.ANSWER) end
    local function stepNow() -- a route is not saved: it is made again first
      for _ = 1, 50 do if S.text() ~= "Planning your route..." then break end G.frameEnds() G.retry() end
      return S.text()
    end
    if G.question then G.answerEnchant(false) end -- a reload closes the question
    if stepNow():find("^Crafting ") then wait(G.ns.ANSWER) end -- an order that was refused ends a moment later
    local before = stepNow()
    G.login() openMarket()
    G.eq(stepNow(), before, "the step after a reload")
  end },
  { 2, "reload at a stop", function() -- its window closes, but the game only tells that it saves
    G.looted, G.profession = nil, nil
    deliverGoods()
    G.fire("PLAYER_LOGOUT") G.question = nil
    G.login() openMarket()
  end },
}
local deck = {}
for _, act in ipairs(ACTS) do for _ = 1, act[1] do deck[#deck + 1] = act end end

---------------------------------------------------------------- what must always hold

-- Every step belongs to a section of the window, which lists what it is about. Not planning, nor making room in the bags.
-- Mail with only money has no goods to list.
local NO_SECTION = { plan = true, room = true }
local phase -- of the step that was looked at last
local function unlisted()
  local step = G.ns.Core.NextStep()
  phase = step.phase
  local acts = step.run or step.near or step.text:find("^Go to ") or step.text:find("^Get ")
  if acts and not NO_SECTION[step.phase] and not S.phase(step.phase) and not step.text:find("auction mail") then
    return "not in the window under " .. step.phase .. ": " .. step.text
  end
  for _, p in ipairs(G.ns.Core.Phases()) do
    for _, i in ipairs(p.items) do if p.key ~= "changes" and i.qty <= 0 then return "nothing of an item listed under " .. p.key end end
  end
end

local function mailed(kind, id)
  local n = 0
  for _, m in ipairs(G.inbox) do if m.kind == kind and m.id == id then n = n + m.n end end
  return n
end

-- The rows of both windows and their tooltips, with all sections open. Beside the game, which runs without a window here.
local ROWS = { Frames = true, Buttons = true, Tooltips = true, GoldBar = true, Rows = true, PlanRows = true, LogRows = true }
local view, viewed, row, fill -- viewed: the addon that view belongs to
local hovered = 0 -- tooltips shown
local function hoverAll(step)
  if viewed ~= G.ns then
    viewed, view = G.ns, G.load(setmetatable({}, { __index = G.ns }), function(f) return G.window(f) and ROWS[f:match("([^/]+)%.lua$")] end)
    setmetatable(view.UI.open, { __index = function() return true end })
    local window = G.frame()
    view.UI.CreateList(window)
    fill = window.list.view.fill
    row = G.frame()
  end
  view.UI.GoldTooltip({})
  local lists = { view.UI.PlanRows(phase) }
  if step % 10 == 0 then lists[2] = view.UI.LogRows(view.UI.LogPlanStats(char().plan, G.ns.Time.PerHour(char().plan))) end -- it can be long
  for _, rows in ipairs(lists) do
    for _, d in ipairs(rows) do
      assert(d.text, "a row without a text")
      if d.item then hovered = hovered + 1 fill(row, d) view.UI.RowTooltip(row) end
    end
  end
end

-- Goods we sell: away from the Auction House and the mailbox, our counts are those of the market.
local function miscounted(id)
  local ns, onSale, sold, skipped = G.ns, 0, mailed("seller", id), 0
  for _, o in ipairs(G.owned) do
    if o[1] == id and o.sold then sold = sold + o[2] elseif o[1] == id then onSale = onSale + o[2] end
  end
  local listed, posted = char().listed[id] or 0, char().posted["Item" .. id]
  if (char().returning[id] or 0) ~= mailed("cancelled", id) then return "cancelled goods in the mail" end
  if (char().expired[id] or 0) > mailed("expired", id) then return "expired goods in the mail" end -- fewer: not told yet
  -- What ended since we looked is only known once its mail is taken.
  if listed < onSale or listed > onSale + mailed("expired", id) + sold then return "goods on sale" end
  local unsold, known = onSale + mailed("expired", id) + mailed("cancelled", id), posted and posted.qty or 0
  if known < unsold or known > unsold + sold then return "unsold goods" end
  for _, l in ipairs(char().plan and char().plan.skipped or {}) do if l.output == id then skipped = skipped + l.toPost end end
  local line, worn = ns.Line(id), G.bound[id] or 0
  local have = ns.Bags(id) + ns.Bank(id) - worn
  local toPost = line and line.toPost or 0
  if toPost > have + worn + (gone[id] or 0) then return "more to post than we have" end -- what was worn or used since is only seen at the next visit
  -- While cleaning, a bank that was never read is not counted, and what the plan does not post yet is listed as left over.
  local listedLeft = ns.BankUnread()
  for _, i in ipairs(ns.Core.Cleans() and ns.LeftOver() or {}) do listedLeft = listedLeft or i.id == id end
  if have > toPost + skipped + (swapped[id] or 0) and not (unwanted[id] or listedLeft) then return "goods that nobody posts" end
  if ns.Incoming(id) > math.max(0, have + worn - toPost - skipped) + (char().mail[id] or 0) then return "goods to post count as materials" end
end

-- Goods that cost different prices look the same, so only a post below the cheapest is a loss for certain.
local function soldAtLoss()
  local n = G.ns.Bags(5) + G.ns.Bank(5) + mailed("expired", 5) + mailed("cancelled", 5)
  for _, o in ipairs(G.owned) do if o[1] == 5 then n = n + o[2] end end
  for _, l in ipairs(late) do if l[1] == 5 then n = n + l[2] end end
  if n == 0 then cheapest = nil end
  return loss
end

-- Once all sales are paid and their mail is taken, the log has the same money. Mail pays whole copper, so each sale
-- counted before its mail can be off by a part of one.
local function wrongMoney()
  for _, o in ipairs(G.owned) do if o.sold then return end end
  for _, m in ipairs(G.inbox) do if m.kind == "seller" then return end end
  local logged = 0
  for _, e in ipairs(char().log) do if e.kind == "sold" then logged = logged + e.copper end end
  if math.abs(logged - paid) > sales then return ("sales of %d logged as %d"):format(paid, logged) end
end

-- What is wrong, nil when all is well.
local function broken()
  local ns, ready, inBags, seen = G.ns, false, false, {}
  if G.gold < 0 then return "spent more than we have" end
  for _, where in ipairs({ "mail", "listed", "returning", "expired" }) do
    for _, n in pairs(char()[where]) do if n <= 0 then return "a count of nothing: " .. where end end
  end
  local text = S.text() -- first: it can put goods on hold
  if ns.at.ah and text:find("^Go to the Auction House") then return "sent to where we are: " .. text end
  for _, l in ipairs(ns.Lines()) do
    if l.left < 0 or l.toPost < 0 or l.runs < l.left then return "the counts of a line" end
    if not l.output and l.toPost > 0 then return "an enchant to post" end
    if l.output and not l.part and seen[l.output] then return "two lines for one product" end
    if l.output then seen[l.output] = seen[l.output] or not l.part end
    if ns.ReadyToPost(l) then ready, inBags = true, inBags or G.unbound(l.output) > 0 and not ns.Core.Passed("ah") end -- unless the player skipped that trip
  end
  if text:find("at a mailbox", 1, true) then
    if #ns.ToCollect() == 0 and not ns.Mail.News() or #G.inbox == 0 then return "nothing to collect" end
    if inBags and not ns.FitAll(ns.ToCollect()) then return "to the mailbox with full bags" end
    if inBags and not ns.at.ah and text:find("returned goods", 1, true) then return "to the mailbox before posting" end
  end
  if text:find("from your bank", 1, true) and #ns.ToWithdraw() == 0 then return "nothing in the bank" end
  if text == "Go to the Auction House to post" and not ready then return "nothing to post" end
  if ns.at.ah and text:find("^Go to the Auction House") then return "sent to the Auction House while it is open: " .. text end
  local missing = unlisted()
  if missing then return missing end
  if ns.at.ah or ns.at.mail then return end
  if (char().mail[1] or 0) ~= mailed("buyer", 1) then return "purchases in the mail" end
  return miscounted(3) or miscounted(5) or wrongMoney()
end

-- From here on the player only follows the button: that must end, with nothing left to collect or to post.
local function settles()
  local last, same = nil, 0
  G.slow, jump, refusePost, agrees = false, 1, false, true
  stopsAfter = nil
  vendorChanges(function(g) g.stock, g.refused = -1, nil end)
  serverReady()
  for _, trip in ipairs({ "mail", "bank", "ah" }) do G.ns.Core.Unpass(trip) end -- he goes there again, also where he skipped the trip
  for _ = 1, 600 do
    G.slots = 60
    follow()
    local now = table.concat({ S.text(), G.gold, #G.inbox, G.ns.Bags(1), G.ns.Bags(3), G.ns.Bags(6) }, " ")
    last, same = now, now == last and same + 1 or 0
    if same == 25 then -- longer than we wait for a mail
      for _, l in ipairs(G.ns.Lines()) do if G.ns.ReadyToPost(l) then return "goods left to post at: " .. S.text() end end
      -- Purchases for a skipped product may wait: the next plan counts them.
      for _, m in ipairs(G.inbox) do if m.kind ~= "buyer" or not char().mail[m.id] then return "mail left at: " .. S.text() end end
      return G.ns.Core.NextStep().here and "stays at: " .. S.text() or nil
    end
  end
  return "never ends: " .. S.text()
end

local LIMIT = 6000 -- on the gold at work, in half of the runs
local posts, purchases, cancels, early, tight = 0, 0, 0, 0, 0
for run = 1, RUNS do
  random, lastAuction, unanswered, paid, sales, late, G.withdrawn = G.random(run), 100, {}, 0, 0, {}, nil
  if run % 2 == 0 then S.two() else S.bought() end
  price(6, 90, 5000) -- a miner makes Item1 from it, in some of the runs
  if run % 6 == 0 then char().recipes[80] = { key = "r80", recipe = 80, prof = "Mining", takes = { { { key = "i" .. 6, qty = 1 } } }, gives = { { key = "i" .. 1, qty = 1 } } } end
  leave() openMarket() openVendor() guardSales() G.stack, G.slots = 20, 60 G.scanner(false)
  if run % 4 == 0 then G.professions, G.skill, G.rank, G.cap = { "Leatherworking" }, { color = 0 }, 50, 75 end -- for the Leveler mode
  if run % 8 == 0 then -- an enchant for skill
    G.enchants, G.gear = { [90] = { 1 } }, { a = { bound = true, enchant = 7, his = true }, b = { bound = true } }
    char().recipes[90] = { key = "r90", recipe = 90, prof = "Leatherworking", points = 1, takes = { { { key = "i1", qty = 1 } } } }
  end
  -- Some goods are on sale already, so that they can come back while others wait in the bags.
  char().listed[5], char().posted.Item5, G.owned = 60, { id = 5, qty = 60, cost = 3000, most = 50 }, { { 5, 60, total = 1000, auction = lastAuction } }
  cheapest, loss, dear, jump, unwanted = 50, nil, nil, 1, {}
  gone, swapped, refusePost, refusing, own, boughtAt = {}, {}, false, false, 0, nil
  stopsAfter, agrees = nil, nil
  char().limit = run % 4 < 2 and LIMIT or nil
  if run % 4 == 0 then char().loss = 150 G.ns.Core.SetProfile("leveler") price(3, 207, 5000) end -- a loss for each skill point
  G.ns.Core.MakePlan() -- as when the player sets a limit
  local surprise = 0 -- goods that came back since the plan was made, at their cost
  local done = {}
  for step = 1, STEPS do
    local act = deck[random(#deck)]
    done[step] = act[2]
    local before, worked, plan = G.gold, G.ns.AtWork(), char().plan
    local materials = (char().paid[1] or 0) * G.ns.Owned(1)
    local ok, why = pcall(function()
      act[3]()
      local work = char().limit and G.ns.AtWork() or 0
      if char().plan and char().plan.points then leveled = leveled + 1 end
      if work > LIMIT * 0.8 then tight = tight + 1 end
      if char().plan ~= plan then surprise, own = 0, 0
      elseif G.gold >= before then
        -- Item1 that came back can count at the higher price of some bought by hand. That is no reason to stop buying Item5.
        local rise = math.max(0, work - worked)
        local dearer = math.min(rise, math.max(0, (char().paid[1] or 0) * G.ns.Owned(1) - materials))
        own, surprise = own + dearer, surprise + rise - dearer
      end
      local byPlayer = act[3] == buyByHand or act[3] == vendorByHand or act[3] == vendorTwice
      if act[3] == buyByHand then own = own + math.max(0, work - worked) end
      -- Only spending can break it. A tenth more, as prices move. A craft that was begun goes on after goods came back
      -- unexpectedly, but no more of those goods are bought.
      if G.gold < before and not byPlayer and work > LIMIT * 1.1 + own + (lastBought == 5 and 0 or surprise) then return "spent over the limit" end
      local wrong = dear or soldAtLoss() or broken()
      if not wrong then hoverAll(step) end
      return wrong
    end)
    if why or not ok then error(("run %d: %s, after: %s"):format(run, tostring(why), table.concat(done, ", ")), 0) end
  end
  local ok, why = pcall(settles)
  why = dear or why
  if why or not ok then error(("run %d: %s, after: %s"):format(run, tostring(why), table.concat(done, ", ")), 0) end
  posts, purchases, cancels = posts + #G.posted, purchases + G.confirmed, cancels + (G.withdrawn and 1 or 0)
  early = early + #char().sold -- sales counted before their mail
end
G.withdrawn = nil
-- Or the rules above were checked on nothing.
assert(quickPosts > RUNS / 50, "too few quick posts: " .. quickPosts)
assert(checked > RUNS and leveling > RUNS / 10, ("too few purchases checked: %d, %d while leveling"):format(checked, leveling))
assert(vendorSales > RUNS / 50, "too few sales to a vendor while cleaning: " .. vendorSales)
assert(enchants > RUNS / 50 and questions > 0, ("too few enchants: %d, %d questions"):format(enchants, questions))
assert(lossy > 0, "no post at the loss the player accepts")
assert(unclear > 0, "no refusal while something else had no answer")
assert(reopened > RUNS / 10, "too few mailboxes opened again: " .. reopened)
assert(buybacks > RUNS / 10, "too few goods bought back: " .. buybacks)
assert(quickBuys > RUNS / 50 and lateRefusals > RUNS / 50, ("too few: %d quick vendor purchases, %d late refusals"):format(quickBuys, lateRefusals))
assert(posts > RUNS and purchases > RUNS / 5 and cancels > RUNS / 5 and early > RUNS / 5 and tight > RUNS and scans > RUNS / 5 and parts > RUNS
  and refusals > RUNS / 10 and stops > RUNS / 50 and leveled > RUNS / 5 and wears > RUNS / 5 and uses > RUNS / 5 and refused > RUNS / 10 and handBuys > RUNS / 10 and handPosts > RUNS / 20 and vendorBuys > RUNS / 50 and handCrafts > RUNS / 10 and handMails > RUNS / 10 and failures > RUNS / 10 and hovered > RUNS * STEPS,
  ("too little happened: %d posts, %d purchases, %d cancels, %d early sales, %d steps near the limit, %d scans, %d parts, %d refusals, %d stopped crafts, %d steps for skill, %d worn, %d used, %d refused posts, %d bought by hand, %d posted by hand, %d vendor purchases by hand, %d crafts by hand, %d mails by hand, %d failures, %d tooltips"):format(
    posts, purchases, cancels, early, tight, scans, parts, refusals, stops, leveled, wears, uses, refused, handBuys, handPosts, vendorBuys, handCrafts, handMails, failures, hovered))
