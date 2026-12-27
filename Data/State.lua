-- Shared state: saved variables, open windows, event dispatch and small helpers.
local _, ns = ...
ns.at = {} -- which windows are open: ah, mail, merchant, craft

local watch -- bag count we expect to change: { id, count, fn }

function ns.Say(text) print("|cffffd100Next Gold:|r " .. text) end
ns.LOADING = "Loading..."
ns.ANSWER = 10 -- seconds a purchase or a post gets to be answered
local names = {} -- names the game had not loaded yet: true while we wait, false once it has answered
function ns.Name(id)
  local name = C_Item.GetItemNameByID(id)
  if name then return name end
  if names[id] == nil then names[id] = true C_Item.RequestLoadItemDataByID(id) end
  return names[id] and ns.LOADING or "item " .. id
end
function ns.Money(copper) return GetMoneyString(math.floor(copper + 0.5), true) end
function ns.Bags(id) return C_Item.GetItemCount(id) or 0 end
-- What the button does next. Without run there is nothing to click: wait, or go somewhere.
-- about: one short line on what happens and why, shown above the button.
function ns.Step(phase, text, run, about) return { phase = phase, text = text, run = run, about = about } end
function ns.Lines() return ns.char.plan and ns.char.plan.lines or {} end
-- The line that sells an item. Not the one that makes it as a part: parts are never posted.
function ns.Line(id)
  for _, l in ipairs(ns.Lines()) do if l.output == id and not l.part then return l end end
end
ns.LOSS = "Would lose %s each"
-- Goods to post now. Held ones wait for a better price: held is what one would lose now.
function ns.ReadyToPost(line) return line.toPost > 0 and not line.held end
-- How a recipe is named in plans and in what the player never wants.
function ns.RecipeKey(id) return "r" .. id end
-- Counted as TradeSkillMaster does: other combinations of these arguments give wrong numbers.
function ns.Bank(id) return C_Item.GetItemCount(id, true, false, true, false) - C_Item.GetItemCount(id, false, false, false, false) end
-- What crafting may use: goods waiting to be posted are not materials.
function ns.Free(id)
  local line = ns.Line(id)
  return math.max(0, ns.Bags(id) - (line and line.toPost or 0))
end

---------------------------------------------------------------- bag space

-- Slots of the bags that take an item, counted by one of the game's functions.
local function slots(id, count)
  local n, kind = 0, C_Item.GetItemFamily(id) or 0
  for bag = 0, NUM_BAG_SLOTS do
    local _, family = C_Container.GetContainerNumFreeSlots(bag)
    if family == 0 or bit.band(family or 0, kind) > 0 then n = n + count(bag) end
  end
  return n
end
-- Endless while the item is not loaded: better than sending the player to clean up for nothing.
local function stackSize(id) return C_Item.GetItemMaxStackSizeByID(id) or math.huge end
-- How many more fit in the stacks we already have.
local function started(id)
  local stack = stackSize(id)
  return stack < math.huge and -ns.Bags(id) % stack or stack
end
-- How many more of an item fit in the bags. One slot stays empty, or a craft would have no place to go.
-- making: for that craft, which may use it.
function ns.Room(id, making)
  local free = slots(id, C_Container.GetContainerNumFreeSlots) - (making and 0 or 1)
  return started(id) + (free > 0 and free * stackSize(id) or 0)
end
-- How many slots the player must free before this many fit.
function ns.SlotsShort(id, count) return math.max(1, math.ceil((count - ns.Room(id)) / stackSize(id))) end
-- The most of one product to have: the same share of the bags as of the gold.
function ns.Most(id)
  return math.max(1, math.floor(slots(id, C_Container.GetContainerNumSlots) * ns.Planner.MAX_SHARE)) * stackSize(id)
end
-- What to take first when not everything fits, lowest first: what needs no empty slot, then materials of the best
-- craft, the one we have least of before the others, so that it can be made and gives its room back. Then goods to
-- sell, in the order of the plan.
function ns.Rank(id, count)
  if count <= started(id) then return 0 end
  local lines = ns.Lines()
  for n, l in ipairs(lines) do
    for _, i in ipairs(l.kind == "craft" and l.left > 0 and l.inputs or {}) do
      local covered = ns.Free(id) / (i.qty * l.left)
      if i.id == id and covered < 1 then return n + covered end
    end
  end
  local selling = ns.Line(id)
  for n, l in ipairs(lines) do if l == selling then return #lines + n end end
  return math.huge
