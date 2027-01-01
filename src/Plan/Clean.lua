-- What a profile that cleans may use of what the character holds: all of it, less what must stay.
-- In every other profile these counts are those of the game.
local _, ns = ...

local function cleans() return ns.Core.Cleans() end

ns.TOOL = "A tool to craft with" -- why it stays, here and among paid goods the plan does not use

-- Why goods of this kind always stay, nil when they may go. tools: the names of what our recipes need.
local function kindStays(id, tools)
  if ns.db.never[ns.VendorKey(id)] then return "Never suggested" end
  return tools[ns.Name(id)] and ns.TOOL or nil
end
-- Why this stack stays. The second result: goods like it may go once the plan itself brought them in.
local function stackStays(info, bag, slot)
  local id, name = info.itemID, C_Item.GetItemNameByID(info.itemID)
  local bound = ns.Sources.Bound(id)
  if bound == nil or not (name and info.quality) then
    ns.Sources.RequestItem(id)
    return ns.LOADING
  end
  if C_Container.GetContainerItemEquipmentSetInfo(bag, slot) then return "In an equipment set" end
  local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
  if quest.isQuestItem or quest.questID or select(14, C_Item.GetItemInfo(id)) == Enum.ItemBind.Quest then return "Quest item", true end
  if (bound or info.isBound) and info.quality > Enum.ItemQuality.Poor then return "Soulbound" end
  -- Prices and sales are kept by item: those of a random suffix are of other goods.
  if info.hyperlink:match("%[(.-)%]") ~= name then return "Has a random suffix", true end
end

local seen -- the bags in this frame: { at, free, bound, brought, slots, stays, tools }, see look()
local function forget() seen = nil end
ns.LookAgain = forget

-- free: how many may go, by item. bound: those of poor quality that only a vendor takes. brought: those that may only go
-- when the plan brought them in. slots: where they lie. stays: { [id] = { [why] = count } }.
local function look()
  if seen and seen.at == GetTime() then return seen end
  seen = { at = GetTime(), free = {}, bound = {}, brought = {}, slots = {}, stays = {}, tools = ns.ToolNames() }
  local now = seen
  ns.EachStack(function(info, bag, slot)
    local id, n = info.itemID, info.stackCount
    local why, unless = kindStays(id, now.tools), nil
    if not why then why, unless = stackStays(info, bag, slot) end
    if why then
      now.stays[id] = now.stays[id] or {}
      now.stays[id][why] = (now.stays[id][why] or 0) + n
    end
    if why and not unless then return end
    local count = info.isBound and now.bound or why and now.brought or now.free
    count[id] = (count[id] or 0) + n
    now.slots[id] = now.slots[id] or {}
    table.insert(now.slots[id], { bag, slot })
  end)
  return now
end

-- char.brought: goods in the bags that came for the plan, by item: from the bank, a purchase, a craft or an auction.
-- When the bags are left alone, only these may go. Goods that leave the bags are these first, so the player's own stay.
local counts = {} -- how many the bags had, by item
function ns.Brought(id, qty)
  if not cleans() or qty <= 0 then return end
  counts[id] = counts[id] or ns.Bags(id)
  ns.Count("brought", id, qty)
end
local function limit(id, count)
  return ns.char.keepBags and math.min(count, ns.char.brought[id] or 0) or count
end

-- What the plan may use of an item in the bags, and in the bank.
function ns.PlanBags(id)
  if not cleans() then return ns.Bags(id) end
  local now = look()
  return limit(id, (now.free[id] or 0) + math.min(now.brought[id] or 0, ns.char.brought[id] or 0))
end
function ns.PlanBank(id)
  if not cleans() then return ns.Bank(id) end
  if ns.char.keepBank or kindStays(id, look().tools) then return 0 end
  return math.min(ns.Bank(id), (ns.char.banked or {})[id] or 0)
end
-- The same of what can be posted, and where the first of it lies.
function ns.PlanPostable(id)
  if not cleans() then return ns.Postable(id) end
  local n = ns.PlanBags(id)
  for _, s in ipairs(n > 0 and look().slots[id] or {}) do
    local info = C_Container.GetContainerItemInfo(s[1], s[2])
    if info and info.itemID == id and not (info.isLocked or info.isBound) then return n, ItemLocation:CreateFromBagAndSlot(s[1], s[2]) end
  end
  return n
end
-- What a vendor may have of what lies in the bags, soulbound goods of poor quality too.
function ns.PlanVendorable(id)
  local bound = cleans() and look().bound[id] or 0
  return bound > 0 and limit(id, bound + ns.PlanBags(id)) or ns.PlanBags(id)
end
-- The stacks a vendor may have: visit(info, bag, slot).
function ns.EachVendorable(id, visit)
  if not cleans() then return ns.EachPostable(function(info, bag, slot) if info.itemID == id then visit(info, bag, slot) end end) end
  for _, s in ipairs(look().slots[id] or {}) do
    local info = C_Container.GetContainerItemInfo(s[1], s[2])
    if info and info.itemID == id then visit(info, s[1], s[2]) end
  end
