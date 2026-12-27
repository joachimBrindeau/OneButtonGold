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
  local kind, item, _, bid, _, deposit, _, _, _, _, sold = GetInboxInvoiceInfo(i)
  local _, _, _, subject, cash, cod, _, items = GetInboxHeaderInfo(i)
  cash = cash or 0
  if (cod or 0) > 0 or (cash == 0 and (items or 0) == 0) then return end
  if kind ~= "seller" and kind ~= "buyer" then
    subject = subject or ""
    kind = subject:find(EXPIRED, 1, true) and "expired" or subject:find(CANCELLED, 1, true) and "cancelled"
    if not kind then return end
  end
  local id, attached = nil, 0
  for slot = 1, ATTACHMENTS_MAX_RECEIVE do
    local _, other, _, n = GetInboxItem(i, slot)
    if other and other == (id or other) then id, attached = other, attached + n end
  end
  item = item or id and ns.Name(id)
  if item == ns.LOADING then return end -- sales are kept by name: this mail shows once it is known
  local count = sold or attached
  return { kind = kind, id = id, item = item, cash = cash, deposit = deposit or 0,
    unit = count > 0 and (bid or 0) > 0 and bid / count or nil, -- bid: for all of them
    count = math.max(1, kind == "seller" and sold or attached) }
end

local function fits(m) return m.kind == "seller" or not m.id or m.count <= ns.Room(m.id) end

-- What to take first: what needs no empty slot, then by ns.Rank.
local function rank(m)
  if m.kind == "seller" or not m.id or m.count <= -ns.Bags(m.id) % (C_Item.GetItemMaxStackSizeByID(m.id) or 1) then return 0 end
  return ns.Rank(m.id)
end

-- Count the auction mails that fit in the bags, and pick the one to take first. When taking one, count only mails like it: new mail can arrive meanwhile.
-- Attachments leave one by one, so a mail with goods that is only partly emptied still counts.
local function scanMail(m)
  local n, index, mail, first = 0, nil, nil, nil
  for i = 1, GetInboxNumItems() do
    local o = readMail(i)
    if o and (not m and fits(o) or m and o.kind == m.kind and o.id == m.id and o.item == m.item and o.cash == m.cash
      and (o.count == m.count or m.kind ~= "seller" and o.count < m.count)) then
      local r = m and 0 or rank(o)
      n = n + 1
      if not first or r <= first then index, mail, first = i, o, r end
    end
  end
  return n, index, mail
end

-- Real profit so far, in whole copper. Nil until goods we posted have sold, or expired with a known deposit.
function M.Earned() return ns.char.earned and math.floor(ns.char.earned) end

local function earn(copper) ns.char.earned = (ns.char.earned or 0) + copper end

function M.Posted(id, qty, unitCost)
  local name = ns.Name(id)
  local p = ns.char.posted[name] or { qty = 0, cost = 0 }
  ns.char.posted[name] = { qty = p.qty + qty, cost = p.cost + qty * unitCost }
end

-- Goods that sold or came back: how many of them we posted, and what those cost.
local function settle(name, qty)
  local p = ns.char.posted[name]
  if not p then return 0, 0 end
  local n = math.min(qty, p.qty)
  local cost = p.cost * n / p.qty
  ns.char.posted[name] = n < p.qty and { qty = p.qty - n, cost = p.cost - cost } or nil
  return n, cost
end

local function applyMail(m)
  if m.kind == "buyer" then
    if m.id then ns.Await(m.id, -m.count) end
    return
  end
  if not m.item then return end
  if m.kind == "seller" then
    if m.unit then -- without a count on the mail, the cost is unknown too
      local n, cost = settle(m.item, m.count)
      -- The money includes the deposit we paid when posting.
      if n > 0 then earn((m.cash - m.deposit) * n / m.count - cost) end
    end
    return ns.Sources.AddSales(m.item, m.count, 0, m.unit)
  end
  local n, deposit = settle(m.item, m.count), ns.db.deposit[m.id]
  if n > 0 and deposit then earn(-n * deposit) end -- the goods keep their value, the deposit is gone
  if m.kind == "expired" then ns.Sources.AddSales(m.item, 0, m.count) end -- a cancel says nothing about demand
  local l = ns.Line(m.id)
  if l then l.toPost, l.held = l.toPost + m.count, nil end
end

local function stop() collecting = nil ns.Refresh() end

function M.Collect()
  local done = collecting and collecting.done + 1 or 0
  local n, i, mail = scanMail()
  if not i or not ns.at.mail then return stop() end
  local tries, before = 0, scanMail(mail)
  collecting = { done = done, total = done + n }
  AutoLootMailItem(i)
  C_Timer.NewTicker(0.3, function(t)
    tries = tries + 1
    if scanMail(mail) < before then t:Cancel() applyMail(mail) M.Collect()
    elseif not ns.at.mail then t:Cancel() stop()
    elseif tries > 20 then
      t:Cancel()
      ns.Say("The mailbox stopped responding. Are your bags full?")
      stop()
    end
  end)
end

function M.Step()
  if collecting then return ns.Step("collect", ("Collecting mail %d of %d..."):format(collecting.done + 1, collecting.total)) end
  local n = scanMail()
  if n > 0 then return ns.Step("collect", n == 1 and "Collect 1 auction mail" or ("Collect %d auction mails"):format(n), M.Collect) end
end

-- The mail to take first of those whose goods do not fit in the bags. Remembered away from the mailbox, or we would send the player
-- back there before there is room.
local big
function M.TooBig()
  if ns.at.mail then
    big = nil
    for i = 1, GetInboxNumItems() do
      local m = readMail(i)
      if m and not fits(m) and (not big or rank(m) < rank(big)) then big = m end
    end
  end
  if big and not fits(big) then return big.id, big.count end
end

-- Read as soon as a purchase shows, because the player may collect it by hand.
local function learnCosts()
  for i = 1, GetInboxNumItems() do
    local m = readMail(i)
    if m and m.kind == "buyer" and m.id and m.unit then ns.Pay(m.id, m.unit) end
  end
end

-- Purchases the player collected by hand must not be waited for.
local function reconcile()
  local awaited = ns.char.mail
  if collecting or not next(awaited) or time() - (ns.char.boughtAt or 0) < 90 then return end
  local shown, total = GetInboxNumItems()
  if total and total > shown then return end
  for i = 1, shown do if GetInboxInvoiceInfo(i) == "buyer" then return end end
  wipe(awaited)
end

-- Goods that come by mail are counted here, not by the watch of an earlier purchase.
ns.On("MAIL_SHOW", function() arrived = true ns.Watch(nil) ns.Opened("mail", MailFrame) end)
ns.On("MAIL_INBOX_UPDATE", function()
  if not ns.at.mail then return end
  learnCosts()
  reconcile()
  if arrived and not collecting and scanMail() > 0 then arrived = nil M.Collect() end
  ns.Refresh()
end)
ns.On("MAIL_CLOSED", function() ns.Closed("mail") end)
