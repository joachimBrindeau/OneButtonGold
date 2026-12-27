-- Locates the nearest place to do each task.
local _, ns = ...

-- What a unit is, as in the lists of QuestieDB: "Creature" or "GameObject", and its ID.
local function whois(unit)
  local guid = UnitGUID(unit)
  if not guid or issecretvalue(guid) then return end
  local kind, _, _, _, _, id = strsplit("-", guid)
  return kind .. (id or "")
end

-- True when the game's interact key would now pick one of those who serve at this place, whichever is closest.
function ns.InReach(near)
  local who = near and whois("softinteract")
  return who and near.folk[who] or false
end

-- Where we stand, as a place. Nil inside a dungeon. map is missing when the game has none.
function ns.Here()
  local x, y, _, continent = UnitPosition("player")
  local map = x and C_Map.GetBestMapForUnit("player")
  local on = map and C_Map.GetPlayerMapPosition(map, "player")
  return x and { map = on and map, x = on and on.x, y = on and on.y, continent = continent, at = { x = x, y = y } } or nil
end
-- Yards between two places, in a straight line. Endless between continents.
function ns.Far(a, b)
  return a.continent == b.continent and ((a.at.x - b.at.x) ^ 2 + (a.at.y - b.at.y) ^ 2) ^ 0.5 or math.huge
end
ns.SAME = 20 -- yards within which two places are the same

-- Remembers where a vendor or a service is, by name: the player just opened its window.
function ns.Learn(name)
  local here, who = ns.Here(), whois("npc")
  if not (name and here and here.map) then return end
  local spots, spot = ns.char.spots[name] or {}, nil
  for _, s in ipairs(spots) do if ns.Far(s, here) <= ns.SAME then spot = s end end
  if not spot then
    spot, here.name, here.folk = here, name, {}
    table.insert(spots, spot)
  end
  if who then spot.folk[who] = true end -- several can serve side by side
  ns.char.spots[name] = spots
end

-- The nearest vendor of an item, "Mailbox", "Auctioneer", "Banker", or a place to craft at by its name, on this continent. Nil when unknown.
-- From QuestieDB and from where the player has been. from: another such place to start at, instead of where we stand.
function ns.Nearest(id, from)
  from = from or ns.Here()
  local best, least = nil, math.huge
  local function look(spots, more)
    for _, v in ipairs(from and spots or {}) do
      local far = ns.Far(from, v) + more
      if far < least then best, least = v, far end
    end
  end
  look(ns.Vendors(id), 0)
  local seen = ns.db.vendor[id]
  look(ns.char.spots[seen and seen.who or id], ns.SAME) -- the same place in QuestieDB comes first: it knows all who serve there
  return best
end

-- Takes the item with the nearest vendor out of a list of { id }. Those with no known place come last, in their order.
function ns.TakeNearest(list, from)
  local best, least = 1, math.huge
  for i, item in ipairs(list) do
    local near = ns.Nearest(item.id, from)
    local far = near and ns.Far(from or ns.Here(), near) or math.huge
    if far < least then best, least = i, far end
  end
  return table.remove(list, best)
end
