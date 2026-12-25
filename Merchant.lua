-- Buys from the merchant in front of us what the plan needs.
local _, ns = ...
local M = {}
ns.Merchant = M

-- What really entered the bags is what counts, not what we asked for.
local function buy(slot, id, want, line)
  local net = 0 -- goods that left the bags must come back before new ones count as bought
  ns.Watch(id, function(change)
    net = net + change
    if net <= 0 then return end
    if line then line.left, line.toPost = math.max(0, line.left - net), line.toPost + net end
    net = 0
  end)
  BuyMerchantItem(slot, want)
end

function M.Step()
  local slippage = ns.Planner.SLIPPAGE
  local best
  local short = {}
  for _, s in ipairs(ns.Planner.Shortages(ns.Lines(), ns.Incoming)) do short[s.id] = s end
  ns.Sources.EachMerchantItem(function(slot, id, unit, stock)
    if best then return end
    local want, limit, line = 0, 0, nil
    if short[id] then want, limit = short[id].qty, short[id].unit * slippage end
    for _, l in ipairs(ns.Lines()) do
      if l.kind == "vendor" and l.output == id and l.left > 0 then
        want, limit, line = l.left, l.inputs[1].unit * slippage, l
      end
    end
    if stock then want = math.min(want, stock) end
    want = math.min(want, math.max(1, GetMerchantItemMaxStack(slot) or 1), math.floor(GetMoney() / unit))
    if want > 0 and unit <= limit then
      best = { phase = "buy", text = ("Buy %d %s, %s"):format(want, ns.Name(id), ns.Money(want * unit)),
        run = function() buy(slot, id, want, line) end }
    end
  end)
  return best
end

ns.On("MERCHANT_SHOW", function() ns.Opened("merchant", MerchantFrame) end)
ns.On("MERCHANT_UPDATE", function() if ns.at.merchant then ns.Refresh() end end)
ns.On("MERCHANT_CLOSED", function() ns.Closed("merchant") end)
