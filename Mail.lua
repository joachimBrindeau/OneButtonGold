-- Collects auction mail and records what was sold, what expired and which purchases arrived.
local _, ns = ...
local M = {}
ns.Mail = M

local collecting

local function auctionMail(i)
  local kind = GetInboxInvoiceInfo(i)
  local _, _, _, subject, cash, cod, _, items = GetInboxHeaderInfo(i)
  if (cod or 0) > 0 or ((cash or 0) == 0 and (items or 0) == 0) then return end
  if kind == "seller" or kind == "buyer" then return kind end
  local expired = AUCTION_EXPIRED_MAIL_SUBJECT and AUCTION_EXPIRED_MAIL_SUBJECT:match("^(.-)%%s")
  if expired and #expired > 0 and subject and subject:sub(1, #expired) == expired then return "expired" end
end

local function nextMail()
  for i = GetInboxNumItems(), 1, -1 do
    local kind = auctionMail(i)
    if kind then return i, kind end
  end
end

-- Read a mail before taking it, apply it only once it has really left the inbox.
local function readMail(i, kind)
  local _, itemName, _, _, _, _, _, _, _, _, count = GetInboxInvoiceInfo(i)
  local _, id, _, attached = GetInboxItem(i, 1)
  local _, _, _, _, cash = GetInboxHeaderInfo(i)
  return { kind = kind, id = id, item = itemName or id and ns.Name(id),
    count = math.max(1, kind == "seller" and count or attached or 1), cash = cash or 0 }
end

-- How many mails like this one are in the inbox. Its size alone says little: new mail can arrive meanwhile.
local function alike(m)
  local n = 0
  for i = 1, GetInboxNumItems() do
    local kind = auctionMail(i)
    local o = kind == m.kind and readMail(i, kind)
    if o and o.id == m.id and o.item == m.item and o.count == m.count and o.cash == m.cash then n = n + 1 end
  end
  return n
end

local function applyMail(m)
  local awaited = ns.char.mail
  if m.kind == "buyer" then
    local rest = m.id and (awaited[m.id] or 0) - m.count
    if rest then awaited[m.id] = rest > 0 and rest or nil end
    return
  end
  if not m.item then return end
  local s = ns.db.sales[m.item] or { sold = 0, expired = 0 }
  ns.db.sales[m.item] = s
  if m.kind == "seller" then s.sold = s.sold + m.count return end
  s.expired = s.expired + m.count
  for _, l in ipairs(ns.Lines()) do
    if l.output == m.id then l.toPost, l.held = l.toPost + m.count, nil end
  end
end

local function stop() collecting = nil ns.Refresh() end

function M.Collect()
  local i, kind = nextMail()
  if not i or not ns.at.mail then return stop() end
  local tries, mail = 0, readMail(i, kind)
  local before = alike(mail)
  collecting = true
  AutoLootMailItem(i)
  C_Timer.NewTicker(0.3, function(t)
    tries = tries + 1
    if alike(mail) < before then t:Cancel() applyMail(mail) M.Collect()
    elseif not ns.at.mail then t:Cancel() stop()
    elseif tries > 20 then
      t:Cancel()
      ns.Say("The mailbox stopped responding. Are your bags full?")
      stop()
    end
  end)
end

function M.Step()
  if collecting then return { phase = "collect", text = "Collecting...", wait = true } end
  if nextMail() then return { phase = "collect", text = "Collect auction mail", run = M.Collect } end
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
ns.On("MAIL_SHOW", function() ns.Watch(nil) ns.Opened("mail", MailFrame) end)
ns.On("MAIL_INBOX_UPDATE", function() if ns.at.mail then reconcile() ns.Refresh() end end)
ns.On("MAIL_CLOSED", function() ns.Closed("mail") end)
