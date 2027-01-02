-- What the plan still needs, where to get it, and what it leaves over.
local _, ns = ...

-- Materials still to get. have: what counts as ours, ns.Incoming unless told otherwise.
function ns.Shortages(have, lines)
  local all = not lines
  lines = lines or ns.Lines()
  ns.Planner.Parts(lines, ns.Incoming)
  have = have or ns.Incoming
  local out, seen = ns.Planner.Shortages(lines, have), {}
  for _, s in ipairs(out) do seen[s.id] = s end
  for _, s in ipairs(all and ns.Deliveries.Shortages() or {}) do
    local other = seen[s.id]
    if other and other.source == "ah" and s.source == "ah" then
      other.qty, other.limit, other.delivery = other.qty + s.qty, math.min(other.limit, s.limit), s.qty
    else
      table.insert(out, 1, s)
    end
    seen[s.id] = s
  end
  for _, l in ipairs(lines) do -- tools too: one of each, from a vendor, for less than the plan earns
    for _, t in ipairs(ns.ToolsFor(l)) do
      if t.id and not seen[t.id] and have(t.id) <= 0 then
        seen[t.id] = true
        out[#out + 1] = { id = t.id, qty = 1, unit = ns.Sources.VendorPrice(t.id), limit = ns.char.plan.profit, source = "vendor", tool = true }
      end
    end
  end
  return out
end

-- The most we pay for one of a material, in whole copper as the Auction House asks.
function ns.BuyLimit(s) return math.floor(s.limit) end

-- A plan order must not supply one of our deliveries through a different purchase.
-- A quest the player accepted has no purchase of its own: the plan buys on, and that quest keeps what it needs first.
-- Nor is anything bought that the bank has, until a profile that cleans knows whether it may use that.
function ns.CanBuy(s)
  if not s.delivery and ns.BankUnread() and ns.Bank(s.id) > 0 then return false end
  local kept, ours = ns.KeptAside(s.id)
  return s.delivery or ours == 0 or ns.Owned(s.id) >= kept
end

-- Purchase progress and the quantity left to buy, for both the list and the merchant.
function ns.Purchases(shortages)
  local items, byID = {}, {}
  for _, s in ipairs(shortages or ns.Shortages()) do
    s.bags, s.mail = ns.Free(s.id), ns.Mailed(s.id)
    items[#items + 1] = s
    if not byID[s.id] or s.delivery then byID[s.id] = s end
  end
  for _, l in ipairs(ns.Lines()) do
    if ns.Planner.Resells(l) then
      -- A later scan can lower the sale price while the round goes on.
      local limit = math.min(l.inputs[1].unit * ns.Planner.SLIPPAGE, ns.Planner.Net(l.price) + (l.loss or 0))
      local s = { id = l.output, qty = l.left, bags = l.toPost, mail = 0, line = l,
        unit = l.unitCost, limit = limit, source = "vendor" }
      items[#items + 1] = s
      if not (byID[s.id] and byID[s.id].delivery) then byID[s.id] = s end
    end
  end
  return items, byID
end

-- Purchases for the rest of the plan, without trips the player passed over. Live approval is separate.
function ns.PlanPurchases(shortages)
  local items = ns.Purchases(shortages)
  if ns.Core.Passed("ah") then return tFilter(items, function(i) return i.source ~= "ah" end, true) end
  return items
end

-- Posting can wait for a better price or for a trip the player passed over.
function ns.PlanPosting(line)
  if not ns.ReadyToPost(line) then return false end
  if ns.Core.Passed("ah") then return false, "Skipped" end
  return true
end

-- What the plan can buy now, from vendors and at the Auction House. Not what costs more than it may.
-- Then the first item we cannot afford, whether the ceiling prevents it, and an item without a current vendor price.
function ns.ToBuy(shortages)
  local shops, ah, poor, capped, unpriced = {}, {}
  for _, s in ipairs(ns.PlanPurchases(shortages)) do
    local vendor = s.source == "vendor"
    if s.qty > 0 and ns.CanBuy(s) then
      local unit = s.unit
      if vendor then unit = ns.Sources.VendorPrice(s.id) end
      if not unit then unpriced = unpriced or s.id
      elseif unit <= s.limit then
        local short = ns.Core.Short(s.id, 1, unit)
        if short == "gold" then poor = poor or s.id
        elseif short then capped = capped or s.id
        else table.insert(vendor and shops or ah, s) end
      end
    end
  end
  return shops, ah, poor or capped, not poor and capped ~= nil, unpriced
end
-- What both consumers need from one place. The plan's row and position win when both fetch the same item.
-- Every item to fetch tells what for in use, as every one to buy does: see LEADS in PlanRows.lua.
local function toFetch(have, stock, deliveryHave, deliveryStock)
  local out, byID = {}, {}
  local function fetch(needs, stockAtStop, present)
    for _, s in ipairs(needs) do
      local qty = math.min(s.qty - (present and present(s.id) or 0), stockAtStop(s.id))
      if qty > 0 then
        local row = byID[s.id]
        if row then row.qty = row.qty + qty
        else
          row = { id = s.id, qty = qty, use = present and "delivery" or s.tool and "tool" or "craft" }
          out[#out + 1], byID[s.id] = row, row
        end
      end
    end
  end
  fetch(ns.Shortages(have, ns.Lines()), stock)
  fetch(ns.Deliveries.FetchNeeds(), deliveryStock, function(id) return ns.Deliveries.Stock(id, deliveryHave(id)) end)
  return out
end

-- Materials in the bank, and goods to post that the player put there.
function ns.ToWithdraw()
  if ns.Core.Passed("bank") then return {} end
  local out = toFetch(ns.Arriving, ns.BankedMaterials, function(id) return ns.Bags(id) + ns.Mailed(id) end, ns.Bank)
  for _, l in ipairs(ns.Lines()) do
    local qty = ns.PlanPosting(l) and ns.BankedGoods(l.output, l.toPost) or 0
    if qty > 0 then out[#out + 1] = { id = l.output, qty = qty, use = "post" } end
  end
  for _, i in ipairs(ns.ToVendor()) do
    local qty = math.min(i.qty - ns.VendorStock(i.id), ns.BankedMaterials(i.id))
    if qty > 0 then out[#out + 1] = { id = i.id, qty = qty, use = "vendor" } end
  end
  return out
end

-- What to take first when not everything fits, lowest first: what needs no empty slot, then materials of the best
-- craft, the one we have least of before the others, so that it can be made and gives its room back. Then goods to
-- sell, in the order of the plan.
function ns.Rank(id, count)
  if count <= ns.InStacks(id) then return 0 end
  local lines = ns.Lines()
  local free
  for n, l in ipairs(lines) do
    for _, i in ipairs(ns.Planner.Inputs(l)) do
      if i.id == id then
        free = free or ns.Free(id)
        local covered = free / (i.qty * l.left)
        if covered < 1 then return n + covered end
      end
    end
  end
  local _, index = ns.Line(id)
  return index and #lines + index or math.huge
end

-- The tools our recipes need: { [name] = true }.
function ns.ToolNames()
  local tools = {}
  for _, r in pairs(ns.char.recipes) do for _, name in ipairs(r.tools or {}) do tools[name] = true end end
  return tools
end
-- What our recipes need and make: { tools, goods = { [id] = true } }.
local function crafting()
  local goods = {}
  for _, r in pairs(ns.char.recipes) do
    local made = ns.Planner.Product(r)
    if made then goods[made] = true end
    for _, i in ipairs(r.takes[1]) do goods[ns.Planner.ItemOf(i.key)] = true end
  end
  return { tools = ns.ToolNames(), goods = goods }
end
-- What to do with something we paid for and the plan does not use, which step does it: "post", "vendor" or "collect",
-- and what it is kept for when none does: "sale", "craft", "tool" or "own", the player's own use. Nil while nobody knows.
-- No step for what the player may have bought for himself: what we neither craft with nor saw at a vendor, or is soulbound.
local WAITS = ns.Planner.WAITS
-- What brings the most, counting that posted goods may not sell and come back: the same for loot and for what we paid for, which is never
-- posted at a loss. One cheap listing today is no reason to give it away: its usual price must bring less than a vendor too.
-- A vendor who pays nothing is no place to sell. why: WAITS when a craft waits for it.
local function bestSale(id, sale, vendor, why)
  local paid, sold, expired = ns.char.paid[id] or 0, ns.Sources.Sales(ns.Name(id))
  local share = ns.Planner.Share(sold, expired, ns.Sources.SaleRate(id))
  local deposit = ns.Sources.Deposit(id)
  local function brings(price) return ns.Planner.Expected(price, share, deposit, vendor) end
  local now = brings(sale.now)
  local gain = ns.Planner.Net(sale.now) - paid -- of one that sells
  if now > vendor and gain > 0 then return "Your next plan posts it, " .. ns.Signed(gain, ns.Rounded) .. " each", "post", "sale" end
  if why == WAITS then return WAITS, nil, "craft" end
  if vendor == 0 or math.max(now, brings(sale.median)) > vendor then return WAITS, nil, "sale" end
  return "Sell for " .. ns.Money(vendor) .. " each", "vendor", "sale"
end
local qualityOf = ns.Fact(function(id) return C_Item.GetItemQualityByID(id) end)
local function adviceForLoot(id)
  local vendor, sale = ns.Sources.VendorPays(id), ns.Loose(id) > 0 and ns.Sources.Price(id)
  if not vendor then return ns.LOADING end
  if sale then return bestSale(id, sale, vendor) end
  if vendor > 0 and qualityOf(id) == Enum.ItemQuality.Poor then return "Sell for " .. ns.Money(vendor) .. " each", "vendor", "sale" end
  return vendor > 0 and "No price known, a vendor pays " .. ns.Money(vendor) or "No price known", nil, "sale"
end
local function advice(id, why, known, unbound)
  if not ns.char.paid[id] then return adviceForLoot(id) end
  if known.tools[ns.Name(id)] then return ns.TOOL, nil, "tool" end
  local ours = (ns.Core.Cleans() or known.goods[id] or ns.db.vendor[id]) and not ns.db.never[ns.VendorKey(id)] or nil
  local owned = ns.Stored(id)
  if owned == 0 then return "Collect it at a mailbox", ours and "collect" end
  local vendor, bags = ns.Sources.VendorPays(id), ns.Bags(id)
  if not vendor then return ns.LOADING end
  if (bags > 0 and unbound(id) or 0) + owned - bags <= ns.ToPost(id) then
    return vendor > 0 and "Soulbound, use it or sell it to a vendor" or "Soulbound, use it or drop it", nil, "own"
  end
  local sale = ns.Sources.Bound(id) == false and ns.Sources.Price(id)
  if not sale then return "No price known now", nil, "sale" end
  local text, act, kept = bestSale(id, sale, vendor, why)
  return text, ours and act, kept
end

-- Paid materials that the plan does not use: { id, qty, why, advice, act, kept } each.
-- Goods to post are not materials. act: the step that deals with it, nil when it stays.
function ns.LeftOver(inMail)
  local out, need = {}, ns.Planner.Needs(ns.Lines())
  local unused = ns.char.plan and ns.char.plan.unused or {}
  local cleared = ns.char.plan and ns.char.plan.cleared
  local cleans = ns.Core.Cleans()
  local ids = inMail and ns.char.mail or ns.char.paid
  if cleans and not inMail then
    ids = ns.ForSale()
    for id in pairs(ns.char.paid) do if ns.Mailed(id) > 0 then ids[id] = true end end
  end
  for id in pairs(ids) do
    local owned = (cleans or ns.char.paid[id]) and (cleans and ns.PlanVendorable(id) + ns.PlanBank(id) or ns.Stored(id))
    if owned and (not inMail or owned == 0) then
      local qty = ns.AfterDeliveries(id, owned + ns.Mailed(id)) - ns.ToPost(id) - (need[id] and need[id].qty or 0)
      if qty > 0 and not ns.Recipes.Teaches(id) then out[#out + 1] = { id = id, qty = qty, why = unused[id] or "Not in this plan" } end
    end
  end
  local known = out[1] and crafting()
  -- Share one live bag walk within this list only. Callers that act on a single item still read it live.
  local counts
  local function unbound(id)
    if not counts then
      counts = {}
      ns.EachPostable(function(info) counts[info.itemID] = (counts[info.itemID] or 0) + info.stackCount end)
    end
    return counts[id] or 0
  end
  local kept, noBank, noMail = {}, ns.Core.Passed("bank"), ns.Core.Passed("mail")
  local function leave(i, qty, why)
    if qty > 0 then
      kept[#kept + 1] = { id = i.id, qty = qty, why = i.why, advice = why, kept = "sale" }
      i.qty = i.qty - qty
    end
  end
  for _, i in ipairs(out) do
    i.advice, i.act, i.kept = advice(i.id, i.why, known, unbound)
    if i.act == "collect" and noMail then
      i.advice, i.act, i.kept = "Mailbox skipped", nil, "sale"
    elseif i.act == "vendor" then
      if ns.Core.Passed(ns.SellKey(i.id)) then i.advice, i.act, i.kept = "Skipped", nil, "sale"
      elseif cleared then i.advice, i.act, i.kept = "Your next plan may use it", nil, "craft"
      elseif noBank or noMail then
        local n = ns.VendorStock(i.id)
        local bank = math.min(math.max(0, i.qty - n), ns.BankedMaterials(i.id))
        if noMail then leave(i, math.min(math.max(0, i.qty - n - bank), ns.Mailed(i.id)), "Mailbox skipped") end
        if noBank then leave(i, i.qty - n, "Bank skipped") end
      end
    end
    i.pass = cleans and ns.SellKey(i.id) or nil
  end
  if kept[1] then out = tFilter(out, function(i) return i.qty > 0 end, true) end
  tAppendAll(out, kept)
  return ns.Planner.SortBy(out, "id")
end

-- Goods that a vendor should get and the player did not skip. Only a profile that cleans goes there, or to the bank, for them.
-- here: for a vendor who is already open, whatever the profile.
ns.ANY_VENDOR = "Repair" -- as Questie names those who repair: all of them trade
function ns.ToVendor(here)
  if not (here or ns.Core.Cleans()) then return {} end
  return tFilter(ns.LeftOver(), function(i) return i.act == "vendor" end, true)
end

-- Purchases in the mail, before what is in the bank. The player may have bought others for himself.
-- Then returned auctions (use "back"). At the mailbox, only the visible inbox is used.
function ns.ToCollect()
  if ns.Core.Passed("mail") then return {} end
  local out = toFetch(ns.Free, ns.ArrivingMail, ns.Bags, ns.Mailed)
  if ns.at.mail then return out end
  -- Only goods that are entirely in the mail can get the collect advice.
  if next(ns.char.mail) then
    for _, i in ipairs(ns.LeftOver(true)) do
      if i.act == "collect" then out[#out + 1] = { id = i.id, qty = math.min(i.qty, ns.Mailed(i.id)), use = "left" } end
    end
  end
  for id in pairs(ns.char.returning) do out[#out + 1] = { id = id, qty = ns.Returning(id), use = "back" } end
  for id, qty in pairs(ns.char.expired) do
    if not ns.char.returning[id] then out[#out + 1] = { id = id, qty = qty, use = "back" } end
  end
  return out
end

-- Our auctions to take back, one item for each: only what current listings confirmed, never what a scan makes likely.
-- None once prices are too old to plan with: then we no longer know. Nor when the player turned cancelling off.
function ns.ToCancel()
  local out = {}
  for auctionID, u in pairs((ns.db.keepUndercut or ns.Core.Outdated() or ns.Core.Passed("ah")) and {} or ns.char.undercut) do
    if not u.ends or time() < u.ends then
      out[#out + 1] = { id = u.id, qty = u.qty, asked = u.asked, auction = auctionID,
        why = ns.Recent(u.sent) and "Cancelling" or "Repost at " .. ns.Money(u.unit) }
    end
  end
  return ns.Planner.SortBy(out, "auction")
end
