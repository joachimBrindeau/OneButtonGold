-- The materials still needed by an existing plan.
local _, ns = ...
local P = ns.Planner

local function craftInputs(l, unfinished) return l.kind == "craft" and (not unfinished or l.left > 0) and l.inputs or {} end

-- What the lines still need of each material, in the order they need it.
local function needs(lines)
  local need, order = {}, {}
  for _, l in ipairs(lines) do
    for _, i in ipairs(craftInputs(l, true)) do
      local n = need[i.id]
      if not n then
        n = { id = i.id, qty = 0, unit = i.unit, source = i.source, made = i.made }
        need[i.id], order[#order + 1] = n, n
      end
      n.qty = n.qty + i.qty * l.left
      -- A line that only uses what we own can plan to make it, while another buys: what is short is then bought.
      if n.made and not i.made then n.unit, n.source, n.made = i.unit, i.source, nil end
    end
  end
  return need, order
end
P.Needs = needs

-- How often to make each part follows from what still needs it, so it shrinks with the goods it is for.
function P.Parts(lines, have)
  for _ = 1, #lines do -- a part can need another part, and shared parts can make a chain longer than MAX_DEPTH
    local need, changed = needs(lines), false
    for _, l in ipairs(lines) do
      local n, before = need[l.output], l.left
      if l.part then P.Need(l, n and n.qty - have(l.output) or 0) end
      changed = changed or l.left ~= before
    end
    if not changed then return end -- another pass would find the same
  end
end

-- Materials still to get, with the most to pay for one, given what is in the bags, on its way by mail, or still to be made.
function P.Shortages(lines, have)
  local need, order = needs(lines)
  -- A product that earns more may pay more, as long as it keeps a gain. From the end: a part comes before what needs it.
  local out, by = {}, {}
  for index = #lines, 1, -1 do
    local l = lines[index]
    local n = l.part and need[l.output]
    if n then n.qty = n.qty - l.left * l.yield end
    -- Leftovers can lower the average paid, but the next run may need every input.
    local cost = 0
    for _, i in ipairs(craftInputs(l, true)) do cost = cost + i.qty * i.unit end
    local f = l.part and by[l.output] or l.price and P.Net(l.price) / math.max(l.unitCost, cost / l.yield) / P.SLIPPAGE or 0
    f = math.max(P.SLIPPAGE, math.min(P.MAX_SLIPPAGE, f))
    for _, i in ipairs(craftInputs(l, true)) do by[i.id] = math.min(by[i.id] or f, f) end
  end
  for _, n in ipairs(order) do
    n.qty, n.limit = n.qty - have(n.id), n.unit * by[n.id]
    if n.qty > 0 then out[#out + 1] = n end
  end
  return out
end

-- A material became too expensive or ran out: shrink the plan to what we can still make.
function P.Shrink(lines, id, available)
  for _, l in ipairs(lines) do
    for _, i in ipairs(craftInputs(l)) do
      if i.id == id then
        local left = math.min(l.left, math.floor(available / i.qty))
        P.Cut(l, left)
        available = available - left * i.qty
      end
    end
  end
end
