-- Exercises that plans aim for the most gold in all: time is told, but costs nothing.
local G, P, F = ...
local eq = G.eq
local sale, recipe, plan = F.sale, F.recipe, F.plan

do -- slow crafts
  local function timed(sec) return plan({ recipes = { recipe(3, { 1, 1 }), recipe(4, { 1, 1 }) }, seconds = function(id) return id == 4 and sec or 3 end,
    prices = { [1] = sale(500), [3] = sale(2000), [4] = sale(1800) } }) end
  local quick, slow = timed(3), timed(6000)
  eq(#slow.lines, 2, "a slow craft that earns gold is planned") eq(slow.profit, quick.profit, "for the same gold") eq(slow.seconds > quick.seconds, true, "its time is told")
  eq(quick.wage, quick.profit / (quick.seconds + P.TRIPS), "what a second earns")
end

do -- far vendors
  local function far(way) return plan({ recipes = { recipe(3, { 1, 1 }), recipe(4, { 6, 1 }) }, prices = { [3] = sale(2000), [4] = sale(1500) }, vendor = { [1] = 500, [6] = 500 },
    errand = function(todo, kind, id) if kind == "vendor" then todo["at " .. id] = id == 6 and way or 10 end end }) end
  eq(#far(5000).lines, 2, "a far vendor whose goods earn gold") eq(far(5000).seconds, 5010, "each trip counts once")
end
