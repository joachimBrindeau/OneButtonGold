-- Collects auction mail and records what was sold, what expired and which purchases arrived.
local _, ns = ...
local M = {}
ns.Mail = M

local collecting -- while we empty the inbox: { done, total }, in mails
local arrived -- the mailbox was just opened: collect by itself, once, so that full bags do not make it try for ever

-- The text around the item name.
local EXPIRED = AUCTION_EXPIRED_MAIL_SUBJECT:gsub("%%s", "")
local CANCELLED = (AUCTION_REMOVED_MAIL_SUBJECT or EXPIRED):gsub("%%s", "")

-- An auction mail, or nil for any other. Read before taking it, applied only once it has really left the inbox.
local function readMail(i)
  local _, _, _, subject, cash, cod, _, items = GetInboxHeaderInfo(i)
  cash = cash or 0
  if (cod or 0) > 0 or (cash == 0 and (items or 0) == 0) then return end
  local kind, item, _, bid, _, deposit, _, _, _, _, sold = GetInboxInvoiceInfo(i)
  if kind ~= "seller" and kind ~= "buyer" then
    subject = subject or ""
    kind = subject:find(EXPIRED, 1, true) and "expired" or subject:find(CANCELLED, 1, true) and "cancelled"
    if not kind then return end
  end
  local id, attached = nil, 0
  for slot = 1, ATTACHMENTS_MAX_RECEIVE do
    local _, other, _, n = GetInboxItem(i, slot)
    if other and (not id or other == id) then id, attached = other, attached + n end
  end
  item = item or id and ns.Name(id)
  if item == ns.LOADING then return end -- sales are kept by name: this mail shows once it is known
  local count = sold or attached
  return { kind = kind, id = id, item = item, cash = cash, deposit = deposit or 0,
    unit = count > 0 and (bid or 0) > 0 and bid / count or nil, -- bid: for all of them
    count = math.max(1, kind == "seller" and sold or attached) }
end

local function hasGoods(m) return m.kind ~= "seller" and m.id ~= nil end
local function fits(m) return not hasGoods(m) or m.count <= ns.Room(m.id) end
local function tooBig(m) return not fits(m) end
local function rank(m) return hasGoods(m) and ns.Rank(m.id, m.count) or 0 end

-- Count the auction mails that pass the test. Rank them only when we need to pick one.
local function scanMail(test, pick)
  local n, index, mail, first = 0, nil, nil, math.huge
  for i = 1, GetInboxNumItems() do
    local m = readMail(i)
    if m and test(m) then
      n = n + 1
      local r = pick and rank(m)
      if r and r <= first then index, mail, first = i, m, r end
    end
  end
  return n, index, mail
end

-- Mails like the one we are taking: new mail can arrive meanwhile.
-- Attachments leave one by one, so a mail with goods that is only partly emptied still counts.
local function like(m)
  return function(o)
    return o.kind == m.kind and o.id == m.id and o.item == m.item and o.cash == m.cash
      and (o.count == m.count or m.kind ~= "seller" and o.count < m.count)
  end
end

-- Real profit so far, in whole copper. Nil until goods we posted have sold, or expired with a known deposit.
function M.Earned() return ns.char.earned and math.floor(ns.char.earned) end

-- Adds to Earned, and to what the log shows of this product under Status. profit: nil when unknown.
local function tally(id, sold, unsold, profit, gap)
  if profit then ns.char.earned = (ns.char.earned or 0) + profit end
  if id then ns.Total(id, sold, unsold, profit, gap) end
end

-- gain: what the plan expects of each one sold.
function M.Posted(id, qty, unitCost, gain)
  local name = ns.Name(id)
  local p = ns.char.posted[name] or { qty = 0, cost = 0 }
  ns.char.posted[name] = { id = id, qty = p.qty + qty, cost = p.cost + qty * unitCost, gain = gain }
end

-- Goods that sold or came back: how many of them we posted, what those cost, and their ID, which a sale does not tell.
local function settle(name, qty)
  local p = ns.char.posted[name]
  if not p then return 0, 0 end
  local n = math.min(qty, p.qty)
  local cost = p.cost * n / p.qty
  ns.char.posted[name] = n < p.qty and { id = p.id, qty = p.qty - n, cost = p.cost - cost, gain = p.gain } or nil
  return n, cost, p.id
end

