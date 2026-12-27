-- Plays whole rounds at random, and compares what we count with what the market really has.
-- A failure names its run and what was done.
local G, S = ...
local RUNS, STEPS = 100, 100

local state -- our own random numbers, so that a run is the same on every machine
local function random(n) state = (state * 16807) % 2147483647 return state % n + 1 end
local function char() return OneButtonGoldCharDB end

---------------------------------------------------------------- the market

local lastAuction, unanswered -- unanswered: cancels the game still has to confirm
-- Posts become auctions, and cancelled goods come back by mail. Again after each login, which makes a new Auction House.
local function openMarket()
  local post, cancel = C_AuctionHouse.PostCommodity, C_AuctionHouse.CancelAuction
  C_AuctionHouse.PostCommodity = function(loc, duration, n, unit)
    lastAuction = lastAuction + 1
    table.insert(G.owned, { loc.id, n, total = unit, auction = lastAuction })
    return post(loc, duration, n, unit)
  end
  C_AuctionHouse.CancelAuction = function(auction)
    cancel(auction)
    for i, o in ipairs(G.owned) do
      if o.auction == auction then
        table.remove(G.owned, i)
        table.insert(G.inbox, { kind = "cancelled", id = o[1], n = o[2] })
        table.insert(unanswered, auction)
        return
      end
    end
  end
end
local function answerCancels()
  local auctions = unanswered
  unanswered = {}
  for _, auction in ipairs(auctions) do G.fire("AUCTION_CANCELED", auction) end
