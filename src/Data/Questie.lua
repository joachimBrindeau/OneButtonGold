-- Adapts the Questie database for Next Gold.
local _, ns = ...

local quests, zones -- the library, and its tables from area to map. False when it is missing or has changed
local places = {} -- item, or the name of a service -> list of map and world positions

-- QuestieDB keeps these tables as text. They hold data only, so they run without access to anything.
local function decode(text)
  return setfenv(assert(loadstring(text)), {})()
end

local function library()
  if quests ~= nil or not GetLibQuestieDB then return quests end
  quests = GetLibQuestieDB(6, "NextGold") or false
  if quests and not pcall(function()
    local z = quests.Support.Get("ZoneDB").private
    zones = { decode(z.areaIdToUiMapIdOverride), decode(z.areaIdToUiMapId) }
  end) then quests = false end
  return quests
end

-- Questie's own lists for its map icons. Nil until Questie has started, or without it.
local function service(name)
  local folk = QuestieLoader and QuestieLoader:ImportModule("Townsfolk")
  if name ~= "Mailbox" then return folk and folk.townsfolk and folk.townsfolk[name] end
  return folk and folk.factionSpecificTownsfolk and folk.factionSpecificTownsfolk[UnitFactionGroup("player")].Mailbox
end

-- Runs a part each frame, up to each coroutine.yield, which may give the seconds to wait. done(ok, why): why it failed.
local began -- when the part of this frame did
function ns.Sliced(run, done)
  local work = coroutine.create(run)
  local function part()
    began = debugprofilestop()
    local ok, why = coroutine.resume(work)
    if ok and coroutine.status(work) ~= "dead" then return C_Timer.After(tonumber(why) or 0, part) end
    done(ok, why)
  end
  part()
end
-- For long work: goes on in the next frame once it took 5 ms of this one, so that the game never freezes.
function ns.Pause() if coroutine.running() and debugprofilestop() - began > 5 then coroutine.yield() end end

-- Everything with this name, in the language of the game. list: "Item" or "Object". Nil without any, or while QuestieDB still sorts its names.
local named = {} -- by list: "busy" or "ready"
local function idsByName(list, name)
  if not library() or not quests[list].BuildNameIndexAsync then return end
  if not named[list] then
    named[list] = "busy"
    ns.Sliced(quests[list].BuildNameIndexAsync, function(ok)
      named[list], quests = "ready", ok and quests -- false: it has changed
      ns.Refresh()
    end)
  end
  if named[list] == "ready" then return quests and quests[list].IdsByName(name) end
  ns.Sources.loading = true
end

local function spotsOf(id)
  local ids, isObject = service(id), id == "Mailbox"
  if type(id) == "number" then ids = quests.Item.vendors(id) or {} end
  if not ids and not isObject then ids, isObject = idsByName("Object", id), true end -- a place to craft at, like an anvil
  if not ids then return end
  local out, folk, side = {}, {}, UnitFactionGroup("player") == "Horde" and "H" or "A"
  local from = isObject and quests.Object or quests.Npc
  for _, who in ipairs(ids) do
    local friend = not isObject and from.friendlyToFaction(who) or ""
    -- An auctioneer who serves both sides has the neutral Auction House, see Auction.lua.
    if isObject or friend == side or id ~= "Auctioneer" and friend:find(side) then
      folk[(isObject and "GameObject" or "Creature") .. who] = true
      for area, spots in pairs(from.spawns(who) or {}) do
        local map = zones[1][area] or zones[2][area]
        for _, spot in ipairs(map and map > 0 and spots or {}) do
          local x, y = spot[1] / 100, spot[2] / 100
          local continent, at
          if x >= 0 then continent, at = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y)) end -- below 0: inside a dungeon
          if at then out[#out + 1] = { name = from.name(who), map = map, x = x, y = y, continent = continent, at = at, folk = folk } end
        end
      end
    end
  end
  return out
end

-- All friendly vendors of an item, or places of a service, that stand on a map.
function ns.Vendors(id)
  if not library() then return {} end
  if not places[id] then
    local ok, found = pcall(spotsOf, id)
    -- Cache failures, but not a successful lookup with no result yet: Questie may still be starting.
    if not ok or found then places[id] = ok and found or {} end
  end
  return places[id] or {}
end

-- Gives each recipe its items, those that teach it. By name, as in "Pattern: Barbaric Bracers", because QuestieDB
-- does not know the spell. Some each frame, and saved with the recipe. Returns true while it is busy.
local searching
function ns.FindRecipeItems(recipes)
  if searching then return true end
  local wanted = {}
  for spell, r in pairs(recipes) do
    local name = not r.items and C_Spell.GetSpellName(spell)
    if name then wanted[name] = { recipe = r, items = {} } end
  end
  if not next(wanted) or not library() then return end
  searching = true
  ns.Sliced(function()
    local item = quests.Item.GetRaw
    for i, id in ipairs(quests.Item.GetAllIds()) do
      local match = wanted[(item(id, "name") or ""):match(": (.+)$")]
      if match and item(id, "class") == Enum.ItemClass.Recipe then table.insert(match.items, id) end
      if i % 250 == 0 then coroutine.yield() end
    end
    for _, match in pairs(wanted) do match.recipe.items = match.items end
  end, function(ok) searching, quests = false, ok and quests end)
  return searching
end

-- The item with this name that a friendly vendor sells.
function ns.VendorItem(name)
  for _, id in ipairs(idsByName("Item", name) or {}) do if #ns.Vendors(id) > 0 then return id end end
end
