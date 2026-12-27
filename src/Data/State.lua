-- Initializes the addon event lifecycle.
local _, ns = ...

local handlers = {}
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
  if not ns.db and event ~= "PLAYER_LOGIN" then return end
  for _, fn in ipairs(handlers[event]) do fn(...) end
end)

-- events: one or more, with spaces between them.
function ns.On(events, fn)
  for event in events:gmatch("%S+") do
    if not handlers[event] then
      handlers[event] = {}
      frame:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
  end
end

ns.On("PLAYER_LOGIN", function()
  local db, char = OneButtonGoldDB or {}, OneButtonGoldCharDB or {}
  ns.db, ns.char, OneButtonGoldDB, OneButtonGoldCharDB = db, char, db, char
  char.budget = nil -- an amount for one plan, from before char.limit: the most gold at work
  -- db.single: materials not sold in bulk. db.deposit: for one of an item, from the last time we posted it.
  for _, k in ipairs({ "vendor", "sales", "never", "deposit", "single", "scans" }) do db[k] = db[k] or {} end
  -- Prices and demand differ per ruleset and faction. Auctionator's name for this market, like "PvP Horde".
  ns.market = Auctionator.State.CurrentRealm or "unknown"
  db.sales[ns.market] = db.sales[ns.market] or {}
  -- char.spots: where the player found vendors and services, by name.
  -- char.read: professions we have seen open. char.listed: units in our running auctions, by item.
  -- char.sold: sales counted before their mail came, see MailAccounts.lua.
  -- char.returning, char.expired: goods of cancelled and expired auctions that wait in the mail.
  -- char.posted: what our unsold goods cost us, by name, as a sale mail has no item ID. most: the dearest one.
  -- char.lessons: recipes we do not know yet. char.refused: goods a vendor refused to sell to this character:
  -- the level they need, or 0 when the game did not tell.
  for _, k in ipairs({ "recipes", "lessons", "read", "mail", "paid", "posted", "listed", "refused", "log", "spots", "totals", "sold",
    "returning", "expired" }) do char[k] = char[k] or {} end
end)
