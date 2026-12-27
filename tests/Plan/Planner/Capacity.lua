-- Exercises plans with many products.
local G, P, F = ...
local eq, sale = G.eq, F.sale

-- a big budget takes a hundred products and more: each is added to the plan, however many came before
do
  local opps = {}
  for i = 1, 150 do opps[i] = { key = "v" .. i, kind = "vendor", output = i, yield = 1, stock = 1, inputs = { { i, 1 } } } end
  local env = { recipes = {}, skip = {}, price = function() return sale(1000) end, vendor = function() return 100, 1 end, most = function() return 10 end, errand = function() end,
    seconds = function() return 0 end, have = function() return 0 end, free = function() return 0 end, sales = function() return 0, 0 end }
  eq(#P.Plan(opps, env, 100000000).lines, 150, "all of them")
end