end

-- Every item that may go: { [id] = true }.
function ns.ForSale()
  local out, now = {}, look()
  for _, list in ipairs({ now.free, now.bound, now.brought }) do
    for id in pairs(list) do if ns.PlanVendorable(id) > 0 then out[id] = true end end
  end
  for id in pairs(ns.char.banked or {}) do if ns.PlanBank(id) > 0 then out[id] = true end end
  return out
end
-- What stays in the bags, and why: { id, qty, why, kept } each. Not what the player refused, which has its own list.
-- kept: what for, as ns.LeftOver tells it: "tool", or "own" for what only the player can use. Nil while it loads.
function ns.Staying()
  local out = {}
  if ns.char.keepBags then return out end
  for id, reasons in pairs(look().stays) do
    for why, n in pairs(reasons) do
      if why ~= "Never suggested" and not (ns.char.brought[id] and look().brought[id]) then
        out[#out + 1] = { id = id, qty = n, why = why, advice = why, kept = why == ns.TOOL and "tool" or why ~= ns.LOADING and "own" or nil }
      end
    end
  end
  return out
end

-- Why a plan that cleans has nothing to craft or post, and what to do, as two rows for the window. off: the player allows nothing.
function ns.WhyNoSale()
  if ns.char.keepBags and ns.char.keepBank then return { { "Bags and bank are both off" }, { "Turn one on in the gear" }, off = true } end
  if next(ns.ForSale()) then return { { "Nothing to craft or post now" }, { "A vendor gets the rest, or it stays" } } end
  return { { "Nothing left to sell" }, { "What stays is listed under Keep" } }
end

-- True for a recipe that takes or makes what must stay: what is bought or made for it could not be used.
function ns.TouchesKept(r)
  local tools = look().tools
  if kindStays(ns.Planner.Product(r), tools) then return true end
  for _, i in ipairs(r.takes[1]) do if kindStays(ns.Planner.ItemOf(i.key), tools) then return true end end
  return false
end

-- False for a stack in the bank that stays, while others of its kind may go.
function ns.MayTake(info, bag, slot)
  return not cleans() or ns.PlanBank(info.itemID) == 0 or not stackStays(info, bag, slot)
end

-- True until the bank was open once: nobody knows what it holds.
function ns.BankUnread() return cleans() and not ns.char.keepBank and not ns.char.banked end

-- char.banked: how many of each item in the bank may go. The game tells what lies there only while it is open.
local held = {} -- how many the open bank had, by item: those that left it are in the bags now
local function readBank()
  if not (ns.at.bank and cleans()) then return end
  local first, waits, banked = ns.BankUnread(), false, {}
  for id, n in pairs(held) do ns.Brought(id, n - ns.Bank(id)) end
  ns.EachBankStack(function(info, bag, slot)
    local why = stackStays(info, bag, slot)
    if not why then banked[info.itemID] = (banked[info.itemID] or 0) + info.stackCount end
    waits = waits or why == ns.LOADING
  end)
  ns.char.banked, held = banked, {}
  for id in pairs(banked) do held[id] = ns.Bank(id) end
  if waits then C_Timer.After(1, readBank) end
  if first and not ns.Core.Outdated() then ns.Core.NewPlan() end
end

ns.On("BAG_UPDATE_DELAYED", function()
  forget()
  readBank()
  for id in pairs(ns.char.brought) do
    local now = ns.Bags(id)
    ns.Count("brought", id, math.min(0, now - (counts[id] or now)))
    -- While goods and counts still arrive one after the other, there can be more to come.
    if not ns.Settling() then ns.CountAtMost("brought", id, now) end
    counts[id] = now
  end
end)
ns.On("BANKFRAME_OPENED", function() held = {} readBank() end)
ns.On("EQUIPMENT_SETS_CHANGED ITEM_DATA_LOAD_RESULT", forget)

-- What the last plan bought or made is not the player's own, also when the bags are left alone.
function ns.StartCleaning()
  local ids = {}
  for id in pairs(ns.char.paid) do ids[id] = true end
  for _, l in ipairs(ns.Lines()) do if l.toPost > 0 then ids[l.output] = true end end
  for id in pairs(ids) do ns.Brought(id, ns.Bags(id) - (ns.char.own[id] or 0)) end
  readBank()
end
-- The profile no longer cleans: what nobody paid for is the player's own again.
function ns.StopCleaning()
  ns.char.brought, counts = {}, {}
  for _, list in ipairs({ ns.Lines(), ns.Skipped() }) do
    for i = #list, 1, -1 do if list[i].spare and list[i].unitCost == 0 then table.remove(list, i) end end
  end
end
