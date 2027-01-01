-- Collects auction mail.
local _, ns = ...
local M = {}
ns.Mail = M

local collecting -- while we empty the inbox: { done, total, mail }, in mails. mail: the one we are taking
local unsettled -- the mail we were taking when the mailbox was opened again: its inbox tells whether it left
local arrived -- the mailbox was just opened: collect by itself, once, so that full bags do not make it try for ever
local loaded -- the inbox was read since the mailbox was opened
local refill -- waiting for the game's inbox refresh after a take opened room: { shown, refused, done }
local PACE, WAIT = 0.15, 6.3 -- Open All Mail uses the same pace, and waits for the current command to finish.

local function fits(m) return not M.HasGoods(m) or m.count <= ns.Room(m.id) end
local function tooBig(m) return not fits(m) end
local function rank(m) return M.HasGoods(m) and ns.Rank(m.id, m.count) or 0 end

-- Count the auction mails that pass the test. Rank them only when we need to pick one.
local function scanMail(test, pick, header)
  local n, index, mail, first, unread = 0, nil, nil, math.huge, 0
  for i = 1, GetInboxNumItems() do
    local m, _, pending = M.Read(i)
    if header and pending == header then unread = unread + 1 end
    if m and test(m) then
      n = n + 1
      local r = pick and rank(m)
      if r and r <= first then index, mail, first = i, m, r end
    end
  end
  return n, index, mail, unread
end

-- Mails like the one we are taking: new mail can arrive meanwhile.
-- Attachments leave one by one, so a mail with goods that is only partly emptied still counts.
local function like(m)
  if m.kind == "seller" then
    local key = M.SaleKey(m)
    return function(o) return o.kind == "seller" and M.SaleKey(o) == key end
  end
  return function(o)
    return o.kind == m.kind and o.id == m.id and o.item == m.item and o.cash == m.cash
      and o.count <= m.count
  end
end

-- What to pass over when the game does not hand over this mail: all with the same goods, as Open All Mail does.
local function skipKey(m) return M.HasGoods(m) and m.id or M.SaleKey(m) end
local function stop() collecting = nil ns.Refresh() end

local function collect(refused, done, openedRoom)
  if ns.at.mail and C_Mail.IsCommandPending() then return end
  M.Track()
  local n, i, mail = scanMail(function(m) return not refused[skipKey(m)] and fits(m) end, true)
  local shown, total = GetInboxNumItems()
  if ns.at.mail and not i and openedRoom and total and total > shown then
    local _, delay = C_Mail.CanCheckInbox()
    local waiting = { shown = shown, refused = refused, done = done }
    arrived, refill = nil, waiting
    ns.Asked(function()
      if refill == waiting then refill = nil ns.Refresh() end
    end, delay)
  end
  if not i or not ns.at.mail then return stop() end
  local same = like(mail)
  local before, _, _, unreadBefore = scanMail(same, false, mail.header)
  local tries = 0
  collecting = { done = done, total = done + n, mail = mail, arrived = function() -- more like it came: one less than now tells that ours left
    local now, _, _, unread = scanMail(same, false, mail.header)
    if now > before then before, unreadBefore = now, unread end
  end }
  local mine = collecting
  AutoLootMailItem(i)
  C_Timer.NewTicker(PACE, function(t)
    if collecting ~= mine then return t:Cancel() end -- the mailbox was opened again: its inbox may not have loaded yet
    local pending = C_Mail.IsCommandPending()
    local failed = mine.failed
    if ns.at.mail and pending then return end
    if not pending then tries = tries + 1 end
    local left, _, _, unread = scanMail(same, false, mail.header)
    local taken = left < before and unread <= unreadBefore
    if ns.at.mail and not failed and not taken and tries < WAIT / PACE then return end
    t:Cancel()
    if taken then
      if not ns.at.mail then M.Track(mail) end
      return collect(refused, done + 1, not failed and GetInboxNumItems() < shown)
    end
    if not ns.at.mail then return stop() end
    -- Whatever the reason, the other mails can still be taken.
    refused[skipKey(mail)] = true
    if failed then arrived = nil end -- without an answer it may only be loading: then once more by itself
    ns.Say(M.HasGoods(mail) and ns.Room(mail.id, true) < 1 and "No bag space for " .. mail.item .. ". Make room and try again."
      or "The game did not hand over " .. mail.item .. ". Skipped for now. Try again after this run.")
    collect(refused, done)
  end)
end

function M.Collect() return collect({}, 0) end
-- Counts what left the open inbox by now: goods can reach the bags before the game tells of the inbox.
function M.CatchUp() if ns.at.mail and loaded then M.Track() end end

function M.Step()
  if collecting then
    local item = collecting.mail.item -- a sale can come without its name
    return ns.Waiting("collect", "Collecting mail" .. (item and ": " .. item or ""), ns.Turn(collecting.done + 1, collecting.total))
  end
  if refill then return ns.Waiting("collect", "Waiting for more mail") end
  local n = ns.Core.Passed("mail") and 0 or scanMail(fits)
  if n > 0 then return ns.Step("collect", "Collect " .. ns.Many(n, "auction mail"), M.Collect, nil, { pass = "mail" }) end
end

-- The goods of a mail that do not fit in the bags, and how many. Saved in char.big, or away from the mailbox, or after
-- a /reload, we would send the player back there before there is room.
function M.TooBig()
  if ns.at.mail then ns.char.big = select(3, scanMail(tooBig, true)) end
  local big = ns.char.big
  if big and tooBig(big) then return big.id, big.count end
end

-- Goods that come by mail are counted here, not by the watch of an earlier purchase. Until they are taken, late vendor
-- goods still count there.
local function taking(i)
  for slot = 1, ATTACHMENTS_MAX_RECEIVE do
    local _, id = GetInboxItem(i, slot)
    if id then ns.Watch(id) end
  end
end
hooksecurefunc("AutoLootMailItem", taking)
hooksecurefunc("TakeInboxItem", taking)
ns.On("MAIL_SHOW", function()
  unsettled = collecting and collecting.mail or unsettled
  arrived, loaded, collecting, refill = true, nil, nil, nil
  M.ResetInbox(unsettled)
  ns.Opened("mail", MailFrame)
end)
ns.On("MAIL_INBOX_UPDATE", function()
  if not ns.at.mail then return end
  if unsettled then
    M.Track(unsettled)
    unsettled = nil
    M.ResetInbox()
  end
  loaded = true
  M.Track()
  if collecting then collecting.arrived() end
  if refill and not C_Mail.IsCommandPending() then
    local shown, total = GetInboxNumItems()
    if shown > refill.shown or shown == total then
      local waiting = refill
      refill = nil
      collect(waiting.refused, waiting.done)
    end
  end
  if arrived and not collecting and not C_Mail.IsCommandPending() and scanMail(fits) > 0 then arrived = nil M.Collect() end
  ns.Refresh()
end)
ns.On("MAIL_FAILED", function(id) if collecting then collecting.failed = id or true end end)
-- MAIL_CLOSED never comes in this game.
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind)
  if kind == Enum.PlayerInteractionType.MailInfo then refill = nil ns.Closed("mail") end
end)
