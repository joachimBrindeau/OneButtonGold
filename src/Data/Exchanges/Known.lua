-- Only facts neither the game nor a supported addon gives as structured data.
-- Compared Forever tooltips, WaylaidCost and OneForAll on 2026-12-29. The two tables agree on all counts;
-- the disputed ore ID is the crafting reagent shown by the item tooltip.
-- Delete a record when a supported addon starts giving its fact.
local _, ns = ...
local X = ns.Exchanges

-- What fills an item: { material, qty } each, of which one is enough.
X.FILLS = {
  [248682] = { { 2447, 20 }, { 765, 20 }, { 2449, 10 }, { 785, 10 }, { 2450, 10 } },
  [248683] = { { 2770, 20 }, { 2771, 20 } },
  [248684] = { { 2589, 40 }, { 2318, 20 } },
  [248685] = { { 10940, 20 }, { 10939, 4 }, { 10978, 6 }, { 11084, 2 } },
  [248686] = { { 3820, 10 }, { 2453, 10 }, { 3355, 10 }, { 3369, 10 }, { 3356, 10 } },
  [248687] = { { 2775, 10 }, { 2772, 20 } },
  [248688] = { { 2592, 20 }, { 4306, 40 }, { 2319, 20 } },
  [248689] = { { 11083, 20 }, { 11082, 4 }, { 11138, 6 }, { 11139, 2 } },
  [248690] = { { 3357, 20 }, { 3818, 10 }, { 3821, 10 }, { 3358, 10 } },
  [248691] = { { 3819, 10 }, { 4625, 10 }, { 8831, 20 }, { 8836, 10 } },
  [248692] = { { 2776, 10 }, { 3858, 20 } },
  [248693] = { { 4338, 40 }, { 4234, 20 } },
  [248694] = { { 11137, 20 }, { 11135, 4 }, { 11177, 6 }, { 11178, 2 } },
  [248695] = { { 13464, 10 }, { 8838, 20 }, { 8839, 10 }, { 8845, 10 }, { 8846, 10 } },
  [248696] = { { 13463, 20 }, { 13465, 20 }, { 13466, 20 }, { 13467, 20 } },
  [248697] = { { 7911, 10 }, { 10620, 20 }, { 11370, 20 } },
  [248698] = { { 14047, 40 }, { 4304, 20 }, { 8170, 20 } },
  [248699] = { { 11176, 20 }, { 11175, 4 }, { 14343, 6 }, { 14344, 2 } },
  [248702] = { { 4231, 2 }, { 2996, 20 } },
  [248703] = { { 2840, 20 }, { 3576, 20 }, { 2841, 10 } },
  [248704] = { { 4359, 16 }, { 4361, 16 }, { 4363, 4 } },
  [248705] = { { 2997, 6 }, { 4305, 10 }, { 4233, 2 } },
  [248706] = { { 2842, 10 }, { 3575, 20 } },
  [248707] = { { 4371, 8 }, { 4375, 7 }, { 4382, 4 }, { 10558, 45 } },
  [248708] = { { 4339, 8 }, { 4236, 2 } },
  [248709] = { { 3860, 20 }, { 3859, 15 }, { 3577, 10 } },
  [248710] = { { 4387, 8 }, { 10559, 5 }, { 10560, 12 }, { 10561, 5 } },
  [248711] = { { 14048, 8 }, { 8172, 2 } },
  [248712] = { { 11371, 2 }, { 6037, 10 }, { 12359, 20 } },
  [248713] = { { 15994, 5 }, { 18631, 5 }, { 16000, 2 } },
}

-- The most copper in a pouch that a quest rewards, from Blizzard's hotfix notes of 2026-12-08. The game tells which pouch a quest
-- gives, but not its coins. Checked 2027-01-02: nor do Blizzard's API, Wowhead's item data, EverlookDB or ForeverDB.
X.COINS = { [284584] = 10000, [284585] = 25000, [284586] = 60000 }

-- What using an item takes, as in Store.lua: one of it, and one of its materials. Nil when nobody tells.
function X.UseTakes(item)
  if not X.FILLS[item] then return end
  local takes = {}
  for i, fill in ipairs(X.FILLS[item]) do
    takes[i] = { { key = ns.Planner.ItemKey(item), qty = 1 }, { key = ns.Planner.ItemKey(fill[1]), qty = fill[2] } }
  end
  return takes
end
