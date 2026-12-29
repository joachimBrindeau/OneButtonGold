-- Simulates mailbox queries, invoices, loot delivery.
local G = ...

function G.openMail() G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") end

-- The server answers after the click: hand over every mail the addon takes.
function G.deliver()
  while G.looted do
    local m = table.remove(G.inbox, G.looted)
    G.looted = nil
    if m.kind ~= "seller" then G.add(m.id, m.n) end
    G.tick()
  end
end

-- The game never sends MAIL_CLOSED: only this tells.
function G.closeMail() G.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.MailInfo) end

-- Mails: { kind = "buyer"|"seller"|"expired"|"cancelled"|"letter", id, n, cod, cash, empty, stacks, invoice, other }. stacks: attachments that share n
-- other: { item, count } in one more attachment
-- invoice: the count on the invoice, when some attachments were already taken. nocount: the invoice has none. bid: paid for all of them. deposit: comes back with a sale
return function()
  Enum.PlayerInteractionType = { MailInfo = 17, Auctioneer = 21 }
  AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_REMOVED_MAIL_SUBJECT = "Auction expired: %s", "Auction cancelled: %s"
  C_Mail = { IsCommandPending = function() return G.pending or false end, CanCheckInbox = function() return true, 0 end }
  HasNewMail = function() return G.icon ~= false end -- the mail icon of the minimap
  GetInboxNumItems = function() return #G.inbox, #G.inbox + G.hidden end
  GetInboxInvoiceInfo = function(i)
    local m = G.inbox[i]
    if m.kind == "buyer" or m.kind == "seller" then return m.kind, m.kind == "seller" and m.loading and "Loading..." or "Item" .. m.id, nil, m.bid or 0, 0, m.deposit or 0, 0, nil, nil, nil, not m.nocount and (m.invoice or m.n) or nil end
  end
  GetInboxHeaderInfo = function(i)
    local m = G.inbox[i]
    local subject = m.kind == "expired" and AUCTION_EXPIRED_MAIL_SUBJECT or m.kind == "cancelled" and AUCTION_REMOVED_MAIL_SUBJECT or "%s"
    return nil, nil, "AH", subject:format("Item" .. m.id), m.kind == "seller" and not m.empty and (m.cash or 5) or 0, m.cod or 0, 1,
      m.kind ~= "seller" and not m.empty and ((m.stacks or 1) + (m.other and 1 or 0)) or nil
  end
  ATTACHMENTS_MAX_RECEIVE = 16
  GetInboxItem = function(i, slot)
    local m = G.inbox[i]
    if m.loading == true or m.loading == slot then return end -- an attachment exists before the client can read its details
    if m.kind ~= "seller" and slot <= (m.stacks or 1) then return "Item" .. m.id, m.id, nil, m.n / (m.stacks or 1) end
    if m.other and slot == (m.stacks or 1) + 1 then return "Item" .. m.other[1], m.other[1], nil, m.other[2] end
  end
  AutoLootMailItem = function(i) G.looted = i end
  TakeInboxItem = function(i) G.looted = i end
end
