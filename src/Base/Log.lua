-- Records the history of the character's work.
local _, ns = ...

-- Adds what really happened to the log. kind: planned, bought, failed, crafted, posted, sold, expired, cancelled,
-- changed, held, skipped, learned or vendored. e: { id or name, qty, copper (negative: spent), unit (price for one), profit, gain, why }.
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

ns.On("PLAYER_LOGIN", function()
  local all, oldest = ns.char.log, time() - LOG_DAYS * 24 * 3600
  ns.char.log = {}
  for _, e in ipairs(all) do if e.at >= oldest then ns.Log(e.kind, e) end end
end)
