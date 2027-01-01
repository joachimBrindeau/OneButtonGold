-- What the character holds of a currency, an item, a standing or gold, and how each is called.
local _, ns = ...
local S = ns.Sources

-- The kind and ID of a balance key.
function S.CostOf(key) return key:sub(1, 1), tonumber(key:sub(2)) end
-- What the game tells of a currency or a faction. Nil for other kinds, and for one it does not know.
local function factsOf(kind, id)
  if kind == "c" then return C_CurrencyInfo.GetCurrencyInfo(id) end
  if kind == "f" then return C_Reputation.GetFactionDataByID(id) end
end
-- What we hold: "c" and a currency, "i" and an item in the bags, "f" and a faction, or "g" for copper.
function S.Have(key)
  local kind, id = S.CostOf(key)
  if key == "g" then return GetMoney() end
  if kind == "i" then return ns.Bags(id) end
  local facts = factsOf(kind, id)
  return facts and facts[kind == "f" and "currentStanding" or "quantity"]
end

function S.BalanceName(key)
  if key == "g" then return "gold" end
  local kind, id = S.CostOf(key)
  if kind == "i" then return ns.Name(id) end
  local facts = factsOf(kind, id)
  return facts and facts.name or (kind == "c" and "currency " or "faction ") .. id
end

-- The gold in a list of costs, 0 when it asks none and nil when nobody tells how much, and a list of the other costs.
function S.SplitCosts(costs)
  local gold, other = 0, {}
  for _, c in ipairs(costs or {}) do
    if c.key == "g" then gold = gold and c.qty and gold + c.qty else other[#other + 1] = c end
  end
  return gold, other
end
-- The list of costs saved as { [key] = qty }, always in the same order.
function S.CostList(saved)
  local out = {}
  for key, qty in pairs(saved) do out[#out + 1] = { key = key, qty = qty } end
  table.sort(out, function(a, b) return a.key < b.key end)
  return out
end
-- What a list asks of each key. Nil when it is missing, or one of its amounts is unknown.
local function totals(costs)
  local out = costs and {}
  for _, c in ipairs(costs or {}) do
    if not c.qty then return end
    out[c.key] = (out[c.key] or 0) + c.qty
  end
  return out
end
-- True when two lists ask the same, in any order. What is unknown is never the same: a purchase relies on this.
function S.SameCosts(a, b)
  a, b = totals(a), totals(b)
  return a ~= nil and b ~= nil and tCompare(a, b)
end

-- What a way costs, gold and all. have: also what we have of it.
function S.CostText(price, costs, have)
  local out = { (price > 0 or not costs) and ns.Money(price) or nil }
  for _, c in ipairs(costs or {}) do
    local name = S.BalanceName(c.key)
    local held = have and S.Have(c.key)
    out[#out + 1] = (held and ("%d of "):format(held) or "") .. (c.qty or "Unknown") .. " " .. name
  end
  return table.concat(out, ", ")
end
