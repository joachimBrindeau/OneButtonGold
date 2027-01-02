-- Initializes the addon event lifecycle.
local _, ns = ...

local handlers = {}
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
  if not ns.db and event ~= "PLAYER_LOGIN" then return end
  for _, fn in ipairs(handlers[event]) do securecallfunction(fn, ...) end -- shows an error and goes on: the others must still hear it
end)

-- events: one or more, with spaces between them.
function ns.On(events, fn)
  for event in events:gmatch("%S+") do
    local registered, first = GetOrCreateTableEntry(handlers, event)
    if first then frame:RegisterEvent(event) end
    table.insert(registered, fn)
  end
end

-- Returns a function that runs fn on the next frame, once, however often it is called until then.
function ns.Once(fn)
  local due
  return function()
    if due then return end
    due = true
    C_Timer.After(0, function() due = nil fn() end)
  end
end

ns.DAY = SECONDS_PER_DAY
ns.POST_FOR = 2 -- how long we post: the second choice in Blizzard's list. Not the player's last one there, as deposits would change with it.
ns.ANSWER = 10 -- seconds the game gets to answer what we asked, such as a purchase or a post
ns.PATIENCE = 300 -- the most seconds until we look again at what still loads, as some of it may never come
-- True when that was less than these seconds ago, or without a limit: while the game may still answer what we asked then.
-- False without a time: it never was, or nobody knows when.
function ns.Recent(at, seconds) return at and time() - at < (seconds or ns.ANSWER) or false end
-- The seconds until the next look at what still loads: less and less often. last: what this gave before, nil for the first look.
function ns.NextLook(last) return last and math.min(ns.PATIENCE, last * 2) or ns.ANSWER end

ns.On("PLAYER_LOGIN", function()
  local db, char = OneButtonGoldDB or {}, OneButtonGoldCharDB or {}
  ns.db, ns.char, OneButtonGoldDB, OneButtonGoldCharDB = db, char, db, char
  -- db.single: materials not sold in bulk. db.deposit: for one of an item, from the last time we posted it.
  -- db.coins: pouches of coins we opened, by item: { n, copper }, see Rewards.lua.
  -- db.keepUndercut: true when the player turned cancelling off in the settings.
  -- db.special: what vendors sell for more than gold: by item and seller { price, costs, stock, at, gone }, see Vendors.lua.
  -- who: the seller seen last. others: the same of each seller seen before, by name.
  for _, k in ipairs({ "vendor", "special", "sales", "never", "deposit", "single", "prices", "coins" }) do db[k] = db[k] or {} end
  -- char.form: how many steps of Form.lua were done.
  -- char.loss: the most to lose for a skill point in the Leveler profile, nil for none.
  -- char.mode: the key of the profile. char.collect: the skill line of the profession to collect recipes of.
  -- char.level: the skill line of the only profession to level, nil for all.
  -- char.keepBags, char.keepBank: true when Cleaner may not sell from there.
  -- char.banked: how many of each item in the bank Cleaner may sell, as last seen. Nil until it was open once.
  -- char.brought: goods in the bags that came there for the plan of Cleaner, by item.
  -- char.known: how many recipes of each profession we know.
  -- char.spots: where the player found vendors and services, by name.
  -- char.absent: where nobody was found, by unit as in the spots: a list of { continent, at, seen }, see ns.Away.
  -- char.read: the skill and cap of each profession when it was last open. char.listed: units in our running auctions, by item.
  -- char.reading: true until all of them are open once for a new profile, as its plan waits for that.
  -- char.asked: what one of them brings after the cut, by item.
  -- char.cash: { copper, at, units }, the money in the mailbox when last seen. units: how many sold, by name and unit price.
  -- char.sold: sales counted before their mail came, see Stops/Ledger.lua.
  -- char.returning, char.expired: goods of cancelled and expired auctions that wait in the mail.
  -- char.undercut: our auctions that current listings showed to be worth taking back, by auction: { id, qty, asked, unit, ends, sent }.
  -- char.passed: what the player passed over until the next plan, see Core.Pass.
  -- char.posted: what our unsold goods cost us, by name, as a sale mail has no item ID. most: the dearest one.
  -- own: how many of them the player bought for himself. char.own: the same of those not posted, by item.
  -- char.lessons: recipes we do not know yet. char.refused: goods a vendor refused to sell to this character:
  -- the level they need, or 0 when the game did not tell.
  -- char.unseen: goods worth buying from a vendor nobody has visited yet, see Data/Market/Catalogue.lua.
  -- char.taught: what trainers teach, by the name of the recipe: { cost, skill, level, who }.
  -- False when he refuses to teach it to us.
  -- char.enchanted: the enchants we put on an item, by its GUID and the recipe. Any other one is the player's.
  -- char.enchantCost: what the materials of enchants cost that made no item. It is part of char.earned.
  -- char.deliveries: ordered exchanges still to do, with the chosen alternative and completed runs.
  for _, k in ipairs({ "recipes", "lessons", "known", "taught", "read", "mail", "paid", "posted", "listed", "asked", "refused", "unseen", "log", "spots", "totals",
    "absent", "sold", "returning", "expired", "undercut", "brought", "deliveries", "own", "enchanted" }) do char[k] = char[k] or {} end
end)