end

---------------------------------------------------------------- goods and materials

-- Materials that need not be bought: in the bags, on their way by mail, or in the bank.
function ns.Incoming(id) return ns.Free(id) + (ns.char.mail[id] or 0) + ns.Bank(id) end
-- Materials still to get. have: what counts as ours, all of the above unless told otherwise.
function ns.Shortages(have)
  ns.Planner.Parts(ns.Lines(), ns.Incoming)
  have = have or ns.Incoming
  local out, seen = ns.Planner.Shortages(ns.Lines(), have), {}
  for _, l in ipairs(ns.Lines()) do -- tools too: one of each, from a vendor, for less than the plan earns
    for _, t in ipairs(l.recipe and l.left > 0 and ns.Sources.MissingTools(l.recipe) or {}) do
      if t.id and not seen[t.id] and have(t.id) <= 0 then
        seen[t.id] = true
        out[#out + 1] = { id = t.id, qty = 1, unit = ns.Sources.VendorPrice(t.id) or 0, limit = ns.char.plan.profit, source = "vendor", tool = true }
      end
    end
  end
  return out
end
-- Purchases in the mail that the plan needs, before what is in the bank. The player may have bought others for himself.
function ns.ToCollect()
  local out = {}
  for _, s in ipairs(ns.Shortages(ns.Free)) do
    s.qty = math.min(s.qty, ns.char.mail[s.id] or 0)
    if s.qty > 0 then out[#out + 1] = { id = s.id, qty = s.qty } end
  end
  return out
end
-- Adds what really happened to the log. kind: planned, bought, failed, crafted, posted, sold, expired, cancelled,
-- changed, held or skipped. e: { id or name, qty, copper (negative: spent), unit (price for one), profit, gain, why }.
-- The same thing again, on the same day, adds to the newest entry.
local LOG_DAYS = 14
ns.logged = 0 -- goes up when the log must be drawn again
function ns.Day(at) return date("%Y%m%d", at) end
function ns.Log(kind, e)
  local log, now = ns.char.log, time()
  local last = log[#log]
  ns.logged = ns.logged + 1
  if last and (e.qty or e.why) and last.kind == kind and last.id == e.id and last.name == e.name and last.unit == e.unit
    and last.why == e.why and ns.Day(last.at) == ns.Day(now) then
    for _, k in ipairs({ "qty", "copper", "profit" }) do last[k] = e[k] and (last[k] or 0) + e[k] or last[k] end
    last.at = now
    return
  end
  e.kind, e.at = kind, now
  log[#log + 1] = e
end
-- All time, by product: how many sold, how many came back unsold, and the real profit.
function ns.Total(totals, id, sold, unsold, profit)
  local t = totals[id] or { sold = 0, unsold = 0, profit = 0 }
  totals[id] = { sold = t.sold + sold, unsold = t.unsold + unsold, profit = t.profit + (profit or 0) }
end
-- Saved before there were totals: start with what the log still knows.
local function totalsOfLog()
  local totals = {}
  for _, e in ipairs(ns.char.log) do
    local sold, unsold = e.kind == "sold", e.kind == "expired"
    if e.id and e.qty and (sold or unsold or e.kind == "cancelled") then
      ns.Total(totals, e.id, sold and e.qty or 0, unsold and e.qty or 0, e.profit)
    end
  end
  return totals
end
local function trimLog()
  local kept, oldest = {}, time() - LOG_DAYS * 24 * 3600
  for _, e in ipairs(ns.char.log) do if e.at >= oldest then kept[#kept + 1] = e end end
  ns.char.log = kept
end

-- Something a check changed in the plan: in the list of the window, and in the log.
function ns.Changed(id, why)
  local plan = ns.char.plan
  plan.changes = plan.changes or {}
  table.insert(plan.changes, { id = id, qty = 0, why = why })
  ns.Log("changed", { id = id, why = why })
end
-- Purchases on their way by mail: add when paid, subtract when collected or failed.
function ns.Await(id, qty)
  local n = (ns.char.mail[id] or 0) + qty
  ns.char.mail[id] = n > 0 and n or nil
end

-- The most we paid for one of an item, while we have any: old and new ones look the same in the bags.
function ns.Pay(id, unit) ns.char.paid[id] = math.max(ns.char.paid[id] or 0, unit) end

local settling -- goods and counts change in separate events: between those, the lists would be wrong
function ns.Refresh() if ns.UI and not settling then ns.UI.Refresh() end end
function ns.Settle()
  if settling then return end
  settling = true
  C_Timer.After(0.5, function() settling = nil ns.Refresh() end)
end
local STOPS = { ah = "Auctioneer", mail = "Mailbox", bank = "Banker" } -- named as in Questie. A vendor has its own name
function ns.Opened(where, host)
  if not ns.at[where] and where ~= "craft" then ns.Learn(STOPS[where] or UnitName("npc")) end
  ns.at[where] = true
  if ns.UI then ns.UI.Dock(host) end
end
function ns.Closed(where)
  ns.at[where] = nil
  ns.Refresh()
end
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
  ns.db, ns.char = db, char
  if not char.lessons then char.read = nil end -- saved by an older version: read every profession again
  -- db.single: materials not sold in bulk. db.deposit: for one of an item, from the last time we posted it.
  for _, k in ipairs({ "vendor", "sales", "never", "deposit", "single", "scans" }) do db[k] = db[k] or {} end
  -- Prices and demand differ per ruleset and faction. Auctionator's name for this market, like "PvP Horde".
  ns.market = Auctionator.State.CurrentRealm or "unknown"
  local _, first = next(db.sales)
  if first and first.sold then db.sales = { [ns.market] = db.sales } ns.Sources.Scanned() end -- saved before they were kept per market
  db.sales[ns.market] = db.sales[ns.market] or {}
  -- char.spots: where the player found vendors and services, by name.
  -- char.read: professions we have seen open. char.listed: units in our running auctions, by item.
  -- char.posted: what our unsold goods cost us, by name, as a sale mail has no item ID.
  -- char.lessons: recipes we do not know yet. char.refused: goods a vendor refused to sell to this character:
  -- the level they need, or 0 when the game did not tell.
  for _, k in ipairs({ "recipes", "lessons", "read", "mail", "paid", "posted", "listed", "refused", "log", "spots" }) do char[k] = char[k] or {} end
  for _, l in ipairs(char.plan and char.plan.lines or {}) do -- saved before lines had their own cost
    local counts = l.profit > 0
    if l.held == true then l.held = nil end -- without the loss: looked at again on the next visit
    l.spend, l.share = l.spend or counts and l.unitCost * l.yield * l.runs or 0, l.share or counts and 1 or 0
  end
  for id, level in pairs(char.refused) do if level == true then char.refused[id] = nil end end -- older versions never tried
  char.totals = char.totals or totalsOfLog()
  trimLog()
  if ns.UI then ns.UI.Create() end
end)

ns.On("PLAYER_MONEY", ns.Refresh)
ns.On("BANKFRAME_OPENED", function() ns.Opened("bank") end)
ns.On("BANKFRAME_CLOSED", function() ns.Closed("bank") end)

-- Names arrive one by one, and for other addons too: show ours together, on the next frame.
local arriving
ns.On("ITEM_DATA_LOAD_RESULT", function(id)
  if not names[id] then return end
  names[id] = false
  ns.logged = ns.logged + 1
  if not arriving then arriving = true C_Timer.After(0, function() arriving = nil ns.Refresh() end) end
end)

-- What really entered or left the bags is what counts, not what we asked for.
ns.On("BAG_UPDATE_DELAYED", function()
  if watch then
    local count = ns.Bags(watch.id)
    local change = count - watch.count
    watch.count = count
    if change ~= 0 then watch.fn(change) end
  end
  if ns.at.craft or ns.at.mail then ns.Settle() end
  ns.Refresh()
end)
