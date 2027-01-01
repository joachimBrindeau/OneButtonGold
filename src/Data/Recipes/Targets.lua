-- Finds the item an enchant can go on without harm.
local _, ns = ...
local S = ns.Sources

S.NO_TARGET = "You have no bound item for it without another enchant"

local function enchantOf(link)
  local id = link:match("item:%d+:(%d+)")
  return id ~= "0" and id or nil
end

local fresh -- what we cast last, when the link of the item did not tell its enchant at once: { guid, recipe, had }
-- Notes the enchant of a recipe as ours, once the link shows another one than before the cast.
local function learn(guid, now)
  if not (fresh and fresh.guid == guid and now ~= fresh.had) then return end
  ns.char.enchanted[guid] = ns.char.enchanted[guid] or {}
  ns.char.enchanted[guid][fresh.recipe], fresh = now, nil
end
-- Where an item is, when it may get an enchant: with the character, bound already, and without an enchant that is not ours.
-- Then whether it has ours. The third result is true while the game still loads the item.
local function usable(guid)
  local loc = C_Item.GetItemLocation(guid)
  if not loc or not ns.Carried(loc) or not C_Item.IsBound(loc) then return end
  local link = C_Item.GetItemLink(loc)
  if not link then return nil, nil, true end
  local has = enchantOf(link)
  learn(guid, has)
  if not has then return loc, false end
  for _, ours in pairs(ns.char.enchanted[guid] or {}) do if ours == has then return loc, true end end
end

-- The first item that fits a recipe, one without any enchant before one with ours: { guid, where it is }.
-- Without one, the third result is true when an item still loads.
local function first(guids)
  local ours, at, loading
  for _, guid in ipairs(guids) do
    local loc, has, loads = usable(guid)
    if loc and not has then return guid, loc end
    if loc and not ours then ours, at = guid, loc end
    loading = loading or loads
  end
  return ours, at, loading
end

-- The item a recipe can go on now: { guid, where it is }. Without one, the third result is true when the game may still tell.
-- It may list the items only while the profession is open. While it lists none, r.target counts: its own answer from when the
-- profession was open, and only after usable() looked at that item again.
function S.Target(r)
  local guids = C_TradeSkillUI.GetEnchantItems(r.recipe, {}) or {}
  local guid, loc, loading = first(guids[1] and guids or { r.target })
  r.target = guid or r.target
  if guids[1] then return guid, loc, loading end
  return guid, loc, loading or S.OpenProfession() == r.prof
end

local since = {} -- when the game first told of no item for a recipe, while it may still do so
-- True when no item will do. Not before the game had time to tell.
function S.Targetless(r)
  local guid, _, unknown = S.Target(r)
  if guid or not unknown then since[r.recipe] = nil return not guid end
  since[r.recipe] = since[r.recipe] or time()
  return not ns.Recent(since[r.recipe])
end
ns.On("TRADE_SKILL_CLOSE", function() since = {} end)

-- A recipe was cast on this item, so the next one may replace its enchant. had: its link before.
function S.Enchanted(guid, recipe, had)
  if (ns.char.enchanted[guid] or {})[recipe] then return end
  local mine = { guid = guid, recipe = recipe, had = enchantOf(had) }
  fresh = mine
  usable(guid)
  C_Timer.After(1, function()
    usable(guid)
    if fresh == mine then fresh = nil end
  end)
end
