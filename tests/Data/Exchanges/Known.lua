local G = ...
local eq = G.eq
local ns, uses, alternatives = {}, {}, 0
assert(loadfile(G.path("src/Data/Exchanges/Known.lua")))("OneButtonGold", ns)
eq(#ns.KnownExchanges, 30, "every known fill")
for _, record in ipairs(ns.KnownExchanges) do
  for field in pairs(record) do assert(field == "id" or field == "by" or field == "takes", field) end
  local used = record.by.use
  eq(type(used), "number", "the used item ID")
  eq(record.id, "u" .. used, "the exchange key")
  eq(uses[used], nil, "each used item is listed once")
  uses[used] = true
  for field in pairs(record.by) do eq(field, "use", "only an item use") end
  assert(record.takes[1], "at least one alternative")
  for _, bundle in ipairs(record.takes) do
    alternatives = alternatives + 1
    local consumed, material = 0, nil
    for _, input in ipairs(bundle) do
      for field in pairs(input) do assert(field == "key" or field == "qty", field) end
      local item = tonumber(input.key:match("^i(%d+)$"))
      assert(item and item > 0 and type(input.qty) == "number" and input.qty > 0 and input.qty % 1 == 0)
      if item == used then consumed = consumed + input.qty else material = item end
    end
    eq(consumed, 1, "every alternative uses one copy")
    assert(material, "every alternative needs material")
    if used == 248697 then assert(material ~= 11099, "not the other item with the same name") end
  end
end
eq(alternatives, 96, "each material alternative")
