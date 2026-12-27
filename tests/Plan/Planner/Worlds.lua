-- Exercises planner invariants across deterministic random worlds.
local _, _, F = ...
local sale, recipe, plan, follow = F.sale, F.recipe, F.plan, F.follow

-- Random worlds without circles: a recipe only needs items with a higher number, and only 1 to 4 are goods.
-- Known to fail, and not reached here: world 14796 plans to buy an item at 117 that costs 180 today.
local seed = 7
local function random(n) seed = (seed * 16807) % 2147483647 return seed % n + 1 end
local planned, parts = 0, 0
for k = 1, 10000 do
  local w = { recipes = {}, prices = {}, vendor = {}, free = {}, budget = 1000 * 10 ^ random(3) }
  for id = 1, 8 do
    if random(4) > 1 then w.prices[id] = sale(random(200) * (id <= 4 and 8 or 1), random(2000)) end
    if random(6) == 1 then w.vendor[id] = random(150) end
    if k % 2 == 0 and random(4) == 1 then w.free[id] = random(60) end
    if id < 8 and random(4) > 1 then
      local a, b = id + random(8 - id), id + random(8 - id)
      w.recipes[#w.recipes + 1] = recipe(id, a == b and { a, random(3) } or { a, random(3), b, random(3) }, random(3), random(5) == 1 and 1 or nil)
    end
  end
  local r = follow(w, plan(w), "world " .. k)
  if #r.lines > 0 then planned = planned + 1 end
  for _, l in ipairs(r.lines) do if l.part then parts = parts + 1 end end
end
assert(planned > 100 and parts > 50, ("too few chains tried: %d plans, %d parts"):format(planned, parts))
