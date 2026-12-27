-- Shared state: saved variables, open windows, event dispatch and small helpers.
local _, ns = ...
ns.at = {} -- which windows are open: ah, mail, merchant, craft

local watch -- bag count we expect to change: { id, count, fn }

function ns.Say(text) print(NORMAL_FONT_COLOR:WrapTextInColorCode("Next Gold:") .. " " .. text) end
ns.LOADING = "Loading..."
ns.ANSWER = 10 -- seconds a purchase or a post gets to be answered
local names = {} -- names the game had not loaded yet: true while we wait, false once it has answered
function ns.Name(id)
  local name = C_Item.GetItemNameByID(id)
  if name then return name end
  if names[id] == nil then names[id] = true C_Item.RequestLoadItemDataByID(id) end
  return names[id] and ns.LOADING or "item " .. id
end
-- An amount of an item, for the button and the chat. qty: a number, or a text such as "2 of 5".
function ns.Goods(qty, id) return qty .. " " .. ns.Name(id) end
function ns.Money(copper) return GetMoneyString(math.floor(copper + 0.5), true) end
-- Coppers say nothing in a sum of gold, nor silver in a hundred.
function ns.Rounded(copper)
  local unit = copper >= 1000000 and 10000 or copper >= 10000 and 100 or 1
  return ns.Money(math.floor(copper / unit + 0.5) * unit)
end

-- Money gained is green, money lost is red.
function ns.Signed(copper, money)
  return copper < 0 and RED_FONT_COLOR:WrapTextInColorCode("-" .. money(-copper)) or GREEN_FONT_COLOR:WrapTextInColorCode("+" .. money(copper))
end
function ns.Bags(id) return C_Item.GetItemCount(id) or 0 end
-- What the button does next. Without run there is nothing to click: wait, or go somewhere.
-- about: one short line on what happens and why, shown in the tooltip of the button.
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
-- What the plan needs from one place. have: what counts as ours before going there. stock(id): how many are there.
local function toFetch(have, stock)
  local out = {}
  for _, s in ipairs(ns.Shortages(have)) do
    local qty = math.min(s.qty, stock(s.id))
    if qty > 0 then out[#out + 1] = { id = s.id, qty = qty, source = s.source } end
  end
  return out
end
-- Purchases in the mail, before what is in the bank. The player may have bought others for himself.
function ns.ToCollect() return toFetch(ns.Free, function(id) return ns.char.mail[id] or 0 end) end
function ns.ToWithdraw() return toFetch(function(id) return ns.Incoming(id) - ns.Bank(id) end, ns.Bank) end
-- Adds what really happened to the log. kind: planned, bought, failed, crafted, posted, sold, expired, cancelled,
-- changed, held or skipped. e: { id or name, qty, copper (negative: spent), unit (price for one), profit, gain, why }.
-- The same thing again, on the same day, adds to its entry, which moves to the end.
local LOG_DAYS = 14
ns.logged = 0 -- goes up when the log must be drawn again
function ns.Day(at) return date("%Y%m%d", at) end
function ns.Log(kind, e)
  local log = ns.char.log
  ns.logged = ns.logged + 1
  e.kind, e.at = kind, e.at or time()
  for i, old in ipairs(log) do
    if (e.qty or e.why) and old.kind == kind and old.id == e.id and old.name == e.name and old.unit == e.unit
      and old.why == e.why and ns.Day(old.at) == ns.Day(e.at) then
      for _, k in ipairs({ "qty", "copper", "profit" }) do e[k] = old[k] and old[k] + (e[k] or 0) or e[k] end
      table.remove(log, i) -- the only one
    end
  end
  log[#log + 1] = e
end
-- Since the start, by product: how many sold, how many came back unsold, and the real profit.
-- gap: how much more its sales earned than planned, nil when unknown.
function ns.Total(id, sold, unsold, profit, gap)
  local totals = ns.char.totals
  local t = totals[id] or { sold = 0, unsold = 0, profit = 0 }
  totals[id] = { sold = t.sold + sold, unsold = t.unsold + unsold, profit = t.profit + (profit or 0),
    gap = gap and (t.gap or 0) + gap or t.gap }
end
local function trimLog()
  local all, oldest = ns.char.log, time() - LOG_DAYS * 24 * 3600
  ns.char.log = {}
  for _, e in ipairs(all) do if e.at >= oldest then ns.Log(e.kind, e) end end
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
  -- db.single: materials not sold in bulk. db.deposit: for one of an item, from the last time we posted it.
  for _, k in ipairs({ "vendor", "sales", "never", "deposit", "single", "scans" }) do db[k] = db[k] or {} end
  -- Prices and demand differ per ruleset and faction. Auctionator's name for this market, like "PvP Horde".
  ns.market = Auctionator.State.CurrentRealm or "unknown"
  db.sales[ns.market] = db.sales[ns.market] or {}
  -- char.spots: where the player found vendors and services, by name.
  -- char.read: professions we have seen open. char.listed: units in our running auctions, by item.
  -- char.sold: sales counted before their mail came, see Mail.lua.
  -- char.posted: what our unsold goods cost us, by name, as a sale mail has no item ID.
  -- char.lessons: recipes we do not know yet. char.refused: goods a vendor refused to sell to this character:
  -- the level they need, or 0 when the game did not tell.
  for _, k in ipairs({ "recipes", "lessons", "read", "mail", "paid", "posted", "listed", "refused", "log", "spots", "totals", "sold" }) do char[k] = char[k] or {} end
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
