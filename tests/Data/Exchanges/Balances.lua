-- Exercises lists of costs: their gold, their order, and whether two ask the same.
local G = ...
local eq = G.eq
G.start()
local S = G.ns.Sources
local function cost(key, qty) return { key = key, qty = qty } end

local gold, other = S.SplitCosts({ cost("c1", 2), cost("g", 30), cost("i5") })
eq(gold, 30, "the gold") eq(#other, 2, "and the rest") eq(other[1].key, "c1", "in the same order") eq(other[2].qty, nil, "an unknown amount stays unknown")
gold, other = S.SplitCosts({ cost("c1", 2) }) eq(gold, 0, "no gold asked") eq(#other, 1, "only the other cost")
gold = S.SplitCosts({ cost("g"), cost("g", 5) }) eq(gold, nil, "gold of an unknown amount is not free")
gold, other = S.SplitCosts() eq(gold, 0, "no costs") eq(#other, 0, "none at all")

local list = S.CostList({ i5 = 1, c1 = 2, g = 3 })
eq(list[1].key .. list[2].key .. list[3].key, "c1gi5", "always in the same order") eq(list[2].qty, 3, "with its amount")

local same = S.SameCosts
eq(same({ cost("c1", 2), cost("i5", 1) }, { cost("i5", 1), cost("c1", 2) }), true, "in any order")
eq(same({ cost("c1", 2) }, { cost("c1", 3) }), false, "another amount")
eq(same({ cost("c1", 2) }, { cost("c1", 2), cost("i5", 1) }), false, "one more cost")
eq(same({ cost("c1", 2), cost("i5", 1) }, { cost("c1", 2) }), false, "one cost less")
eq(same({ cost("c1", 1), cost("c1", 1) }, { cost("c1", 2) }), true, "the same total")
eq(same({ cost("c1") }, { cost("c1") }), false, "two unknown amounts are not the same")
eq(same(nil, nil), false, "nor are two missing lists") eq(same({}, {}), true, "nothing asked twice is the same")

-- Every recipe we do not know, also one that cannot be planned for gold.
local seen = {}
OneButtonGoldCharDB.lessons = { [78] = { recipe = 78 }, [79] = { recipe = 79 } }
G.learned[79] = true
S.EachLesson(function(id, r) seen[id] = r.recipe end)
eq(seen[78], 78, "visited without takes") eq(seen[79], nil, "not one the game says we know")
