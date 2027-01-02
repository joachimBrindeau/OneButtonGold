-- Records the history of the character's work.
local _, ns = ...

-- Adds what really happened to the log. kind: planned, bought, failed, crafted, posted, sold, expired, cancelled,
-- changed, held, skipped (for lack of a tool), targetless (for lack of an item to enchant), learned, vendored, delivered or looted.
-- e: { id or name, qty, copper (negative: spent), unit (price for one), profit, gain, why }.
-- The same thing again, on the same day, adds to its entry, which moves to the end.
local LOG_DAYS = 14
ns.logged = 0 -- goes up when the log must be drawn again
function ns.Day(at) return date("%Y%m%d", at) end
function ns.Log(kind, e)
  local log = ns.char.log
  ns.logged = ns.logged + 1
  e.kind, e.at = kind, e.at or time()
  for i, old in ipairs(log) do
    if (e.qty or e.why) and old.kind == kind and old.id == e.id and old.name == e.name and old.unit == e.unit
      and old.why == e.why and ns.Day(old.at) == ns.Day(e.at) then
      for _, k in ipairs({ "qty", "copper", "profit" }) do e[k] = old[k] and old[k] + (e[k] or 0) or e[k] end
      table.remove(log, i) -- the only one
    end
  end
  log[#log + 1] = e
end
-- Since the start, by product: how many sold, how many came back unsold, and the real profit.
-- gap: how much more its sales earned than planned, nil when unknown.
function ns.Total(id, sold, unsold, profit, gap)
  local totals = ns.char.totals
  local t = totals[id] or { sold = 0, unsold = 0, profit = 0 }
  totals[id] = { sold = t.sold + sold, unsold = t.unsold + unsold, profit = t.profit + (profit or 0),
    gap = gap and (t.gap or 0) + gap or t.gap }
end
-- What all products earned together.
function ns.TotalProfit()
  local sum = 0
  for _, t in pairs(ns.char.totals) do sum = sum + t.profit end
  return sum
end
-- Forgets what came to nothing, as goods sold to a vendor and bought back: its entries of this kind, and its total.
function ns.Unlog(kind, id)
  local log, t = ns.char.log, ns.char.totals[id]
  for i = #log, 1, -1 do if log[i].kind == kind and log[i].id == id and log[i].qty == 0 then table.remove(log, i) end end
  if t and t.sold == 0 and t.unsold == 0 and math.abs(t.profit) < 1 then ns.char.totals[id] = nil end
  ns.logged = ns.logged + 1
end

ns.On("PLAYER_LOGIN", function()
  local all = ns.char.log
  ns.char.log = {}
  for _, e in ipairs(all) do if ns.Recent(e.at, LOG_DAYS * ns.DAY) then ns.Log(e.kind, e) end end
end)
