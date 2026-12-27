-- The one fake game: every Blizzard and Auctionator call the addon uses, against a small simulated world.
-- G.new() starts a fresh world. G.start() also loads the addon, in the order of NextGold.toc, and logs in.
local G = {}
local unpack = unpack or table.unpack
local function none() end

function G.eq(a, b, what) if a ~= b then error(("%s: expected %s, got %s"):format(what, tostring(b), tostring(a)), 2) end end
function G.has(s, part) if not s:find(part, 1, true) then error(("expected %q in %q"):format(part, s), 2) end end

---------------------------------------------------------------- the addon's files

-- Another version of the addon can be tested by naming its folder:
--   mkdir /tmp/old && git archive 717229a | tar x -C /tmp/old && NEXTGOLD_DIR=/tmp/old lua tests/run.lua
local DIR = os.getenv("NEXTGOLD_DIR") or "."

function G.files()
  local files = {}
  for l in io.lines(DIR .. "/NextGold.toc") do
    local file = l:match("^([^#].*%.lua)%s*$")
    if file then files[#files + 1] = file end
  end
  assert(#files > 0, "NextGold.toc lists no Lua files")
  return files
end

-- Loads into ns the files of NextGold.toc, in order, that wanted(file) accepts.
function G.load(ns, wanted)
  local found
  for _, f in ipairs(G.files()) do
    if wanted(f) then found = true assert(loadfile(DIR .. "/" .. f))("NextGold", ns) end
  end
  assert(found, "nothing to load from NextGold.toc")
  return ns
end
function G.window(f) return f:find("^src/UI/") ~= nil end
function G.only(name) return function(f) return f == name end end

---------------------------------------------------------------- frames

-- Only these methods exist: a misspelled one fails the test.
local M = {}
G.Widget = M
for _, m in ipairs({ "SetResizable", "SetDontSavePosition", "SetHeight", "Init", "SetFrameStrata", "SetClampedToScreen",
  "SetWidth", "SetPushedAtlas", "SetNormalAtlas", "SetHighlightAtlas", "SetTexture",
  "SetJustifyH", "SetWordWrap", "SetHighlightTexture", "RegisterForClicks", "SetNormalTexture", "SetHighlightFontObject", "SetAtlas", "SetMotionScriptsWhileDisabled" }) do M[m] = none end
function G.frame() return setmetatable({ shown = true, scripts = {}, events = {} }, { __index = M }) end
function M:RegisterEvent(e) self.events[e] = true end
GameFontNormal, GameFontHighlight, GameFontDisable = "normal", "highlight", "disable"
function M:SetNormalFontObject(font) self.font = assert(font, "no such font") end
function M:SetScript(e, f) self.scripts[e] = f end
function M:Show() if not self.shown then self.shown = true if self.scripts.OnShow then self.scripts.OnShow(self) end end end
function M:Hide() if self.shown then self.shown = false if self.scripts.OnHide then self.scripts.OnHide(self) end end end
function M:SetAttribute(k, v) assert(not G.combat, "protected in combat") self.attributes = self.attributes or {} self.attributes[k] = v end
function M:GetAttribute(k) return self.attributes and self.attributes[k] end
function M:SetAllPoints(f) self.over = f end
function M:ClearAllPoints() self.over, self.restored, self.points = nil, nil, {} end
function M:GetNumPoints() return self.restored and 1 or 0 end
function M:HookScript(e, f) local old = self.scripts[e] self.scripts[e] = function(...) if old then old(...) end f(...) end end
function M:GetRight() return self.right or 500 end
function M:GetWidth() return self.w or 380 end
function M:SetPoint(point) self.point = point self.points = self.points or {} self.points[point] = true assert(not self.restored, "SetPoint would result in anchor family connection") end
function M:SetShown(s) if s then self:Show() else self:Hide() end end
function M:IsShown() return self.shown end
function M:SetSize(w, h) self.w, self.h = w, h end
function M:GetSize() return self.w, self.h end
function M:SetOnResizeStoppedCallback(f) self.resized = f end
function M:SetText(t) self.text = t end
function M:SetTitle(t) self.title = t end
function M:GetScript(name) return self.scripts[name] end
function M:SetHitRectInsets(left) self.inset = left end
function M:EnableMouse(e) self.mouse = e end
function M:SetEnabled(e) self.enabled = e end
function M:SetAlpha(a) self.alpha = a end
function M:CreateFontString() return G.frame() end
M.CreateTexture = M.CreateFontString
function M:SetAtlas(name) self.atlas = name end
function M:GetFontString() -- a button has no label before its first text. The game centers it
  if self.text and not self.label then self.label = G.frame() self.label:SetPoint("CENTER") end
  return self.label
end
function M:SetDataProvider(p) -- rows are recycled, so each one is filled twice
  self.rows = p
  if not NextGoldLogFrame or NextGoldLogFrame.list ~= self then G.rows = p end
  for _, d in ipairs(p) do local r = G.frame() G.fillRow(r, d) G.fillRow(r, d) d.row = r end
end

local function frames()
  G.rows, G.menu, G.made = {}, {}, {}
  CreateFrame = function(_, name)
    local f = G.frame()
    f.Inset, f.TopTileStreaks = G.frame(), G.frame()
    G.made[#G.made + 1] = f
    if name then _G[name] = f end
    f.restored = name == "NextGoldFrame" and G.restored -- put back by the game after a /reload
    return f
  end
  NextGoldFrame, NextGoldCastButton, NextGoldLogFrame = nil, nil, nil
  HONOR_TODAY, HONOR_YESTERDAY, ITEMS = "Today", "Yesterday", "Items"
  FormatShortDate = function(day, month) return month .. "/" .. day end
  GameTime_GetFormattedTime = function(h, m) return ("%02d:%02d"):format(h, m) end
  G.combat, G.keys = false, {} -- keys: what the player's own key does while a spell is offered
  InCombatLockdown = function() return G.combat end
  GetBindingKey = function() return G.key end
  ADDONS, G.options = "AddOns", nil
  Settings = { KEYBINDINGS_CATEGORY_ID = 7, OpenToCategory = function(id, part) G.options = { id, part } end }
  GetBindingText = function(k) return "<" .. k .. ">" end
  G.key, G.sounds, G.flashes, SOUNDKIT = "F", 0, 0, { READY_CHECK = 1, IG_CHARACTER_INFO_OPEN = 2, IG_CHARACTER_INFO_CLOSE = 3 }
  PlaySound = function(id) assert(id, "no sound") if id == 1 then G.sounds = G.sounds + 1 end end
  FlashClientIcon = function() G.flashes = G.flashes + 1 end
  ClearOverrideBindings = function() assert(not G.combat, "protected in combat") G.keys = {} end
  SetOverrideBinding = function(_, _, key, action) assert(not G.combat, "protected in combat") G.keys[key] = action end
  G.reach = nil -- the GUID of who the interact key would pick
  UnitGUID = function(unit) if unit == "npc" then return G.npc end assert(unit == "softinteract") return G.reach end
  issecretvalue = function(v) return v == "secret" end
  strsplit = function(_, s) local out = {} for part in s:gmatch("[^-]+") do out[#out + 1] = part end return unpack(out) end
  SetOverrideBindingClick = function(_, _, key, button) assert(not G.combat, "protected in combat") G.keys[key] = button end
  UIParent, MerchantFrame, MailFrame, ProfessionsFrame = G.frame(), G.frame(), G.frame(), G.frame()
  UIParent.right = 2000
  G.search, G.list, G.held, G.charges = nil, nil, nil, nil
  ProfessionsFrame.CraftingPage = { RecipeList = { SearchBox = { SetText = function(_, s) G.search = s end, GetText = function() return G.search end } } }
  UISpecialFrames, SlashCmdList, tinsert = {}, {}, table.insert
  ButtonFrameTemplate_HidePortrait, ButtonFrameTemplate_HideButtonBar, GameTooltip_Hide = none, none, none
  GameTooltip_AddBlankLineToTooltip = function(t) t:AddLine(" ") end
  GameTooltip_AddInstructionLine = function(t, l) t:AddLine(l) end
  GameTooltip_AddDisabledLine, GameTooltip_AddNormalLine, GameTooltip_AddErrorLine = GameTooltip_AddInstructionLine, GameTooltip_AddInstructionLine, GameTooltip_AddInstructionLine
  CreateDataProvider = function(t) return t end
  ScrollBoxConstants = { RetainScrollPosition = true }
  ScrollUtil = { InitScrollBoxListWithScrollBar = none }
  CreateScrollBoxListLinearView = function() return { SetElementExtent = none, SetElementInitializer = function(_, _, f) G.fillRow = f end } end
  ColorManager = { GetColorDataForItemQuality = function(q) return { color = { WrapTextInColorCode = function(_, t) return q == 3 and "<blue>" .. t or t end } } end }
  IsModifiedClick = function() return G.shift end
  HandleModifiedItemClick = function(link) G.linked = link return true end
  G.shift, G.linked = nil, nil
  SecondsToTime = function(s) return s < 90 and "" or s .. "s" end -- as the real one, when asked for one unit without seconds
  NORMAL_FONT_COLOR = { WrapTextInColorCode = function(_, t) return t end }
  GRAY_FONT_COLOR, GREEN_FONT_COLOR = NORMAL_FONT_COLOR, NORMAL_FONT_COLOR
  RED_FONT_COLOR = { WrapTextInColorCode = function(_, t) return "<red>" .. t .. "</red>" end }
  GameTooltip = { lines = {}, SetText = function(t, l) t.lines = { l } end, SetOwner = function(t, owner) t.owner = owner end, IsOwned = function(t, owner) return t.owner == owner end, SetItemByID = none, Show = none,
    AddLine = function(t, l) t.lines[#t.lines + 1] = l end, AddDoubleLine = function(t, l, value) t.lines[#t.lines + 1] = l .. " " .. tostring(value) end }
  CANCEL, StaticPopupDialogs, G.popup = "Cancel", {}, nil
  MoneyInputFrame_GetCopper = function(f) return f.copper end
  MoneyInputFrame_SetCopper = function(f, c) f.copper = c end
  MoneyInputFrame_ResetMoney = function(f) f.copper = 0 end
  StaticPopup_Show = function(which)
    local info, d = StaticPopupDialogs[which], { MoneyInputFrame = { copper = 0 } }
    function d:Hide() info.OnHide(d) G.popup = nil end
    d.info, G.popup = info, d
    info.OnShow(d)
  end
  StaticPopup_ShowGenericConfirmation = function(_, yes) G.confirm = yes end
  G.confirm = nil
  MenuUtil = { CreateContextMenu = function(_, f) f(nil, { CreateTitle = none, CreateButton = function(_, t, g) G.menu[t] = g end }) end }
end

---------------------------------------------------------------- the world

-- Auctionator's scan. It tells how far it is, then that it is done, then that the prices are stored.
function G.progress(part, kind) local e = (kind or "summary_") .. "progress" G.listeners[e]:ReceiveEvent(e, part) end
function G.finish(kind) local e = (kind or "summary_") .. "complete" G.listeners[e]:ReceiveEvent(e, {}) G.scanned() end
function G.scanner(old)
  local scan = { runs = 0, IsAutoscanReady = function() return old end }
  function scan:InitiateScan() self.runs = self.runs + 1 G.listeners.summary_start:ReceiveEvent("summary_start") G.progress(0.1) end
  Auctionator.State.IncrementalScanFrameRef = scan
  return scan
end

-- The player answers the popup: an amount, or nil to keep what it proposes. enter: with the key, not the button.
function G.invest(copper, enter)
  local d = assert(G.popup, "no popup")
  if copper then d.MoneyInputFrame.copper = copper end
  if enter then d.info.EditBoxOnEnterPressed({ GetParent = function() return { GetParent = function() return d end } end })
  elseif not d.info.OnAccept(d) then d:Hide() end
end

function G.fire(e, ...)
  for _, f in ipairs(G.made) do if f.events[e] then f.scripts.OnEvent(f, e, ...) end end
end
function G.add(id, n) G.bag[id] = (G.bag[id] or 0) + n G.fire("BAG_UPDATE_DELAYED") end
-- The Auction House answers the lookup of this item.
function G.results(id)
  if G.items[id] then G.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = id }) else G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", id) end
end
-- One turn of the mailbox timers.
function G.tick()
  local due = {}
  for _, t in ipairs(G.tickers) do if not t.dead and t.every < 1 then due[#due + 1] = t end end
  for _, t in ipairs(due) do t.f(t) end
  return #due
end
-- One second passes: the Auction House looks again.
function G.second()
  local due = {} -- not the timers these start: those wait their own second
  for _, t in ipairs(G.tickers) do if not t.dead and (t.every == 0 or t.every >= 1) then due[#due + 1] = t end end
  for _, t in ipairs(due) do t.f(t) end
end
-- The plan looks again whether its items are loaded.
function G.retry()
  local due = {}
  for _, t in ipairs(G.tickers) do if not t.dead and t.every == 0.25 then due[#due + 1] = t end end
  for _, t in ipairs(due) do t.f(t) end
end
-- The next frame begins.
function G.frameEnds()
  local due = {}
  for _, t in ipairs(G.tickers) do if not t.dead and t.every == 0 then due[#due + 1] = t end end
  for _, t in ipairs(due) do t.f(t) end
end
-- The player opens the profession once and closes it.
function G.learn(prof)
  G.profession = prof or "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE") G.frameEnds()
  G.profession = nil G.fire("TRADE_SKILL_CLOSE")
end
-- The server answers after the click: hand over every mail the addon takes.
function G.deliver()
  while G.looted do
    local m = table.remove(G.inbox, G.looted)
    G.looted = nil
    if m.kind ~= "seller" then G.add(m.id, m.n) end
    G.tick()
  end
end

local function world()
  G.bank = {}
  G.bag, G.bound, G.gold, G.clock, G.tickers, G.said = {}, {}, 1000000, 1000, {}, {}
  G.searches, G.posted, G.started, G.confirmed, G.cancelled = {}, {}, 0, 0, 0
  G.owned, G.asked, G.partial = {}, 0, false -- our auctions: { item, quantity, sold = true }, requests for them, true while the list is incomplete
  G.stack = 200 -- how many fit in one slot
  G.quote = nil -- what the last purchase asked for: { id, quantity }
  G.throttled, G.loading, G.locked, G.available = false, false, {}, nil -- available: most units one post may take
  G.cached = { commodity = 0, item = 0 } -- posts waiting for Blizzard's own confirmation
  G.asks = false -- true: Blizzard asks to confirm a post
  G.pending, G.icon = nil, nil G.inbox, G.hidden, G.looted = {}, 0, nil -- hidden: mails the server holds back until there is room
  G.bind, G.age, G.days, G.sells = 0, 0, 6, 25 -- of every item. bind = nil: not loaded yet. sells: what vendors pay
  G.slow = false -- true: vendor goods arrive later, by G.add
  G.market = { [1] = { { 100, 5000 } }, [3] = { { 1000, 50 } } } -- item -> { price, quantity }, cheapest first
  -- For an item instead of a commodity: price or false for a bid only, quantity, true when it is our own.
  G.items = {} -- item -> true when it is not a commodity
  G.scan = { ["1"] = 100, ["3"] = 1000 } -- Auctionator's prices
  G.goods = { { id = 2, price = 50, stock = -1 } } -- the merchant: also stack, extended, forbidden (shown in red), refused (the error when buying)
  G.spell = nil -- the ID of the spell being cast
  G.profession, G.casting, G.cooldown, G.viewing = nil, nil, nil, nil -- viewing: "linked", "guild" or "npc"
  G.professions = {} -- names of the professions this character has, false for an empty slot
  G.learned, G.yield, G.slot = { [77] = true }, 1, nil -- slot: one more reagent slot in every recipe
  NextGoldDB, NextGoldCharDB, GetSpellBaseCooldown = { scans = { PvP = 900 } }, nil, nil

  print = function(t) G.said[#G.said + 1] = t end
  time = function() return G.clock end
  date = os.date
  wipe = function(t) for k in pairs(t) do t[k] = nil end end
  GetMoney = function() return G.gold end
  GetMoneyString = function(c) return c .. "c" end
  UnitName = function() return "Trader Bob" end
  UnitCastingInfo = function() return G.casting, nil, nil, nil, nil, nil, nil, nil, G.spell end
  -- The map: one world unit per map point, and QuestieDB only when G.npcs is set before login.
  loadstring, setfenv = loadstring or load, setfenv or function() end
  G.pin, G.place, GetLibQuestieDB = nil, { 0, 0, 0, 1 }, nil
  G.side = "Horde" -- of the NPC we talk to, nil when neutral
  UnitExists = function() return true end
  UnitFactionGroup = function(unit) if unit == "npc" then return G.side end return "Horde" end
  UnitPosition = function() return unpack(G.place, 1, 4) end
  CreateVector2D = function(x, y) return { x = x, y = y } end
  UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { map = map, x = x, y = y } end }
  G.map, G.npc = nil, nil -- the map we are on: without one, no place is learned
  C_Map = { GetBestMapForUnit = function() return G.map end, GetPlayerMapPosition = function() return { x = G.place[1] / 100, y = G.place[2] / 100 } end, GetWorldPosFromMapPos = function(map, at) return map < 100 and 1 or 2, { x = at.x * 100, y = at.y * 100 } end,
    CanSetUserWaypointOnMap = function(map) return map ~= 13 end, SetUserWaypoint = function(p) G.pin = p end,
    ClearUserWaypoint = function() G.pin = nil end, GetUserWaypoint = function() return G.pin and { uiMapID = G.pin.map, position = { x = G.pin.x, y = G.pin.y } } end }
  QuestieLoader = nil
  C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on) G.tracked = on end }
  G.lag, G.spent = 0, 0 -- lag: the ms that pass each time the addon looks at the clock
  debugprofilestop = function() G.spent = G.spent + G.lag return G.spent end
  C_Timer = { NewTicker = function(every, f)
    local t = { f = f, every = every }
    t.Cancel = function() t.dead = true end
    G.tickers[#G.tickers + 1] = t
    return t
  end, After = function(delay, f) G.tickers[#G.tickers + 1] = { every = delay, f = function(t) t.dead = true f() end } end }
  C_Item = { GetItemNameByID = function(id) return "Item" .. id end, GetItemCount = function(id, bank) id = tonumber(id) or tonumber(id:match("%d+$")) return (G.bag[id] or 0) + (bank and G.bank[id] or 0) end,
    GetItemIconByID = function() return 1 end, GetItemQualityByID = function(id) return id == 3 and 3 or 1 end, RequestLoadItemDataByID = none,
    GetItemInfo = function() return unpack({ [1] = "x", [2] = "link", [11] = G.sells, [14] = G.bind }, 1, 14) end }
  Enum = { ItemClass = { Recipe = 9 }, AuctionStatus = { Active = 0, Sold = 1 }, CraftingReagentType = { Basic = 1 }, RecipeRequirementType = { SpellFocus = 0, Totem = 1 }, ItemCommodityStatus = { Item = 1, Commodity = 2 }, AuctionHouseSortOrder = { Price = 0, Buyout = 4 } }
  NUM_TOTAL_EQUIPPED_BAG_SLOTS = 0
  NUM_BAG_SLOTS, G.slots = 4, 1000 -- empty slots in the backpack. The other bags take herbs only
  C_Item.GetItemMaxStackSizeByID = function() return G.stack end
  G.family, G.cast = {}, 0 C_Item.GetItemFamily = function(id) return G.family[id] or 0 end
  bit = bit or { band = function(a, b)
    local both, place = 0, 1
    while a > 0 and b > 0 do
      if a % 2 == 1 and b % 2 == 1 then both = both + place end
      a, b, place = math.floor(a / 2), math.floor(b / 2), place * 2
    end
    return both
  end }
  C_Container = { GetContainerNumFreeSlots = function(b) return b == 0 and G.slots or 9, b == 0 and 0 or 32 end, GetContainerNumSlots = function() return 30 end, -- item N lies in slot N
    GetContainerItemInfo = function(_, s) if (G.bag[s] or 0) > 0 then return { itemID = s, isBound = G.bound[s], isLocked = G.locked[s] } end end }
  ItemLocation = { CreateFromBagAndSlot = function(_, _, s) return { id = s } end }
end

local function auctionator()
  AUCTIONATOR_SAVEDVARS = { TimeOfLastBrowseScan = 900 }
  local function events(kind) return { ScanStart = kind .. "start", ScanProgress = kind .. "progress", ScanComplete = kind .. "complete" } end
  local bus = { Register = function(_, listener, names) for _, n in ipairs(names) do G.listeners[n] = listener end end }
  G.listeners = {}
  Auctionator = { State = { CurrentRealm = "PvP" }, EventBus = bus, IncrementalScan = { Events = events("summary_") }, FullScan = { Events = events("full_") }, API = { v1 = { RegisterForDBUpdate = function(_, f) G.scanned = f end, GetAuctionPriceByItemID = function(_, id) return G.scan[tostring(id)] end,
    GetAuctionAgeByItemID = function() return G.age end, GetVendorPriceByItemID = none,
    MultiSearchAdvanced = function(who, terms) G.shopped = terms end } },
    Database = { GetPriceHistory = function(_, k)
      local h = {}
      for i = 1, G.days do h[i] = { minSeen = G.scan[k], available = 5000 } end
      return h
    end } }
end

-- Recipe 77 makes Item3 from two Item1 and one Item2. Recipe 78 is not learned.
local function professions()
  local spells = { [2259] = "Alchemy", [2018] = "Blacksmithing", [7411] = "Enchanting", [4036] = "Engineering", [2108] = "Leatherworking",
    [3908] = "Tailoring", [2550] = "Cooking", [3273] = "First Aid", [2575] = "Mining", [2656] = "Smelting", [2366] = "Herbalism" }
  C_Spell = { GetSpellName = function(id) return spells[id] end, GetSpellInfo = function() return { castTime = G.cast } end }
  GetProfessions = function()
    local t = {}
    for i, p in ipairs(G.professions) do t[i] = p and i or nil end
    return unpack(t, 1, #G.professions)
  end
  GetProfessionInfo = function(i) return G.professions[assert(i, "no profession")], 1, 300, 300, 0, 0, 100 + i end
  C_SpellBook = { IsSpellKnown = function(id) return G.learned[id] or false end }
  C_TooltipInfo = { GetItemByID = function() return { lines = { { leftText = "Recipe" }, { leftText = G.requires } } } end }
  G.needs = {} -- what recipe 77 requires: { name, type }, met when the tool is in the bags, or the place is G.near
  C_TradeSkillUI = { GetRecipeRequirements = function(id)
      local out = {}
      for i, n in ipairs(id == 77 and G.needs or {}) do out[i] = { name = n[1], type = n[2], met = n[2] == 1 and C_Item.GetItemCount(n[1]) > 0 or n[1] == G.near } end
      return out
    end, IsTradeSkillReady = function() return G.profession ~= nil end,
    IsTradeSkillLinked = function() return G.viewing == "linked" end, IsTradeSkillGuild = function() return G.viewing == "guild" end,
    IsNPCCrafting = function() return G.viewing == "npc" end,
    GetBaseProfessionInfo = function() return { professionName = G.profession } end, GetAllRecipeIDs = function() return G.list or { 77, 78 } end,
    GetRecipeInfo = function(id) return { learned = G.learned[id], name = "Recipe" .. id } end, GetRecipeCooldown = function() return G.cooldown, true, G.charges or 0, 1 end,
    GetRecipeSchematic = function() return { outputItemID = 3, quantityMin = G.yield, quantityMax = G.yield + 4, reagentSlotSchematics = {
      { reagentType = 1, quantityRequired = 2, reagents = { { itemID = 1 } } }, { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 2 } } }, G.slot } } end,
    CraftRecipe = function(id, n)
      for _ = 1, n do
        G.bag[1], G.bag[2] = G.bag[1] - 2, G.bag[2] - 1
        G.add(3, G.yield)
        G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id)
      end
    end }
end

local function merchant()
  GetMerchantNumItems = function() return #G.goods end
  GetMerchantItemID = function(i) return G.goods[i].id end
  GetMerchantItemMaxStack = function() return 20 end
  C_MerchantFrame = { GetItemInfo = function(i) -- the price is for a whole stack
    local g = G.goods[i]
    return { price = g.price * (g.stack or 1), stackCount = g.stack or 1, numAvailable = g.stock,
      hasExtendedCost = g.extended, isPurchasable = not g.forbidden }
  end }
  ERR_INV_FULL, ERR_BAG_FULL, ERR_NOT_ENOUGH_MONEY, ERR_ITEM_MAX_COUNT = "Inventory is full.", "Bag full", "Not enough money", "Too many"
  ERR_PURCHASE_LEVEL_TOO_LOW = "You must reach level %d to purchase that item."
  BuyMerchantItem = function(i, n)
    local g = G.goods[i]
    if g.refused then return G.fire("UI_ERROR_MESSAGE", 1, g.refused) end
    G.gold = G.gold - n * g.price
    if g.stock > 0 then g.stock = g.stock - n end
    if not G.slow then G.add(g.id, n) end
  end
end

local function auctionHouse()
  hooksecurefunc = function(t, name, hook)
    local original = t[name]
    t[name] = function(...) local result = original(...) hook(...) return result end
  end
  AuctionHouseFrame = G.frame()
  local function cache(how) -- must be given exactly what was posted
    return { CachePendingPost = function(_, l, duration, n, a, b)
      local p, unit = G.posted[#G.posted], a
      if how == "item" then assert(a == nil, "no bid") unit = b end
      assert(p.how == how and p[1] == l.id and p[2] == n and p[3] == unit and duration == 2, "not the post that was asked")
      G.cached[how] = G.cached[how] + 1
    end }
  end
  AuctionHouseFrame.CommoditiesSellFrame, AuctionHouseFrame.ItemSellFrame = cache("commodity"), cache("item")
  local function post(how, l, duration, n, unit)
    assert(duration == 2, "posted for 24 hours")
    G.posted[#G.posted + 1] = { l.id, n, unit, how = how }
    if G.asks then return true end
    G.add(l.id, -n)
  end
  C_AuctionHouse = { IsThrottledMessageSystemReady = function() return not G.throttled end, MakeItemKey = function(id) return { itemID = id } end,
    GetItemKeyFromItem = function(l) return { itemID = l.id } end, GetItemKeyInfo = function(k) return not G.loading and { isEquipment = G.items[k.itemID] or k.itemID == G.thrown, isCommodity = not G.items[k.itemID] } or nil end,
    SendSearchQuery = function(k, sorts) assert(not G.items[k.itemID], "gear needs the other search") assert(sorts[1].sortOrder == 0, "sold in bulk: by unit price") G.searches[#G.searches + 1] = k.itemID end,
    SendSellSearchQuery = function(k, sorts) assert(G.items[k.itemID], "only for gear") assert(sorts[1].sortOrder == 4, "sold one by one: by buyout") G.searches[#G.searches + 1] = k.itemID end,
    HasSearchResults = function() return true end, HasFullCommoditySearchResults = function() return not G.empty end, HasFullItemSearchResults = function() return not G.empty end,
    GetCommoditySearchResultsQuantity = function() return G.empty and 0 or 1 end, GetItemSearchResultsQuantity = function() return G.empty and 0 or 1 end,
    GetNumCommoditySearchResults = function(id) return #G.market[id] end,
    GetCommoditySearchResultInfo = function(id, i) -- the third number is how many are our own
      local m = G.market[id][i]
      -- the fourth is how many sellers, us included. Without it nothing is known about them
      return { unitPrice = m[1], quantity = m[2], numOwnerItems = m[3], totalNumberOfOwners = m[4] or 0, containsOwnerItem = m[4] and (m[3] or 0) > 0 }
    end,
    GetNumItemSearchResults = function(k) return #G.market[k.itemID] end,
    GetItemSearchResultInfo = function(k, i)
      local m = G.market[k.itemID][i]
      return { buyoutAmount = m[1] or nil, quantity = m[2], containsOwnerItem = m[3] }
    end,
    QueryOwnedAuctions = function() G.asked = G.asked + 1 end, GetNumOwnedAuctions = function() return #G.owned end,
    HasFullOwnedAuctionResults = function() return not G.partial end,
    GetOwnedAuctionInfo = function(i) local o = G.owned[i] return { itemKey = { itemID = o[1] }, quantity = o[2], status = o.sold and 1 or 0,
      auctionID = o.auction or i, buyoutAmount = o.total, bidAmount = o.bid, timeLeftSeconds = o.wait } end,
    PlaceBid = none, GetAuctionInfoByID = function(auction) if auction ~= 404 then return { itemKey = { itemID = 8 } } end end,
    StartCommoditiesPurchase = function(id, n) G.quote = { id, n } G.started = G.started + 1 end,
    GetQuoteDurationRemaining = function() return G.held or 30 end,
    CancelCommoditiesPurchase = function() G.cancelled = G.cancelled + 1 end,
    ConfirmCommoditiesPurchase = function(id, n)
      assert(G.quote[1] == id and G.quote[2] == n, "only what was quoted can be confirmed")
      G.confirmed = G.confirmed + 1 G.inbox[#G.inbox + 1] = { kind = "buyer", id = id, n = n }
    end,
    GetAvailablePostCount = function(l) return math.min(G.bag[l.id], G.available or math.huge) end, GetItemCommodityStatus = function(l) return G.items[l.id] and 1 or 2 end,
    PostCommodity = function(l, duration, n, unit) return post("commodity", l, duration, n, unit) end,
    CalculateCommodityDeposit = function(_, _, n) return n end, CalculateItemDeposit = function(_, _, n) return n end,
    PostItem = function(l, duration, n, bid, unit) assert(bid == nil, "no bid, only a buyout") return post("item", l, duration, n, unit) end }
end

-- Mails: { kind = "buyer"|"seller"|"expired"|"cancelled"|"letter", id, n, cod, cash, empty, stacks, invoice, other }. stacks: attachments that share n
-- other: { item, count } in one more attachment
-- invoice: the count on the invoice, when some attachments were already taken. nocount: the invoice has none. bid: paid for all of them. deposit: comes back with a sale
local function mailbox()
  AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_REMOVED_MAIL_SUBJECT = "Auction expired: %s", "Auction cancelled: %s"
  C_Mail = { IsCommandPending = function() return G.pending or false end }
  HasNewMail = function() return G.icon ~= false end -- the mail icon of the minimap
  GetInboxNumItems = function() return #G.inbox, #G.inbox + G.hidden end
  GetInboxInvoiceInfo = function(i)
    local m = G.inbox[i]
    if m.kind == "buyer" or m.kind == "seller" then return m.kind, "Item" .. m.id, nil, m.bid or 0, 0, m.deposit or 0, 0, nil, nil, nil, not m.nocount and (m.invoice or m.n) or nil end
  end
  GetInboxHeaderInfo = function(i)
    local m = G.inbox[i]
    local subject = m.kind == "expired" and AUCTION_EXPIRED_MAIL_SUBJECT or m.kind == "cancelled" and AUCTION_REMOVED_MAIL_SUBJECT or "%s"
    return nil, nil, "AH", subject:format("x"), m.kind == "seller" and not m.empty and (m.cash or 5) or 0, m.cod or 0, 1,
      m.kind ~= "seller" and not m.empty and 1 or nil
  end
  ATTACHMENTS_MAX_RECEIVE = 16
  GetInboxItem = function(i, slot)
    local m = G.inbox[i]
    if m.kind ~= "seller" and slot <= (m.stacks or 1) then return "Item" .. m.id, m.id, nil, m.n / (m.stacks or 1) end
    if m.other and slot == (m.stacks or 1) + 1 then return "Item" .. m.other[1], m.other[1], nil, m.other[2] end
  end
  AutoLootMailItem = function(i) G.looted = i end
end

function G.new()
  world() frames() auctionator() professions() merchant() auctionHouse() mailbox()
  return G
end

-- Without the window, unless asked: a refresh would then ask for the next step by itself.
function G.start(window) G.new() return G.login(window) end

-- Loads the addon and logs in. A second call is a /reload: only the saved variables remain.
function G.login(window)
  frames() auctionHouse() G.tickers = {}
  local ns = G.load({}, function(f) return window or not G.window(f) end)
  G.fire("MERCHANT_SHOW") -- must be harmless before login
  G.fire("PLAYER_LOGIN")
  ns.Core.Lines = ns.Lines -- for the tests
  ns.Planner.MAX_SLIPPAGE = ns.Planner.SLIPPAGE -- a fixed limit of 10%, except where the tests set the real one
  ns.Planner.MAX_LISTED = ns.Planner.LISTED -- the same for how much of a product is made
  G.ns = ns
  return ns.Core
end

return G