local function sold(m)
  local p = ns.char.posted[m.item]
  if m.unit then
    local n, cost, id = settle(m.item, m.count)
    if n > 0 then
      -- The money includes the deposit we paid when posting.
      local part = n / m.count
      local profit = (m.cash - m.deposit) * part - cost
      tally(id, n, 0, profit, p.gain and profit - p.gain * n)
      ns.Log("sold", { id = id, name = m.item, qty = n, copper = m.cash * part, profit = profit })
    end
  elseif p then ns.Log("sold", { id = p.id, name = m.item, copper = m.cash }) end -- without a count, the cost is unknown too
  ns.Sources.AddSales(m.item, m.count, 0, m.unit)
end

-- The Auction House shows each sale until its money is mailed, about an hour later: count it at once.
-- char.sold: { key, name, left, due }. left: units whose mail has not come. due: when it comes.
local LATE, KEPT = 300, 30 * 24 * 3600 -- a sale may show a bit longer than told. Mail is kept for 30 days
-- auctions: all sold ones on show. False when a name still has to load: then they must be read again.
function M.CountSold(auctions)
  local now, known, seen, all = time(), {}, {}, true
  for _, k in ipairs(ns.char.sold) do
    if now < k.due + (k.left > 0 and KEPT or LATE) then known[#known + 1] = k end
  end
  ns.char.sold = known
  for _, a in ipairs(auctions) do
    local name, total, wait = ns.Name(a.itemKey.itemID), a.buyoutAmount, a.timeLeftSeconds or 0
    local key = table.concat({ a.auctionID or 0, a.quantity, total or 0 }, ":")
    local old
    for _, k in ipairs(known) do old = old or not seen[k] and k.key == key and now < k.due + LATE and k end
    if old then
      seen[old] = true
    elseif name == ns.LOADING then
      all = false
    -- Left to the mail: a sale by bid has another price, and a random suffix another name.
    elseif total and wait > 0 and not a.bidAmount and (a.itemKey.itemSuffix or 0) == 0 then
      local new = { key = key, name = name, left = a.quantity, due = now + wait }
      known[#known + 1], seen[new] = new, true
      sold({ item = name, count = a.quantity, unit = total / a.quantity, cash = ns.Planner.Net(total), deposit = 0 })
    end
  end
  return all
end

-- A mail with the money of a sale: only what was not counted at the Auction House is new.
local function paid(m)
  local rest = m.count
  for _, k in ipairs(m.unit and ns.char.sold or {}) do
    local n = k.name == m.item and math.min(rest, k.left) or 0
    k.left, rest = k.left - n, rest - n
  end
  local part = rest / m.count
  if rest > 0 then sold({ item = m.item, count = rest, unit = m.unit, cash = m.cash * part, deposit = m.deposit * part }) end
end

local function cameBack(m, count)
  local n, deposit = settle(m.item, count), ns.db.deposit[m.id]
  if n > 0 then
    local lost = deposit and -n * deposit -- the goods keep their value, the deposit is gone
    tally(m.id, 0, m.kind == "expired" and n or 0, lost)
    ns.Log(m.kind, { id = m.id, qty = n, copper = lost, profit = lost })
  end
  if m.kind == "expired" then ns.Sources.AddSales(m.item, 0, count) end -- a cancel says nothing about demand
  local l = ns.Line(m.id)
  if l then l.toPost, l.held = l.toPost + count, nil end
end

-- Sales and goods that came back count once they leave the open mailbox, whoever takes them.
-- mails: what the inbox had when we last looked, by key: { mail, n }. n: mails for sales, units for goods, as those can
-- leave one attachment at a time.
local mails, mailsShown = {}, 0
local function keyOf(m)
  if m.kind == "buyer" or not m.item then return end -- track() counts purchases
  return hasGoods(m) and m.kind .. m.id or table.concat({ m.item, m.cash, m.count }, ":")
end
-- only: just the mails with this key.
local function countMails(only)
  local now, before = {}, mails
  for i = 1, GetInboxNumItems() do
    local m = readMail(i)
    local key = m and keyOf(m)
    if key then
      local n = now[key] and now[key].n or 0
      now[key] = { mail = m, n = n + (hasGoods(m) and m.count or 1) }
    end
  end
  local shown, total = GetInboxNumItems()
  -- When not all mail fits in the inbox, new mail pushes old mail out of view: that is not taken.
  local taken = not (total and total > shown) or shown < mailsShown
  mails, mailsShown = now, shown
  for key, o in pairs(before) do
    local gone = o.n - (now[key] and now[key].n or 0)
    if taken and gone > 0 and (not only or key == only) then
      if hasGoods(o.mail) then cameBack(o.mail, gone) else for _ = 1, gone do paid(o.mail) end end
    end
  end
end

-- char.coming: something was bought, and the game has not told about new mail since. Saved, or a /reload right after
-- buying would forget the purchase, and we would buy it again.
function M.Bought() ns.char.coming = true end
-- No other purchase is on its way: only what the inbox had when we last saw all of it still waits.
local function onlyInbox()
  local inbox, awaited = ns.char.inbox, ns.char.mail
  if inbox == false then return end
  for id in pairs(awaited) do awaited[id] = inbox and inbox[id] end
end

-- Purchases in the inbox: what leaves it is collected, by us, by hand or by another addon.
local seen = {} -- how many of each item the inbox had when we last looked
local function track()
  if not ns.at.mail then return end
  countMails()
  local awaited, now, unread = ns.char.mail, {}, false
  for i = 1, GetInboxNumItems() do
    local m = readMail(i)
    if m and m.kind == "buyer" then
      if m.id then now[m.id] = (now[m.id] or 0) + m.count else unread = true end
      if m.id and m.unit then ns.Pay(m.id, m.unit) end
    end
  end
  for id, n in pairs(seen) do ns.Await(id, math.min(0, (now[id] or 0) - n)) end
  for id, n in pairs(now) do awaited[id] = math.max(awaited[id] or 0, n) end
  seen = now
  local shown, total = GetInboxNumItems()
  ns.char.inbox = not (unread or total and total > shown) and now -- false: we did not see all of it
  local missing = false -- a purchase can come in several mails
  for id, n in pairs(awaited) do missing = missing or n > (now[id] or 0) end
  if not missing then ns.char.coming = nil end
  if not ns.char.coming then onlyInbox() end
end

-- Away from the mailbox: without the mail icon of the minimap, nothing came since we last looked inside.
local told -- the game has told about mail since login. Until then a missing icon may be wrong
local forgotten = {} -- what we forgot until then
function M.Forget()
  if ns.at.mail or HasNewMail() or ns.char.coming then return end
  if not told then for id, n in pairs(ns.char.mail) do forgotten[id] = n end end
  onlyInbox()
end
ns.On("UPDATE_PENDING_MAIL", function()
  if HasNewMail() then
    ns.char.coming = nil
    for id, n in pairs(forgotten) do ns.char.mail[id] = math.max(ns.char.mail[id] or 0, n) end
  end
  told, forgotten = true, {}
  ns.Refresh()
end)

local function stop() collecting = nil ns.Refresh() end

function M.Collect()
  track()
  local done = collecting and collecting.done + 1 or 0
  local n, i, mail = scanMail(fits, true)
  if not i or not ns.at.mail then return stop() end
  local same = like(mail)
  local tries, before = 0, scanMail(same)
  collecting = { done = done, total = done + n }
  AutoLootMailItem(i)
  C_Timer.NewTicker(0.3, function(t)
    if not C_Mail.IsCommandPending() then tries = tries + 1 end -- the server is still busy with it
    local taken = scanMail(same) < before
    if not taken and ns.at.mail and tries <= 20 and not collecting.failed then return end
    t:Cancel()
    if taken then
      local key = not ns.at.mail and keyOf(mail) -- we left just then: only what we took ourselves is sure
      if key then countMails(key) end
      return M.Collect()
    end
    if ns.at.mail then ns.Say("The mailbox stopped responding. Are your bags full?") end
    stop()
  end)
end

function M.Step()
  if collecting then return ns.Step("collect", ("Collecting mail %d of %d..."):format(collecting.done + 1, collecting.total)) end
  local n = scanMail(fits)
  if n > 0 then return ns.Step("collect", n == 1 and "Collect 1 auction mail" or ("Collect %d auction mails"):format(n), M.Collect) end
end

-- The goods of a mail that do not fit in the bags, and how many. Remembered away from the mailbox, or we would send
-- the player back there before there is room.
local big
function M.TooBig()
  if ns.at.mail then big = select(3, scanMail(tooBig, true)) end
  if big and tooBig(big) then return big.id, big.count end
end

-- Goods that come by mail are counted here, not by the watch of an earlier purchase.
ns.On("MAIL_SHOW", function() arrived, seen, mails, mailsShown = true, {}, {}, 0 ns.Watch(nil) ns.Opened("mail", MailFrame) end)
ns.On("MAIL_INBOX_UPDATE", function()
  if not ns.at.mail then return end
  track()
  if arrived and not collecting and scanMail(fits) > 0 then arrived = nil M.Collect() end
  ns.Refresh()
end)
ns.On("MAIL_FAILED", function() if collecting then collecting.failed = true end end)
ns.On("MAIL_CLOSED", function() ns.Closed("mail") end)
