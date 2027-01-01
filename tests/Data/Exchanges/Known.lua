local G = ...
local eq = G.eq
local X, used, alternatives = {}, 0, 0
assert(loadfile(G.path("src/Data/Exchanges/Known.lua")))("OneButtonGold", { Exchanges = X, Planner = G.planner() })
local function whole(n) return type(n) == "number" and n > 0 and n % 1 == 0 end
for item, fills in pairs(X.FILLS) do
  used = used + 1
  assert(whole(item) and fills[1], "an item with at least one alternative")
  for i, bundle in ipairs(X.UseTakes(item)) do
    alternatives = alternatives + 1
    local fill = fills[i]
    eq(#fill, 2, "a material and its count")
    assert(whole(fill[1]) and whole(fill[2]) and fill[1] ~= item, "every alternative needs material")
    eq(#bundle, 2, "nothing else")
    eq(bundle[1].key, "i" .. item, "the used item") eq(bundle[1].qty, 1, "every alternative uses one copy")
    eq(bundle[2].key, "i" .. fill[1], "the material") eq(bundle[2].qty, fill[2], "its count")
    if item == 248697 then assert(fill[1] ~= 11099, "not the other item with the same name") end
  end
end
eq(used, 30, "every known fill")
eq(alternatives, 96, "each material alternative")
eq(X.UseTakes(1), nil, "nobody tells what another item takes")
