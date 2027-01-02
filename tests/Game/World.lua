-- Resets the common state of the simulated game.
local G, map, clock, bags = ...

return function()
  securecallfunction = function(fn, ...) return fn(...) end -- the game shows an error and goes on. Here it must fail the test
  CallErrorHandler = function(why) error(why, 0) end -- the same
  CopyTable = function(source, shallow)
    local copy = {}
    for key, value in pairs(source) do copy[key] = type(value) == "table" and not shallow and CopyTable(value) or value end
    return copy
  end
  tCompare = function(a, b) -- one level deep, as the game does by default: it does not look inside two tables
    for k, v in pairs(a) do if v ~= b[k] and not (type(v) == "table" and type(b[k]) == "table") then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
  end
  G.bank = {}
  G.bag, G.bound, G.gold, G.clock, G.tickers, G.said = {}, {}, 1000000, 1000, {}, {}
  G.searches, G.posted, G.started, G.confirmed, G.cancelled = {}, {}, 0, 0, 0
  G.owned, G.asked, G.partial = {}, 0, false -- our auctions: { item, quantity, sold = true }, requests for them, true while the list is incomplete
  G.stack = 200 -- how many fit in one slot
  G.quote = nil -- what the last purchase asked for: { id, quantity }
  G.throttled, G.loading, G.locked, G.available = false, false, {}, nil -- available: most units one post may take
  G.cached = { commodity = 0, item = 0 } -- posts waiting for Blizzard's own confirmation
  G.asks = false -- true: Blizzard asks to confirm a post
  G.unknownPost = nil -- item ID whose bag location has no commodity status yet
  G.pending, G.icon = nil, nil G.inbox, G.hidden, G.looted = {}, 0, nil -- hidden: mails the server holds back until there is room
  G.bind, G.age, G.days, G.sells = 0, 0, 6, 25 -- of every item. bind = nil: not loaded yet. sells: what vendors pay
  G.slow = false -- true: vendor goods arrive later, by G.add
  G.market = { [1] = { { 100, 5000 } }, [3] = { { 1000, 50 } } } -- item -> { price, quantity }, cheapest first
  -- For an item instead of a commodity: price or false for a bid only, quantity, true when it is our own.
  G.levels = {} -- item levels of gear, false while they load
  G.items = {} -- item -> true when it is not a commodity
  G.scan = { ["1"] = 100, ["3"] = 1000 } -- what the last scan found
  G.goods = { { id = 2, price = 50, stock = -1 } } -- the merchant: also stack, extended, forbidden (shown in red), refused (the error when buying)
  G.services = {} -- the trainer: { name, cost, skill, kind, level, ability }
  G.spell = nil -- the ID of the spell being cast
  G.profession, G.casting, G.cooldown, G.viewing = nil, nil, nil, nil -- viewing: "linked", "guild" or "npc"
  G.professions = {} -- names of the professions this character has, false for an empty slot
  G.learned, G.yield, G.slot = { [77] = true }, 1, nil -- slot: one more reagent slot in every recipe
  OneButtonGoldDB, OneButtonGoldCharDB = nil, { scanned = 900, scan = G.scannedAll(900) }
  GetSpellBaseCooldown = function() return 0 end
  TSM_API, C_PlayerInteractionManager = nil, nil

  print = function(t) G.said[#G.said + 1] = t end
  time = function(t) return t and 0 or G.clock end
  date = os.date
  C_DateAndTime = { GetCurrentCalendarTime = function()
    local d = os.date("*t", G.clock)
    return { year = d.year, month = d.month, monthDay = d.day, hour = d.hour, minute = d.min }
  end }
  wipe = function(t) for k in pairs(t) do t[k] = nil end end
  tContains = function(t, wanted) for _, v in ipairs(t) do if v == wanted then return true end end return false end
  GetValueOrCallFunction = function(t, key)
    local value = t and t[key]
    if type(value) == "function" then return value() end
    return value
  end
  Accumulate = function(t)
    local n = 0
    for _, v in pairs(t) do n = n + v end
    return n
  end
  CountTable = function(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
  end
  tFilter = function(t, predicate, isArray)
    assert(isArray, "without it the game keeps the old keys")
    local out = {}
    for _, v in ipairs(t) do if predicate(v) then out[#out + 1] = v end end
    return out
  end
  tAppendAll = function(t, added) for _, v in ipairs(added) do t[#t + 1] = v end end
  GetOrCreateTableEntry = function(t, key, default)
    local new = t[key] == nil
    if new then t[key] = default == nil and {} or default end
    return t[key], new
  end
  GetKeysArray = function(t) local out = {} for k in pairs(t) do out[#out + 1] = k end return out end
  GetMoney = function() return G.gold end
  GetLocale = function() return "enUS" end
  GetMoneyString = function(c) return c .. "c" end
  UnitName = function() return "Trader Bob" end
  UnitCastingInfo = function() return G.casting, nil, nil, nil, nil, nil, nil, nil, G.spell end
  G.trainer = 2 C_Trainer = { GetTrainerType = function() return G.trainer end }
  UnitLevel = function() return 60 end
  GetNumTrainerServices = function() return #G.services end SetTrainerServiceTypeFilter = function(kind, on) G.filters = G.filters or {} G.filters[kind] = on end
  GetTrainerServiceInfo = function(i) local s = G.services[i] return s.name, s.kind or "available", 1, s.level or 1 end
  BuyTrainerService = function(i)
    local s = G.services[i] assert((s.kind or "available") == "available", "not for us") G.gold, s.kind = G.gold - s.cost, "used"
    if s.cap then G.cap = s.cap G.fire("SKILL_LINES_CHANGED") return G.fire("TRAINER_UPDATE") end
    G.learned[s.recipe] = true G.fire("NEW_RECIPE_LEARNED", s.recipe) G.fire("TRAINER_UPDATE")
  end
  GetTrainerServiceStepIndex = function() for i, s in ipairs(G.services) do if s.cap then return i end end end
  GetTrainerServiceCost = function(i) return G.services[i].cost end GetTrainerServiceSkillReq = function(i) return "Tailoring", G.services[i].skill, true end
  GetTrainerServiceNumAbilityReq = function(i) return G.services[i].ability and 1 or 0 end GetTrainerServiceAbilityReq = function(i) return G.services[i].ability, false end
  map()
  clock()
  Enum = { SpellBookSpellBank = { Player = 0 }, AddOnProfilerMetric = { SessionAverageTime = 0, RecentAverageTime = 1, PeakTime = 4,
    CountTimeOver50Ms = 8, CountTimeOver100Ms = 9, CountTimeOver500Ms = 10 }, BankType = { Character = 0 }, TrainerType = { General = 0, Tradeskills = 2 }, TradeskillRelativeDifficulty = { Optimal = 0, Medium = 1, Easy = 2, Trivial = 3 }, ItemClass = { Container = 1, Recipe = 9 }, ItemContainerSubclass = { Bag = 0 }, AuctionStatus = { Active = 0, Sold = 1 }, CraftingReagentType = { Basic = 1 }, RecipeRequirementType = { SpellFocus = 0, Totem = 1 }, ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 }, AuctionHouseSortOrder = { Price = 0, Buyout = 4 } }
  bags()
end
