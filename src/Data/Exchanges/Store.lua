-- Every known exchange: one action that takes balances and gives balances. A quest turn-in, the use of an item, a purchase.
-- A balance has a key, as in ns.Sources.Have: "c" and a currency, "i" and an item, "f" and a faction, "g" for copper.
-- An exchange: { id, takes, gives, by, place, limits }.
--   id: "q" and a quest, "u" and the item that is used, "v" and the item that is bought.
--   takes: alternatives, of which one is enough. Each is a list of { key, qty }. Nil when nobody tells what it takes.
--   gives: a list of { key, qty }. qty is nil when nobody tells how much.
--   by: { quest = ID }, { use = item } or { vendor = who, item = ID }. who: as ns.Vendors takes it.
--   place: where it is done, anything ns.Nearest takes. Nil for the use of an item.
--   limits: { once, daily, weekly, min, max, level, skill, prof, event, before, any }. min and max: { faction, value }.
--   skill: of the profession with the skill line prof. event: the one it needs. before: quests to do first.
local _, ns = ...
local X = {}
ns.Exchanges = X

local all, giving, taking = {}, {}, {} -- by ID, and by the key of what they give or take: a list each

function X.Clear() all, giving, taking = {}, {}, {} end

-- Lists an exchange under each balance it gives or takes, once. put: false to take it off those lists.
local function file(r, put)
  local function under(by, key)
    local list = GetOrCreateTableEntry(by, key)
    for i = #list, 1, -1 do if list[i] == r then table.remove(list, i) end end
    if put then list[#list + 1] = r end
  end
  for _, g in ipairs(r.gives or {}) do under(giving, g.key) end
  for _, alt in ipairs(r.takes or {}) do
    for _, t in ipairs(alt) do under(taking, t.key) end
  end
end

-- Adds an exchange. One with the same ID replaces the old one.
function X.Add(r)
  if all[r.id] then file(all[r.id], false) end
  all[r.id] = r
  file(r, true)
end

function X.Get(id) return all[id] end
-- The exchanges that give a balance, in the order they were added.
function X.Giving(key) return giving[key] or {} end
-- Those that take it, in any of their alternatives.
function X.Taking(key) return taking[key] or {} end
function X.OfQuest(quest) return all["q" .. quest] end
function X.Each(fn) for _, r in pairs(all) do fn(r) end end
