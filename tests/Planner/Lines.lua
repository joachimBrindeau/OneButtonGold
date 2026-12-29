-- Exercises what happens to a line of the plan, and that no other file changes one.
local G, P = ...
local eq = G.eq

local goods = { key = "v4", kind = "vendor", output = 4, yield = 1 }
local craft = { key = "r3", kind = "craft", output = 3, yield = 2 }
local sale = { price = 100, usual = 120, days = 9, share = 0.5 }

local l = P.NewLine(goods, {}, 0, sale) P.Grow(l, 10, { cost = 500, spend = 500, profit = 200 })
eq(l.part, nil, "a product") eq(l.unitCost, 50, "what one costs") P.Grow(l, 10, { cost = 700, spend = 700, profit = 100 }) eq(l.unitCost, 60, "on average")
P.Bought(l, 5, 40) eq(l.left, 15, "less to buy") eq(l.toPost, 5, "more to sell") eq(l.unitCost, 60, "never cheaper than planned") P.Bought(l, 1, 70) eq(l.unitCost, 70, "but dearer")
P.Hold(l, 3) P.Posted(l, 4) eq(l.toPost, 2, "posted") eq(l.held, 3, "still on hold") P.Returned(l, 3, 0) eq(l.toPost, 5, "came back") eq(l.held, nil, "looked at again")
local before = l.left P.Returned(l, 3, 2) eq(l.left, before - 2, "those the plan did not count on replace purchases") P.Posted(l, 3)
P.Recheck(l, 1) eq(l.toPost, 1, "sold by hand") P.Posted(l, 9) eq(l.toPost, 0, "never below nothing")
do -- one line makes a material, another buys it: what is short is bought, whichever comes first
  local function line(made) return { kind = "craft", left = 1, inputs = { { id = 6, qty = 2, unit = made and 10 or 30, source = "ah", made = made } } } end
  for _, lines in ipairs({ { line(true), line() }, { line(), line(true) } }) do
    local need = P.Needs(lines)[6] eq(need.qty, 4, "for both") eq(need.made, nil, "bought") eq(need.unit, 30, "at what buying costs")
  end
  eq(P.Needs({ line(true), line(true) })[6].made, true, "made for both: not bought")
end
P.Retire(l, 2) eq(l.left + l.spend + l.profit + l.share, 0, "nothing left to do or gain") eq(l.toPost, 2, "its goods stay")
local new = P.NewLine(craft, {}, 30, sale) P.Grow(new, 2, { cost = 60, spend = 60, profit = 9 }) P.Inherit(new, l) eq(new.toPost, 2, "taken over") eq(new.unitCost, 70, "at what they cost")
eq(P.Made(new, 10), false, "one more to make") eq(new.toPost, 4, "two from each craft") P.Bought(new, 1, 10) eq(new.left, 1, "bought ones do not count as crafts") eq(P.Made(new, 10), true, "the last one")
local part = P.NewLine(craft, {}, 30) P.Grow(part, 3) eq(part.part, true, "a part") P.Need(part, 3) eq(part.left, 2, "whole crafts") P.Need(part, 99) eq(part.left, 3, "never more than planned")
local begun = P.NewLine(craft, {}, 30, sale) P.Grow(begun, 3, { cost = 90, spend = 90, profit = 9 }) P.Returned(begun, 2, 2) eq(begun.left, 3, "goods that come back replace no crafts: their materials may be paid")
eq(P.Made(part, 30), false, "one of three") eq(part.runs, 2, "counted") eq(part.toPost, 0, "never posted")

do -- leftovers made the product cheap so far, but the next run pays for every input: the limit must keep a gain on that
  local most = P.MAX_SLIPPAGE P.MAX_SLIPPAGE = 2
  local cheap = P.NewLine(craft, { { id = 1, qty = 2, unit = 100, source = "ah" } }, 0, { price = 200, usual = 200, days = 9, share = 1 })
  P.Grow(cheap, 1, { cost = 100, spend = 100, profit = 90 })
  local limit = P.Shortages({ cheap }, function() return 0 end)[1].limit P.MAX_SLIPPAGE = most
  eq(limit > 100 and limit < P.Net(200), true, "below what one sells for")
end

for _, file in ipairs(G.files()) do
  for text in file:find("Lines%.lua$") and function() end or io.lines((os.getenv("ONEBUTTONGOLD_DIR") or ".") .. "/" .. file) do
    for statement in (text:gsub("%f[%w]then%f[%W]", "\n"):gsub("%f[%w]do%f[%W]", "\n"):gsub("%f[%w]else%f[%W]", "\n")):gmatch("[^\n]+") do
      for _, field in ipairs({ "toPost", "unitCost", "held", "runs", "share" }) do
        assert(not statement:find("^[%w_., ]-%." .. field .. "[%w_., ]*=[^=]"), file .. " changes a line itself: " .. text)
      end
    end
  end
end
