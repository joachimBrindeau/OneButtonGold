-- Replays the planner against recorded prices.
local P, dir, print = ...

if dir then
  local prices, vendor, recipes, known = {}, {}, {}, {}
  for l in io.lines(dir .. "/history.tsv") do
    local id, now, listed, rest = l:match("^(%d+)\t(%d+)\t(%d+)\t(.+)$")
    local lows = {} for v in rest:gmatch("%d+") do lows[#lows + 1] = tonumber(v) end
    local lo, med = P.History(lows)
    prices[tonumber(id)] = { now = tonumber(now), low = lo, median = med, days = #lows, listed = tonumber(listed) }
  end
  for l in io.lines(dir .. "/ctx.tsv") do
    local f = {} for x in (l .. "\t"):gmatch("(.-)\t") do f[#f + 1] = x end
    if f[1] == "V" then vendor[tonumber(f[2])] = tonumber(f[3])
    elseif f[1] == "D" and f[4] ~= "0" then
      local inputs = {} for id, q in f[7]:gmatch("(%d+):(%d+)") do inputs[#inputs + 1] = { tonumber(id), tonumber(q) } end
      if #inputs > 0 then recipes[f[2]] = { key = "r" .. f[2], kind = "craft", output = tonumber(f[4]), yield = math.max(1, math.floor(tonumber(f[5]))), inputs = inputs, stock = tonumber(f[6]) > 60 and 1 or nil } end
    elseif f[1] == "R" then known[f[4]] = true end
  end
  for _, set in ipairs({ "known", "every" }) do
    local opps = {}
    for id, r in pairs(recipes) do if set == "every" or known[id] then opps[#opps + 1] = r end end
    for _, budget in ipairs({ 20000, 500000, 5000000 }) do
      local p = P.Plan(opps, { most = function() return math.huge end, errand = function() end, seconds = function() return 0 end, skip = {}, price = function(id) return prices[id] end, vendor = function(id) return vendor[id] end,
        have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end }, budget)
      assert(#p.lines > 0 and p.spend <= budget, "a plan within budget")
      for _, l in ipairs(p.lines) do
        local r = recipes[l.key:sub(2)]
        assert(not r.stock or l.runs <= 1, "a cooldown recipe is planned once")
        local worst = 0
        for _, i in ipairs(l.inputs) do worst = worst + i.qty * i.unit * P.SLIPPAGE end
        assert(l.price * 0.95 * l.yield > worst, "profitable even at the price limit")
      end
      if set == "every" and budget == 500000 then for _, l in ipairs(p.lines) do
        print(("   item %d x%d, cost %.2fg, planned %.2fg, usual %.2fg, %d days, %d listed"):format(l.output, l.runs * l.yield, l.unitCost / 10000, l.price / 10000, l.usual / 10000, l.days, prices[l.output].listed))
      end end
      print(("%s recipes (%d), budget %dg: %d products, spend %.2fg, expected +%.2fg"):format(set, #opps, budget / 10000, #p.lines, p.spend / 10000, p.profit / 10000))
    end
  end
end