end
local function answerLookup() local live = G.ns.Auction.live if live and G.market[live.id] then G.results(live.id) end end
local function answerQuote() G.fire("COMMODITY_PRICE_UPDATED", 100, G.quote[2] * 100) end
-- One of our auctions ends, and this comes by mail.
local function ends(mail)
  if #G.owned == 0 then return end
  local o = table.remove(G.owned, random(#G.owned))
  local paid = mail == "seller" and o.total * o[2] or nil
  table.insert(G.inbox, { kind = mail, id = o[1], n = o[2], bid = paid, cash = paid and math.floor(paid * 0.95) })
end

---------------------------------------------------------------- the player

local CLOSED = { ah = "AUCTION_HOUSE_CLOSED", mail = "MAIL_CLOSED", merchant = "MERCHANT_CLOSED" }
local function leave()
  G.looted = nil -- no mail is taken once the mailbox is closed
  for where, event in pairs(CLOSED) do if G.ns.at[where] then G.fire(event) end end
  if G.profession then G.profession = nil G.fire("TRADE_SKILL_CLOSE") end
end
local function auctionHouse() leave() G.fire("AUCTION_HOUSE_SHOW") G.second() end
local function mailbox() leave() G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.deliver() end
local function vendor() leave() G.fire("MERCHANT_SHOW") end
local function profession() leave() S.open("Leatherworking") end
local function wait(seconds) G.clock = G.clock + seconds G.second() G.tick() end
local function toBank(id) G.bag[id], G.bank[id] = 0, (G.bank[id] or 0) + (G.bag[id] or 0) end
local function fromBank() for id = 1, 5 do G.bag[id], G.bank[id] = (G.bag[id] or 0) + (G.bank[id] or 0), 0 end end
local function click() G.ns.Core.Run() end

-- Does what the button says.
local PLACES = { { "^Go to the Auction House", auctionHouse }, { "at a mailbox$", mailbox }, { "from your bank$", fromBank },
  { "^Buy ", vendor }, { "^Free ", function() G.slots = 60 end }, { "^Getting final price", answerQuote },
  { "^Buying ", function() G.fire("COMMODITY_PURCHASE_SUCCEEDED") end }, { "^Cancelling ", answerCancels } }
local function follow()
  local step = G.ns.Core.NextStep()
  if step.run then return click() end
  if step.spell then profession() return click() end
  for _, p in ipairs(PLACES) do if step.text:find(p[1]) then return p[2]() end end
  answerLookup() wait(1)
end

-- What can happen, and how often.
local ACTS = {
  { 60, "follow", follow }, { 6, "click", click }, { 6, "lookup", answerLookup },
  { 3, "Auction House", auctionHouse }, { 3, "mailbox", mailbox }, { 3, "vendor", vendor }, { 3, "profession", profession }, { 1, "leave", leave },
  { 3, "wait", function() wait(1) end }, { 1, "long wait", function() answerCancels() wait(11) end }, { 2, "answer cancels", answerCancels },
  { 4, "sold", function() ends("seller") end }, { 4, "expired", function() ends("expired") end },
  { 1, "undercut", function()
    local o = G.owned[1]
    if o then G.market[o[1]] = { { math.max(60, o.total - random(50)), 50 } } G.scan[tostring(o[1])] = G.market[o[1]][1][1] end
  end },
  { 4, "cancel by hand", function() if G.ns.at.ah and G.owned[1] then C_AuctionHouse.CancelAuction(G.owned[1].auction) end end },
  { 1, "to the bank", function() toBank(random(5)) end }, { 1, "from the bank", fromBank },
  { 8, "bags", function() G.slots = random(7) - 1 end },
  { 1, "skip", function() local l = G.ns.Lines()[1] if l then G.ns.Core.Skip(l) end end },
  { 1, "plan", function() G.ns.Core.MakePlan() end },
  { 4, "reload", function() -- changes nothing
    leave()
    local before = S.text()
    G.login() openMarket()
    G.eq(S.text(), before, "the step after a reload")
  end },
}
local deck = {}
for _, act in ipairs(ACTS) do for _ = 1, act[1] do deck[#deck + 1] = act end end

---------------------------------------------------------------- what must always hold

local function mailed(kind, id)
  local n = 0
  for _, m in ipairs(G.inbox) do if m.kind == kind and m.id == id then n = n + m.n end end
  return n
end

-- Goods we sell: away from the Auction House and the mailbox, our counts are those of the market.
local function miscounted(id)
  local ns, onSale, skipped = G.ns, 0, 0
  for _, o in ipairs(G.owned) do if o[1] == id then onSale = onSale + o[2] end end
  local listed = char().listed[id] or 0
  if (char().returning[id] or 0) ~= mailed("cancelled", id) then return "cancelled goods in the mail" end
  -- What ended since we looked is only known once its mail is taken.
  if listed < onSale or listed > onSale + mailed("expired", id) + mailed("seller", id) then return "goods on sale" end
  for _, l in ipairs(char().plan and char().plan.skipped or {}) do if l.output == id then skipped = skipped + l.toPost end end
  local line, have = ns.Line(id), ns.Bags(id) + ns.Bank(id)
  local toPost = line and line.toPost or 0
  if toPost > have then return "more to post than we have" end
  if have > toPost + skipped then return "goods that nobody posts" end
  if ns.Incoming(id) > have - toPost + (char().mail[id] or 0) then return "goods to post count as materials" end
end

-- What is wrong, nil when all is well.
local function broken()
  local ns, ready, inBags, seen = G.ns, false, false, {}
  if G.gold < 0 then return "spent more than we have" end
  for _, where in ipairs({ "mail", "listed", "returning" }) do
    for _, n in pairs(char()[where]) do if n <= 0 then return "a count of nothing: " .. where end end
  end
  for _, l in ipairs(ns.Lines()) do
    if l.left < 0 or l.toPost < 0 or l.runs < l.left then return "the counts of a line" end
    if not l.part and seen[l.output] then return "two lines for one product" end
    seen[l.output] = seen[l.output] or not l.part
    if ns.ReadyToPost(l) then ready, inBags = true, inBags or ns.Bags(l.output) > 0 end
  end
  local text = S.text()
  if text:find("at a mailbox", 1, true) then
    if #ns.ToCollect() == 0 or #G.inbox == 0 then return "nothing to collect" end
    if inBags and not ns.FitAll(ns.ToCollect()) then return "to the mailbox with full bags" end
  end
  if text:find("from your bank", 1, true) and #ns.ToWithdraw() == 0 then return "nothing in the bank" end
  if text == "Go to the Auction House to post" and not ready then return "nothing to post" end
  if ns.at.ah or ns.at.mail then return end
  if (char().mail[1] or 0) ~= mailed("buyer", 1) then return "purchases in the mail" end
  return miscounted(3) or miscounted(5)
end

local posts, purchases, cancels = 0, 0, 0
for run = 1, RUNS do
  state, lastAuction, unanswered, G.withdrawn = run, 100, {}, nil
  if run % 2 == 0 then S.two() else S.bought() end
  leave() openMarket() G.stack, G.slots = 20, 60 G.scanner(false)
  -- Some goods are on sale already, so that they can come back while others wait in the bags.
  char().listed[5], char().posted.Item5, G.owned = 60, { id = 5, qty = 60, cost = 3000 }, { { 5, 60, total = 1000, auction = lastAuction } }
  local done = {}
  for step = 1, STEPS do
    local act = deck[random(#deck)]
    done[step] = act[2]
    local ok, why = pcall(function() act[3]() return broken() end)
    if why or not ok then error(("run %d: %s, after: %s"):format(run, tostring(why), table.concat(done, ", ")), 0) end
  end
  posts, purchases, cancels = posts + #G.posted, purchases + G.confirmed, cancels + (G.withdrawn and 1 or 0)
end
G.withdrawn = nil
-- Or the rules above were checked on nothing.
assert(posts > RUNS and purchases > RUNS / 5 and cancels > RUNS / 5, ("too little happened: %d posts, %d purchases, %d cancels"):format(posts, purchases, cancels))
