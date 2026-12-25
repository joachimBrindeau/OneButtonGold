-- Reads the game, decides the next step, and performs it when the player clicks.
local _, ns = ...
local P = ns.Planner
local CALLER = "NextGold"
local C = {}
ns.Core = C

local db, char
local at = {} -- which windows are open: ah, mail, merchant, craft
local live -- current AH lookup: { id, mode, sent, ready, tiers, lowest }
local purchase -- commodity purchase waiting for a price or a confirmation
local watch -- bag count we expect to change: { id, count, line, mode }
local collecting

local function say(text) print("|cffffd100Next Gold:|r " .. text) end
local function name(id) return C_Item.GetItemNameByID(id) or ("item " .. id) end
local function bags(id) return C_Item.GetItemCount(id) or 0 end
local function money(c) return GetMoneyString(math.floor(c + 0.5), true) end
local function refresh() if ns.UI then ns.UI.Refresh() end end
C.Name, C.Money = name, money

---------------------------------------------------------------- data sources

local function price(id)
  local api = Auctionator.API.v1
  local now, age = api.GetAuctionPriceByItemID(CALLER, id), api.GetAuctionAgeByItemID(CALLER, id)
  if not now or not age or age > 1 then return end -- not seen lately: that price means nothing
  -- History is Auctionator's internal data, not its public API: without it we do not guess.
  local ok, history = pcall(function() return Auctionator.Database:GetPriceHistory(tostring(id)) end)
  if not ok or type(history) ~= "table" or not history[1] then return end
  local lows = {}
  for i, day in ipairs(history) do lows[i] = day.minSeen end
  local low, median = P.History(lows)
  return { now = now, low = low, median = median, days = #lows, listed = history[1].available or 0 }
end

local function vendorPrice(id)
  local seen = db.vendor[id]
  if seen then return seen.price end
  return Auctionator.API.v1.GetVendorPriceByItemID(CALLER, id)
end

local function sales(id)
  local s = db.sales[name(id)]
  if s then return s.sold, s.expired end
  return 0, 0
end

-- Bind on pickup goods cannot be sold. Unknown items are requested and used next time.
local function sellable(id)
  local bind = select(14, C_Item.GetItemInfo(id))
  if bind == nil then C_Item.RequestLoadItemDataByID(id) return false end
  return bind ~= 1 and bind ~= 4
end

function C.ScanAge()
  local t = AUCTIONATOR_SAVEDVARS and AUCTIONATOR_SAVEDVARS.TimeOfLastBrowseScan
  return t and time() - t
end

local function openProfession()
  local T = C_TradeSkillUI
  if not T.IsTradeSkillReady() or T.IsTradeSkillLinked() or T.IsTradeSkillGuild() then return end
  if T.IsNPCCrafting and T.IsNPCCrafting() then return end
  local info = T.GetBaseProfessionInfo()
  return info and info.professionName
end

local function readRecipe(id, prof)
  local s = C_TradeSkillUI.GetRecipeSchematic(id, false)
  if not s or not s.outputItemID or not s.reagentSlotSchematics then return end
  local inputs = {}
  for _, slot in ipairs(s.reagentSlotSchematics) do
    if slot.reagentType == Enum.CraftingReagentType.Basic then
      local first = slot.reagents and slot.reagents[1]
      if not first or not first.itemID or (slot.quantityRequired or 0) < 1 then return end
      inputs[#inputs + 1] = { first.itemID, slot.quantityRequired }
    elseif slot.required then
      return
    end
  end
  if #inputs == 0 then return end
  -- A recipe with a cooldown can be made once per plan: never buy materials for more.
  local cooldown = GetSpellBaseCooldown and GetSpellBaseCooldown(id) or 0
  local waiting = C_TradeSkillUI.GetRecipeCooldown(id) or 0
  local once = (cooldown > 60000 or waiting > 60) and 1 or nil
  return { key = "r" .. id, stock = once, kind = "craft", recipe = id, prof = prof, output = s.outputItemID,
    yield = math.max(1, s.quantityMin or 1), inputs = inputs }
end

local function scanRecipes()
  local prof = openProfession()
  if not prof then return end
  local found = {}
  for _, id in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
    local info = C_TradeSkillUI.GetRecipeInfo(id)
    if info and info.learned then found[id] = readRecipe(id, prof) end
  end
  if not next(found) then return end
  for id, r in pairs(char.recipes) do if r.prof == prof then char.recipes[id] = nil end end
  for id, r in pairs(found) do char.recipes[id] = r end
end

local function eachMerchantItem(fn)
  for i = 1, GetMerchantNumItems() do
    local id, info = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
    if id and info and not info.hasExtendedCost and info.isPurchasable ~= false and (info.price or 0) > 0 then
      local stock = info.numAvailable
      if stock and stock < 0 then stock = nil end
      fn(i, id, info.price / math.max(1, info.stackCount or 1), stock)
    end
  end
end

local function scanMerchant()
  local who = UnitName("npc")
  eachMerchantItem(function(_, id, unit, stock) db.vendor[id] = { price = unit, stock = stock, who = who } end)
end

---------------------------------------------------------------- plan

function C.Budget() return math.min(char.budget or math.floor(GetMoney() / 2), GetMoney()) end
function C.SetBudget(copper) char.budget = copper end
function C.Lines() return char.plan and char.plan.lines or {} end
function C.PlanInfo() return char.plan end

function C.MakePlan()
  local opps = {}
  for _, r in pairs(char.recipes) do if sellable(r.output) then opps[#opps + 1] = r end end
  for id, v in pairs(db.vendor) do
    if v.stock ~= 0 and sellable(id) then
      opps[#opps + 1] = { key = "v" .. id, kind = "vendor", output = id, yield = 1, stock = v.stock, inputs = { { id, 1 } } }
    end
  end
  local cache = {}
  local plan = P.Plan(opps, {
    skip = db.never, sales = sales, have = bags, vendor = vendorPrice,
    price = function(id)
      if cache[id] == nil then cache[id] = price(id) or false end
      return cache[id] or nil
    end,
  }, C.Budget())
  -- Goods made earlier but not posted yet stay in the new plan.
  for _, old in ipairs(C.Lines()) do
    if old.toPost > 0 then
      local same
      for _, l in ipairs(plan.lines) do if l.output == old.output then same = l end end
      if same then same.toPost = old.toPost
      else old.left, old.profit = 0, 0 table.insert(plan.lines, old) end
    end
  end
  char.plan, live, watch = plan, nil, nil
  if #plan.lines == 0 then
    say(next(char.recipes) and "Nothing is safe enough at these prices. I need 5 days of price history per item."
      or "Open each of your professions once so I can learn your recipes.")
  end
  refresh()
end

function C.Skip(line, forever)
  if forever then db.never[line.key] = true end
  for i, l in ipairs(C.Lines()) do if l == line then table.remove(char.plan.lines, i) break end end
  live = nil
  refresh()
end

---------------------------------------------------------------- next step

local function incoming(id) return bags(id) + (char.mail[id] or 0) end

local function findInBags(id)
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5 do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == id and not info.isBound and not info.isLocked then
        return ItemLocation:CreateFromBagAndSlot(bag, slot)
      end
    end
  end
end

local function craftable(line)
  local n = line.left
  for _, i in ipairs(line.inputs) do n = math.min(n, math.floor(bags(i.id) / i.qty)) end
  return n
end

local function auctionMail(i)
  local kind = GetInboxInvoiceInfo(i)
  local _, _, _, subject, cash, cod, _, items = GetInboxHeaderInfo(i)
  if (cod or 0) > 0 or ((cash or 0) == 0 and (items or 0) == 0) then return end
  if kind == "seller" or kind == "buyer" then return kind end
  local expired = AUCTION_EXPIRED_MAIL_SUBJECT and AUCTION_EXPIRED_MAIL_SUBJECT:match("^(.-)%%s")
  if expired and #expired > 0 and subject and subject:sub(1, #expired) == expired then return "expired" end
end

local function nextMail()
  for i = GetInboxNumItems(), 1, -1 do
    local kind = auctionMail(i)
    if kind then return i, kind end
  end
end

-- What the merchant in front of us can provide for the plan.
local function merchantStep()
  local best
  local short = {}
  for _, s in ipairs(P.Shortages(C.Lines(), incoming)) do short[s.id] = s end
  eachMerchantItem(function(slot, id, unit, stock)
    if best then return end
    local want, limit, line = 0, 0, nil
    if short[id] then want, limit = short[id].qty, short[id].unit * P.SLIPPAGE end
    for _, l in ipairs(C.Lines()) do
      if l.kind == "vendor" and l.output == id and l.left > 0 then
        want, limit, line = l.left, l.inputs[1].unit * P.SLIPPAGE, l
      end
    end
    if stock then want = math.min(want, stock) end
    want = math.min(want, math.max(1, GetMerchantItemMaxStack(slot) or 1), math.floor(GetMoney() / unit))
    if want > 0 and unit <= limit then
      best = { phase = "buy", text = ("Buy %d %s, %s"):format(want, name(id), money(want * unit)), run = function()
        watch = { id = id, count = bags(id), line = line, mode = "vendor" }
        BuyMerchantItem(slot, want)
      end }
    end
  end)
  return best
end

local function lookup(id, mode, key)
  if live and live.id == id and live.mode == mode and time() - live.sent < 30 then return live.ready end
  if not C_AuctionHouse.IsThrottledMessageSystemReady() then return false end
  key = key or C_AuctionHouse.MakeItemKey(id)
  if not C_AuctionHouse.GetItemKeyInfo(key) then return false end -- being loaded, the ticker retries
  live = { id = id, mode = mode, sent = time() }
  C_AuctionHouse.SendSearchQuery(key, { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }, false)
  return false
end

local function postStep()
  for _, line in ipairs(C.Lines()) do
    local loc = line.toPost > 0 and not line.held and findInBags(line.output)
    if loc then
      if not lookup(line.output, "post", C_AuctionHouse.GetItemKeyFromItem(loc)) then
        return { phase = "post", text = "Checking " .. name(line.output) .. "...", wait = true }
      end
      -- Match the lowest listing, but do not follow a lone absurd one.
      local unit = math.min(live.lowest or line.usual, math.ceil(line.usual * 1.5))
      if unit < P.Floor(line) then
        line.held = true
        say(("Holding %s: it now lists at %s, below what it cost you."):format(name(line.output), money(unit)))
      else
        local qty = math.min(line.toPost, C_AuctionHouse.GetAvailablePostCount(loc) or 0)
        if qty > 0 then
          return { phase = "post", text = ("Post %d %s at %s"):format(qty, name(line.output), money(unit)), run = function()
            watch = { id = line.output, count = bags(line.output), line = line, mode = "post" }
            if C_AuctionHouse.GetItemCommodityStatus(loc) == Enum.ItemCommodityStatus.Commodity then
              if C_AuctionHouse.PostCommodity(loc, 2, qty, unit) then
                AuctionHouseFrame.CommoditiesSellFrame:CachePendingPost(loc, 2, qty, unit)
              end
            elseif C_AuctionHouse.PostItem(loc, 2, qty, nil, unit) then
              AuctionHouseFrame.ItemSellFrame:CachePendingPost(loc, 2, qty, nil, unit)
            end
          end }
        end
      end
    end
  end
end

local function buyStep()
  if purchase then
    if not purchase.total then return { phase = "buy", text = "Getting final price...", wait = true } end
    return { phase = "buy", text = ("Confirm %d %s, %s"):format(purchase.qty, name(purchase.id), money(purchase.total)),
      wait = purchase.confirmed, run = function()
        purchase.confirmed = true
        C_AuctionHouse.ConfirmCommoditiesPurchase(purchase.id, purchase.qty)
      end }
  end
  for _, s in ipairs(P.Shortages(C.Lines(), incoming)) do
    if s.source == "ah" then
      if not lookup(s.id, "buy") then
        return { phase = "buy", text = "Checking " .. name(s.id) .. "...", wait = true }
      end
      local limit, qty, total = math.floor(s.unit * P.SLIPPAGE), 0, 0
      for _, tier in ipairs(live.tiers or {}) do
        if tier.price > limit or qty >= s.qty then break end
        local take = math.min(tier.qty, s.qty - qty)
        qty, total = qty + take, total + take * tier.price
      end
      if qty == 0 then
        say(name(s.id) .. " is no longer cheap enough, so I shrank the plan.")
        P.Shrink(C.Lines(), s.id, incoming(s.id))
        return buyStep()
      end
      if total > GetMoney() then return { phase = "buy", text = "Not enough gold for " .. name(s.id), wait = true } end
      return { phase = "buy", text = ("Buy %d %s, %s"):format(qty, name(s.id), money(total)), run = function()
        purchase = { id = s.id, qty = qty, limit = limit * qty }
        C_AuctionHouse.StartCommoditiesPurchase(s.id, qty)
      end }
    end
  end
end

local function craftStep()
  local prof = openProfession()
  if not prof then return end
  if UnitCastingInfo("player") then return { phase = "craft", text = "Crafting...", wait = true } end
  for _, line in ipairs(C.Lines()) do
    local n = line.kind == "craft" and line.prof == prof and craftable(line) or 0
    if n > 0 then
      if (C_TradeSkillUI.GetRecipeCooldown(line.recipe) or 0) > 0 then
        say(name(line.output) .. " is on cooldown, so I left it out.")
        line.left = 0
      else
        return { phase = "craft", text = ("Craft %d %s"):format(n * line.yield, name(line.output)), run = function()
          C_TradeSkillUI.CraftRecipe(line.recipe, n)
        end }
      end
    end
  end
end

local function mailStep()
  if collecting then return { phase = "collect", text = "Collecting...", wait = true } end
  if nextMail() then return { phase = "collect", text = "Collect auction mail", run = C.Collect } end
end

-- Nothing to do right here: say where to go.
local function directions()
  local function go(phase, text) return { phase = phase, text = text, wait = true } end
  local function seller(id) return db.vendor[id] and db.vendor[id].who or "a vendor" end
  if next(char.mail) then return go("collect", "Collect your purchases at a mailbox") end
  for _, line in ipairs(C.Lines()) do
    if line.kind == "craft" and craftable(line) > 0 then return go("craft", "Open " .. line.prof) end
  end
  local ah
  for _, s in ipairs(P.Shortages(C.Lines(), incoming)) do
    if s.source == "vendor" then return go("buy", ("Buy %d %s from %s"):format(s.qty, name(s.id), seller(s.id))) end
    ah = true
  end
  for _, line in ipairs(C.Lines()) do
    if line.kind == "vendor" and line.left > 0 then
      return go("buy", ("Buy %d %s from %s"):format(line.left, name(line.output), seller(line.output)))
    end
  end
  if ah then return go("buy", "Go to the Auction House to buy") end
  for _, line in ipairs(C.Lines()) do
    if line.toPost > 0 and not line.held then return go("post", "Go to the Auction House to post") end
  end
end

function C.NextStep()
  return (at.mail and mailStep())
    or (at.merchant and merchantStep())
    or (at.ah and (purchase and buyStep() or postStep() or buyStep()))
    or craftStep()
    or directions()
    or { phase = "plan", text = "Make a plan", run = C.MakePlan }
end

function C.Run()
  local step = C.NextStep()
  if step.run and not step.wait then step.run() end
  refresh()
end

-- The four rows of the window.
function C.Phases()
  local buy, craft, post, mail, cost = {}, {}, {}, {}, 0
  for _, s in ipairs(P.Shortages(C.Lines(), incoming)) do
    buy[#buy + 1] = { id = s.id, qty = s.qty }
    cost = cost + s.qty * s.unit
  end
  for _, l in ipairs(C.Lines()) do
    if l.kind == "vendor" and l.left > 0 then
      buy[#buy + 1] = { id = l.output, qty = l.left, line = l }
      cost = cost + l.left * l.unitCost
    elseif l.left > 0 then
      craft[#craft + 1] = { id = l.output, qty = l.left * l.yield, line = l }
    end
    if l.toPost > 0 then post[#post + 1] = { id = l.output, qty = l.toPost, line = l } end
  end
  for id, qty in pairs(char.mail) do mail[#mail + 1] = { id = id, qty = qty } end
  return {
    { key = "buy", label = "Buy", items = buy, note = cost > 0 and money(cost) or nil },
    { key = "collect", label = "Collect", items = mail },
    { key = "craft", label = "Craft", items = craft },
    { key = "post", label = "Post", items = post },
  }
end

---------------------------------------------------------------- mail

-- Read a mail before taking it, apply it only once it has really left the inbox.
local function readMail(i, kind)
  local _, itemName, _, _, _, _, _, _, _, _, count = GetInboxInvoiceInfo(i)
  local _, id, _, attached = GetInboxItem(i, 1)
  return { kind = kind, id = id, item = itemName or id and name(id), count = math.max(1, kind == "seller" and count or attached or 1) }
end

local function applyMail(m)
  if m.kind == "buyer" then
    local rest = m.id and (char.mail[m.id] or 0) - m.count
    if rest then char.mail[m.id] = rest > 0 and rest or nil end
    return
  end
  if not m.item then return end
  local s = db.sales[m.item] or { sold = 0, expired = 0 }
  db.sales[m.item] = s
  if m.kind == "seller" then s.sold = s.sold + m.count return end
  s.expired = s.expired + m.count
  for _, l in ipairs(C.Lines()) do if l.output == m.id then l.toPost, l.held = l.toPost + m.count, nil end end
end

function C.Collect()
  local i, kind = nextMail()
  if not i or not at.mail then collecting = nil refresh() return end
  local before, tries, mail = GetInboxNumItems(), 0, readMail(i, kind)
  collecting = true
  AutoLootMailItem(i)
  C_Timer.NewTicker(0.3, function(t)
    tries = tries + 1
    if GetInboxNumItems() < before then t:Cancel() applyMail(mail) C.Collect()
    elseif not at.mail then t:Cancel() collecting = nil refresh()
    elseif tries > 20 then
      t:Cancel()
      collecting = nil
      say("The mailbox stopped responding. Are your bags full?")
      refresh()
    end
  end)
end

-- Purchases the player collected by hand must not be waited for.
local function reconcileMail()
  if collecting or not next(char.mail) or time() - (char.boughtAt or 0) < 90 then return end
  local shown, total = GetInboxNumItems()
  if total and total > shown then return end
  for i = 1, shown do if GetInboxInvoiceInfo(i) == "buyer" then return end end
  wipe(char.mail)
end

---------------------------------------------------------------- events

local on = {}

function on.PLAYER_LOGIN()
  NextGoldDB, NextGoldCharDB = NextGoldDB or {}, NextGoldCharDB or {}
  db, char = NextGoldDB, NextGoldCharDB
  db.vendor, db.sales, db.never = db.vendor or {}, db.sales or {}, db.never or {}
  char.recipes, char.mail = char.recipes or {}, char.mail or {}
  if ns.UI then ns.UI.Create() end
end

local function opened(where, host) at[where] = true if ns.UI then ns.UI.Dock(host) end end
local function closed(where) at[where] = nil refresh() end

function on.MERCHANT_SHOW() scanMerchant() opened("merchant", MerchantFrame) end
function on.MERCHANT_UPDATE() if at.merchant then scanMerchant() refresh() end end
function on.MERCHANT_CLOSED() closed("merchant") end
function on.MAIL_SHOW() opened("mail", MailFrame) end
function on.MAIL_INBOX_UPDATE() if at.mail then reconcileMail() refresh() end end
function on.MAIL_CLOSED() closed("mail") end
function on.AUCTION_HOUSE_SHOW()
  live, purchase = nil, nil
  for _, l in ipairs(C.Lines()) do l.held = nil end
  opened("ah", AuctionHouseFrame)
end
function on.AUCTION_HOUSE_CLOSED() live, purchase = nil, nil closed("ah") end
function on.TRADE_SKILL_LIST_UPDATE() scanRecipes() opened("craft", ProfessionsFrame) end
function on.TRADE_SKILL_CLOSE() closed("craft") end
function on.PLAYER_MONEY() refresh() end
function on.UNIT_SPELLCAST_STOP(unit) if unit == "player" then refresh() end end
on.UNIT_SPELLCAST_INTERRUPTED = on.UNIT_SPELLCAST_STOP

function on.UNIT_SPELLCAST_SUCCEEDED(unit, _, spell)
  if unit ~= "player" then return end
  for _, l in ipairs(C.Lines()) do
    if l.recipe == spell and l.left > 0 then
      l.left, l.toPost = l.left - 1, l.toPost + l.yield
      return refresh()
    end
  end
end

-- What really entered or left the bags is what counts, not what we asked for.
function on.BAG_UPDATE_DELAYED()
  if watch then
    local change, line = bags(watch.id) - watch.count, watch.line
    if watch.mode == "vendor" and change > 0 then
      if line then line.left, line.toPost = math.max(0, line.left - change), line.toPost + change end
      watch.count = watch.count + change
    elseif watch.mode == "post" and change < 0 then
      line.toPost = math.max(0, line.toPost + change)
      watch.count, live = watch.count + change, nil
    end
  end
  refresh()
end

function on.COMMODITY_SEARCH_RESULTS_UPDATED(id)
  if not live or live.id ~= id then return end
  live.tiers = {}
  for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(id) do
    local r = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
    if r then live.tiers[#live.tiers + 1] = { price = r.unitPrice, qty = r.quantity - (r.numOwnerItems or 0) } end
  end
  live.lowest, live.ready = live.tiers[1] and live.tiers[1].price, true
  refresh()
end

function on.ITEM_SEARCH_RESULTS_UPDATED(key)
  if not live or live.id ~= key.itemID then return end
  live.lowest = nil
  for i = 1, C_AuctionHouse.GetNumItemSearchResults(key) do
    local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
    if r and r.buyoutAmount and (not live.lowest or r.buyoutAmount < live.lowest) then live.lowest = r.buyoutAmount end
  end
  live.ready = true
  refresh()
end

function on.COMMODITY_PRICE_UPDATED(_, total)
  if not purchase or purchase.confirmed then return end
  if total > purchase.limit then
    C_AuctionHouse.CancelCommoditiesPurchase()
    say("The price just went up, so I cancelled that purchase.")
    purchase, live = nil, nil
  else
    purchase.total = total
  end
  refresh()
end

local function purchaseFailed()
  if not purchase then return end
  purchase, live = nil, nil
  say("That purchase did not go through. Checking the price again.")
  refresh()
end
on.COMMODITY_PRICE_UNAVAILABLE, on.COMMODITY_PURCHASE_FAILED = purchaseFailed, purchaseFailed

function on.COMMODITY_PURCHASE_SUCCEEDED()
  if not purchase then return end
  char.mail[purchase.id] = (char.mail[purchase.id] or 0) + purchase.qty
  char.boughtAt = time()
  purchase, live = nil, nil
  refresh()
end

local frame = CreateFrame("Frame")
for event in pairs(on) do frame:RegisterEvent(event) end
frame:SetScript("OnEvent", function(_, event, ...)
  if db or event == "PLAYER_LOGIN" then on[event](...) end
end)
-- Lookups can be throttled or lost: try again while the Auction House is open.
C_Timer.NewTicker(1, function() if at.ah and not (live and live.ready) then refresh() end end)
