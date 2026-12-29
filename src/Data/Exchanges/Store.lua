-- Every known exchange: one action that takes balances and gives balances. A quest turn-in, the use of an item, a purchase.
-- A balance has a key, as in ns.Sources.Have: "c" and a currency, "i" and an item, "f" and a faction, "g" for copper.
-- An exchange: { id, takes, gives, by, place, limits }.
--   id: "q" and a quest, "u" and the item that is used, "v" and the item that is bought.
--   takes: alternatives, of which one is enough. Each is a list of { key, qty }. Nil when nobody tells what it takes.
--   gives: a list of { key, qty }. qty is nil when nobody tells how much.
--   by: { quest = ID }, { use = item } or { vendor = who, item = ID }. who: as ns.Vendors takes it.
--   place: where it is done, anything ns.Nearest takes. Nil for the use of an item.
--   limits: { once, daily, weekly, min, max, level, before, any }. min and max: { faction, value }. before: quests to do first.
local _, ns = ...
local X = {}
ns.Exchanges = X

local all, giving = {}, {} -- by ID, and by the key of what they give: a list each

function X.Clear() all, giving = {}, {} end

-- Adds an exchange. One with the same ID replaces the old one.
function X.Add(r)
  local old = all[r.id]
  for _, g in ipairs(old and old.gives or {}) do
    local list = giving[g.key]
    for i = #list, 1, -1 do if list[i] == old then table.remove(list, i) end end
  end
  all[r.id] = r
  for _, g in ipairs(r.gives or {}) do
    giving[g.key] = giving[g.key] or {}
    table.insert(giving[g.key], r)
  end
end

function X.Get(id) return all[id] end
-- The exchanges that give a balance, in the order they were added.
function X.Giving(key) return giving[key] or {} end
function X.OfQuest(quest) return all["q" .. quest] end
function X.OfUse(item) return all["u" .. item] end
function X.Each(fn) for _, r in pairs(all) do fn(r) end end
