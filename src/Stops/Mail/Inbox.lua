-- Tracks visible auction mail.
local _, ns = ...
local M = ns.Mail

-- The text around the item name.
local EXPIRED = AUCTION_EXPIRED_MAIL_SUBJECT:gsub("%%s", "")
local CANCELLED = AUCTION_REMOVED_MAIL_SUBJECT:gsub("%%s", "")

-- An auction mail, or nil for any other. Read before taking it, applied only once it has really left the inbox.
function M.Read(i)
  local _, _, _, subject, cash, cod, _, items = GetInboxHeaderInfo(i)
  cash = cash or 0
  if (cod or 0) > 0 or (cash == 0 and (items or 0) == 0) then return end
  local kind, item, _, bid, _, deposit, _, _, _, _, sold = GetInboxInvoiceInfo(i)
  if kind ~= "seller" and kind ~= "buyer" then
    subject = subject or ""
    kind = subject:find(EXPIRED, 1, true) and "expired" or subject:find(CANCELLED, 1, true) and "cancelled"
    if not kind then return end
  end
  local id, attached, known = nil, 0, 0
  for slot = 1, ATTACHMENTS_MAX_RECEIVE do
    local _, other, _, n = GetInboxItem(i, slot)
    if other and n then
      known = known + 1
      if not id or other == id then id, attached = other, attached + n end
    end
  end
  item = item or id and ns.Name(id)
  -- The header can know there is an item before the slots can tell us what fits.
  local header = kind .. ":" .. (subject or "") -- not an ID: identical mails share this header
  if kind ~= "seller" and (not id or known < (items or 0)) then return nil, kind, header end
  if item == ns.LOADING then return nil, kind, header end -- sales are kept by name: wait until it is known
  local count = sold or attached
  return { kind = kind, header = header, id = id, item = item, cash = cash, deposit = deposit or 0,
    unit = count > 0 and (bid or 0) > 0 and bid / count or nil, -- bid: for all of them
    count = math.max(1, kind == "seller" and sold or attached) }
end

function M.HasGoods(m) return m.kind ~= "seller" end -- Read gives no other mail without its item
function M.SaleKey(m) return table.concat({ m.item or "", m.cash, m.count, m.deposit, m.unit or 0 }, ":") end
-- Sales and goods that came back count once they leave the open mailbox, whoever takes them.
-- mails: what the inbox had when we last looked, by key: { mail, n }. n: mails for sales, units for goods, as those can
-- leave one attachment at a time.
local mails, mailsShown
-- keep: what the inbox had is still needed, to tell whether a mail left it.
function M.ResetInbox(keep)
  if not keep then mails, mailsShown = {}, 0 end
end

-- All mail is in view: no more goods come back than it has. A mail that still loads can only be about the goods its
-- subject names. headers: of those mails.
local function onlyReturns(headers)
  for kind, where in pairs(ns.Ledger.BACK) do
    for id in pairs(ns.char[where]) do
      local name, seen = ns.Name(id), mails[kind .. id]
      local loading = false
      for header in pairs(headers) do
        loading = loading or header:find(kind .. ":", 1, true) == 1 and (name == ns.LOADING or header:find(name, 1, true))
      end
      if not loading then ns.CountAtMost(where, id, seen and seen.n or 0) end
    end
  end
end

-- No other purchase is on its way: only goods visible in the last full inbox still wait.
local function onlyInbox()
  local inbox = ns.char.inbox
  if inbox == false then return end
  for id in pairs(ns.char.mail) do ns.char.mail[id] = inbox and inbox[id] end
end

-- At least these purchases are on their way.
local function expect(purchases)
  for id, n in pairs(purchases) do ns.char.mail[id] = math.max(ns.Mailed(id), n) end
end

local function keyOf(m)
  if not m.item then return end
  return M.HasGoods(m) and m.kind .. m.id or M.SaleKey(m)
end
-- Away from the inbox, reconcile only the mail we know we took.
function M.Track(collected)
  local only = collected and keyOf(collected)
  if not only and not ns.at.mail then return end
  local now, before, purchases, unread = {}, mails, {}, {}
  local shown, total = GetInboxNumItems()
  local cash = 0
  for i = 1, shown do
    cash = cash + (select(5, GetInboxHeaderInfo(i)) or 0)
    local m, pending, header = M.Read(i)
    if pending then unread[pending], unread[header] = true, (unread[header] or 0) + 1 end
    local key = m and keyOf(m)
    if key then
      local n = now[key] and now[key].n or 0
      now[key] = { mail = m, n = n + (M.HasGoods(m) and m.count or 1) }
      if not only and m.kind == "buyer" and m.unit then ns.Pay(m.id, m.unit) end
    end
  end
  local units = {}
  for _, o in pairs(now) do
    local m = o.mail
    if m.kind == "seller" and m.unit then
      local prices = units[m.item] or {}
      prices[m.unit], units[m.item] = (prices[m.unit] or 0) + o.n * m.count, prices
    end
  end
  ns.char.cash = { copper = cash, at = time(), units = units }
  -- When not all mail fits in the inbox, new mail pushes old mail out of view: that is not taken.
  local hidden = total and total > shown
  local taken = not hidden or shown < mailsShown
  mails, mailsShown = now, shown
  ns.char.news = (next(now) or next(unread)) and "left" or nil
  for _, o in pairs(now) do o.unread = unread[o.mail.header] or 0 end
  for key, o in pairs(before) do
    local m, gone = o.mail, o.n - (now[key] and now[key].n or 0)
    if gone > 0 and (unread[m.header] or 0) > o.unread then now[key] = o -- keep the last readable count while unresolved
    elseif taken and gone > 0 and (not only or key == only) then
      if m.kind == "buyer" then
        ns.Count("mail", m.id, -gone)
        ns.Brought(m.id, gone)
        if only and ns.char.inbox then ns.Count("inbox", m.id, -gone) end
      elseif M.HasGoods(m) then ns.Ledger.Returned(m, gone) else for _ = 1, gone do ns.Ledger.Paid(m) end end
    end
  end
  if only then return end
  if not hidden then onlyReturns(unread) end
  local awaited = ns.char.mail
  for _, o in pairs(now) do if o.mail.kind == "buyer" then purchases[o.mail.id] = o.n end end
  expect(purchases)
  ns.char.inbox = not (unread.buyer or hidden) and purchases -- false: we did not see all of it
  if not ns.char.coming then return onlyInbox() end
  if unread.buyer then return end
  -- A purchase can come in several mails. Until then, keep it awaited.
  for id, n in pairs(awaited) do if n > (purchases[id] or 0) then return end end
  ns.char.coming = nil
end

-- char.coming: something was bought but has not been accounted for in the inbox. The mail icon can be for any letter.
-- Saved so a /reload before delivery does not offer the same purchase again.
function M.Bought() ns.char.coming = true end

-- char.news: mail came since we last looked inside. True when it can be about our auctions: money, or goods that expired.
-- One look is enough, as the player may leave other mail unread. "left": auction mail was still there, maybe as it did not fit.
function M.News()
  if ns.char.news == "left" then return true end
  if not (ns.char.news and HasNewMail()) then return false end
  for _, k in ipairs(ns.char.sold) do if k.left > 0 then return true end end
  return next(ns.char.posted) ~= nil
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
    if not ns.at.mail then ns.char.news = ns.char.news or true end
    expect(forgotten)
  end
  told, forgotten = true, {}
  ns.Refresh()
end)
