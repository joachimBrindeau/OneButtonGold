-- The materials still needed by an existing plan.
local _, ns = ...
local P = ns.Planner

-- Reads each key once, for one value, nil when unknown. Also returns the answers, false for an unknown one.
-- Apart from cached() in Plan/Core.lua, which keeps several: with that one P.Earn took 3% more work.
function P.Memo(read)
  local known = {}
  return function(key)
    local value = known[key]
    if value == nil then value = read(key) or false known[key] = value end
    return value or nil
  end, known
end
-- What a list has of each key. Nil and the key when one of its amounts is unknown.
function P.Totals(list)
  local out = {}
  for _, c in ipairs(list) do
    if not c.qty then return nil, c.key end
    out[c.key] = (out[c.key] or 0) + c.qty
  end
  return out
end
-- The item of a balance, nil for another kind.
P.ItemOf = P.Memo(function(key) return tonumber(key:match("^i(%d+)$")) end)
-- The balance that an item is.
function P.ItemKey(id) return "i" .. id end
-- The balance that the standing with a faction is.
function P.StandingKey(faction) return "f" .. faction end
function P.Balances(id, qty) return { { key = P.ItemKey(id), qty = qty } } end
-- What one run of a craft or resale makes, and how many. Nil for an enchant, which makes no goods:
-- its line has no output, and is only worth the skill it gives.
function P.Product(o) return o.gives and P.ItemOf(o.gives[1].key) end
function P.Yield(o) return o.gives and o.gives[1].qty or 1 end

-- What a line still uses up: the materials of a craft that is not finished, for one craft each.
function P.Inputs(l) return l.recipe and l.left > 0 and l.inputs or {} end
-- True for goods that a vendor sells for gold, to sell as they are: nothing makes them, and no balance pays for them.
function P.FromVendor(o) return not o.recipe and not o.exchange end
-- True while such goods must still be bought.
function P.Resells(l) return P.FromVendor(l) and l.left > 0 end

-- What the lines still need of each material, in the order they need it, after any direct payments.
function P.Needs(lines, direct)
  local need, order = {}, {}
  for _, i in ipairs(direct or {}) do
    local n = { id = i.id, qty = i.qty }
    need[i.id], order[#order + 1] = n, n
  end
  for _, l in ipairs(lines) do
    for _, i in ipairs(P.Inputs(l)) do
      local n = need[i.id]
      if not n then
        n = { id = i.id, qty = 0, unit = i.unit, source = i.source, made = i.made }
        need[i.id], order[#order + 1] = n, n
      end
      n.qty = n.qty + i.qty * l.left
      -- A line that only uses what we own can plan to make it, while another buys: what is short is then bought.
      if not n.unit or n.made and not i.made then n.unit, n.source, n.made = i.unit, i.source, i.made end
    end
  end
  return need, order
end

-- How often to make each part follows from what still needs it, so it shrinks with the goods it is for.
function P.Parts(lines, have, direct)
  for _ = 1, #lines do -- a part can need another part, and shared parts can make a chain longer than MAX_DEPTH
    local need, changed = P.Needs(lines, direct), false
    for _, l in ipairs(lines) do
      local n, before = need[l.output], l.left
      if l.part then
        local qty = n and n.qty or 0
        P.Need(l, qty > 0 and qty - have(l.output) or 0)
      end
      changed = changed or l.left ~= before
    end
    if not changed then return end -- another pass would find the same
  end
end

-- Materials still to get, with the most a craft can pay for one. With direct payments, have also receives the reagent's
-- planned unit cost (nil for an item used only as payment). A direct payment has no craft limit of its own.
function P.Shortages(lines, have, direct)
  local need, order = P.Needs(lines, direct)
  -- A product that earns more may pay more, as long as it keeps a gain. From the end: a part comes before what needs it.
  local out, by = {}, {}
  for index = #lines, 1, -1 do
    local l = lines[index]
    local n = l.part and need[l.output]
    if n then n.qty = n.qty - l.left * l.yield end
    -- Leftovers can lower the average paid, but the next run may need every input.
    local cost = 0
    for _, i in ipairs(P.Inputs(l)) do cost = cost + i.qty * i.unit end
    local f = l.part and by[l.output] or l.price and P.Net(l.price) / math.max(l.unitCost, cost / l.yield) / P.SLIPPAGE or 0
    f = math.max(P.SLIPPAGE, math.min(P.MAX_SLIPPAGE, f))
    for _, i in ipairs(P.Inputs(l)) do by[i.id] = math.min(by[i.id] or f, f) end
  end
  for _, n in ipairs(order) do
    local owned = direct and have(n.id, n.unit) or have(n.id)
    n.qty, n.limit = n.qty - owned, n.unit and n.unit * by[n.id]
    if n.qty > 0 then out[#out + 1] = n end
  end
  return out
end

-- A material became too expensive or ran out: shrink the plan to what we can still make.
-- available already counts what we own and can still buy of the material, not what the plan makes.
function P.Shrink(lines, id, available, have)
  local caps, changed = { [id] = available }, { [id] = true }
  while next(changed) do
    local left = {}
    for item in pairs(changed) do left[item] = caps[item] or have(item) end
    changed = {}
    for _, l in ipairs(lines) do
      if l.part and left[l.output] then left[l.output] = left[l.output] + l.left * l.yield end
    end
    for _, l in ipairs(lines) do
      local runs = l.left
      for _, i in ipairs(P.Inputs(l)) do
        if left[i.id] then runs = math.min(runs, math.max(0, math.floor(left[i.id] / i.qty))) end
      end
      for _, i in ipairs(P.Inputs(l)) do
        if left[i.id] then left[i.id] = left[i.id] - runs * i.qty end
      end
      if runs < l.left then
        P.Cut(l, runs)
        if l.part then changed[l.output] = true end
      end
    end
  end
  P.Parts(lines, have)
end
