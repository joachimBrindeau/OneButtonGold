-- Shared state: saved variables, open windows, event dispatch and small helpers.
local _, ns = ...
ns.at = {} -- which windows are open: ah, mail, merchant, craft

local watch -- bag count we expect to change: { id, count, fn }

function ns.Say(text) print("|cffffd100Next Gold:|r " .. text) end
function ns.Name(id) return C_Item.GetItemNameByID(id) or ("item " .. id) end
function ns.Money(copper) return GetMoneyString(math.floor(copper + 0.5), true) end
function ns.Bags(id) return C_Item.GetItemCount(id) or 0 end
function ns.Lines() return ns.char.plan and ns.char.plan.lines or {} end
-- Counted as TradeSkillMaster does: other combinations of these arguments give wrong numbers.
function ns.Bank(id) return C_Item.GetItemCount(id, true, false, true, false) - C_Item.GetItemCount(id, false, false, false, false) end
-- What crafting may use: goods waiting to be posted are not materials.
function ns.Free(id)
  local n = ns.Bags(id)
  for _, l in ipairs(ns.Lines()) do if l.output == id then n = n - l.toPost end end
  return math.max(0, n)
end
-- Materials that need not be bought: in the bags, on their way by mail, or in the bank.
function ns.Incoming(id) return ns.Free(id) + (ns.char.mail[id] or 0) + ns.Bank(id) end
-- Purchases on their way by mail: add when paid, subtract when collected or failed.
function ns.Await(id, qty)
  local n = (ns.char.mail[id] or 0) + qty
  ns.char.mail[id] = n > 0 and n or nil
end

-- The most we paid for one of an item, while we have any: old and new ones look the same in the bags.
function ns.Pay(id, unit) ns.char.paid[id] = math.max(ns.char.paid[id] or 0, unit) end

function ns.Refresh() if ns.UI then ns.UI.Refresh() end end
function ns.Opened(where, host) ns.at[where] = true if ns.UI then ns.UI.Dock(host) end end
function ns.Closed(where) ns.at[where] = nil ns.Refresh() end
function ns.Watch(id, fn) watch = id and { id = id, count = ns.Bags(id), fn = fn } or nil end

---------------------------------------------------------------- events

local handlers = {}
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
  if not ns.db and event ~= "PLAYER_LOGIN" then return end
  for _, fn in ipairs(handlers[event]) do fn(...) end
end)

function ns.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    frame:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end

ns.On("PLAYER_LOGIN", function()
  NextGoldDB, NextGoldCharDB = NextGoldDB or {}, NextGoldCharDB or {}
  local db, char = NextGoldDB, NextGoldCharDB
  db.vendor, db.sales, db.never = db.vendor or {}, db.sales or {}, db.never or {}
  db.deposit = db.deposit or {} -- for one of an item, from the last time we posted it
  db.single = db.single or {} -- materials that are not sold in bulk
  char.recipes, char.mail = char.recipes or {}, char.mail or {}
  if not char.reread then char.read, char.reread = {}, true end -- an older version could lose recipes: read those again
  char.read = char.read or {} -- professions we have seen open
  char.paid = char.paid or {}
  char.posted = char.posted or {} -- what our unsold goods cost us, by name: a sale mail has no item ID
  char.listed = char.listed or {} -- units in our running auctions, by item
  for _, r in pairs(char.recipes) do char.read[r.prof] = true end
  ns.db, ns.char = db, char
  if ns.UI then ns.UI.Create() end
end)

ns.On("PLAYER_MONEY", ns.Refresh)

-- What really entered or left the bags is what counts, not what we asked for.
ns.On("BAG_UPDATE_DELAYED", function()
  if watch then
    local count = ns.Bags(watch.id)
    local change = count - watch.count
    watch.count = count
    if change ~= 0 then watch.fn(change) end
  end
  ns.Refresh()
end)
