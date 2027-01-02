-- Exercises that each file keeps to the job of its folder.
local G = ...

local ADDONS = { "ATTC", "ForeverDB", "ForeverDBAPI", "GetLibQuestieDB", "Polestar", "QuestieLoader", "ShortestPathForever", "TomTom", "TSM_API" }
local above = {} -- what the plan, the stops and the windows add to ns: facts must not depend on it
for _, file in ipairs(G.files()) do
  if file:find("^src/Plan/") or file:find("^src/Stops/") or file:find("^src/UI/") then
    for line in io.lines(G.path(file)) do
      local name = line:match("^function ns%.(%w+)%(") or line:match("^ns%.(%w+) =")
      if name then above[name] = file end
    end
  end
end
for _, name in ipairs({ "Core", "Lines", "Merchant", "UI" }) do assert(above[name], "ns." .. name .. " was not found") end
local STOPS = { "Auction", "Banker", "Craft", "Delivery", "Ledger", "Lesson", "Mail", "Merchant", "Trainer" }
local LEADS = { ["src/Plan/Core.lua"] = true, ["src/Plan/Scans.lua"] = true, ["src/Plan/Steps.lua"] = true } -- these lead the stops

-- Each saved field has one file that writes it, and each game call that spends gold or parts with goods has one that makes it.
local CALLS = { BuyMerchantItem = "Merchant", BuyTrainerService = "Trainer", CancelAuction = "Auction/Reprice", ConfirmCommoditiesPurchase = "Auction/Buy",
  PlaceBid = "Auction/Buy", PostCommodity = "Auction/Post", PostItem = "Auction/Post", StartCommoditiesPurchase = "Auction/Buy", StartItemBuyout = "Auction/Buy" }
-- Each rule has one file that knows how, and the others ask it: what its code looks like, the files that may, and whom to ask.
-- Texts are left out of the code, as "".
local RULES = {
  { "time%(%) *%- *[%w_.]+ *[<>]", { "Base/State" }, "ns.Recent" },
  { "[<>]=? *time%(%) *%-", {}, "ns.Recent" },
  { "ns%.PATIENCE", { "Base/State" }, "ns.NextLook" },
  { "pcall%(", { "Addons/Questie" }, "securecallfunction, which shows the error" },
  { "NUM_BAG_SLOTS", { "Data/Stock/Inventory" }, "ns.EmptySlot, ns.Room or ns.SmallestBag" },
  { "GetContainerNumFreeSlots", { "Data/Stock/Inventory" }, "ns.EmptySlot, ns.Room or ns.SmallestBag" },
  { "NUM_TOTAL_EQUIPPED_BAG_SLOTS", { "Data/Stock/Inventory" }, "ns.EachStack" },
  { "GetItemMaxStackSizeByID", { "Data/Stock/Inventory" }, "ns.FullStack" },
  { "GetItemCount%(", { "Data/Stock/Inventory" }, "ns.Bags or ns.Stored" },
  { "SecondsToTime%(", { "Base/Text" }, "ns.Duration" },
  { ":sub%(1, 1%)", { "Data/Exchanges/Balances" }, "ns.Sources.CostOf" },
}
-- The same for texts that only one file may write.
local WORDS = {
  { '"f" *%.%.', { "Planner/Materials" }, "ns.Planner.StandingKey" },
  { '"i" *%.%.', { "Planner/Materials" }, "ns.Planner.ItemKey" },
  { '"sell" *%.%.', { "Base/Keys" }, "ns.SellKey" },
  { '%.key == "g"', { "Data/Exchanges/Balances" }, "ns.Sources.SplitCosts" },
  { "%%d of %%d", { "Base/Text" }, "ns.Of or ns.Turn" },
  { '%.%.%."', { "Base/Text", "Plan/Current" }, "ns.Waiting, which adds the dots" },
  { "Only the trainer tells", { "Data/Recipes/Ways" }, "ns.Sources.PriceUnknown" },
}
local function checkRules(rules, code, file)
  for _, rule in ipairs(rules) do
    local how, owners, ask = unpack(rule)
    local mine = false
    for _, owner in ipairs(owners) do mine = mine or file == "src/" .. owner .. ".lua" end
    assert(mine or not code:find(how), file .. " has its own rule. Ask " .. ask .. ": " .. code)
  end
end
do -- each finds what it is for, and nothing else
  local function finds(rules, code) return not pcall(checkRules, rules, code, "src/Any.lua") end
  for _, code in ipairs({ "if time() - at < 5 then", "return time() - s.at >= ns.DAY", "if at > time() - 5 then", "pcall(run)", "for bag = 0, NUM_BAG_SLOTS do" }) do
    G.eq(finds(RULES, code), true, code)
  end
  for _, code in ipairs({ "took = took + time() - began", "return 0.5 ^ ((time() - at) / LIFE)", "if time() < ends then" }) do G.eq(finds(RULES, code), false, code) end
  G.eq(finds(WORDS, 'key = "f" .. id'), true, "a key built by hand") G.eq(finds(WORDS, 'return "of" .. id'), false, "another text")
end
local writers = {}
local function write(field, file)
  assert((writers[field] or file) == file, field .. " is written by " .. file .. " and by " .. tostring(writers[field]))
  writers[field] = file
end
-- Finds fields by their full name, also when a file writes them through a local name of the same function.
local names = {} -- local name -> the field it stands for
local function checkWrites(code, file)
  if code:find("^%S") and not code:find("^end") then names = {} end -- a new function
  local whole = code
  code = code:gsub("%f[%w_.:]([%a_][%w_]*)()", function(name, after) return not whole:find("^%s*=[^=]", after) and names[name] or nil end) -- not a key, nor the name itself
  local left, right = code:match("%f[%w_]local ([%w_, ]-) = (.*)")
  if left then
    local values = {}
    for value in (right:gsub("%b()", "()"):gsub("%b{}", "{}"):gsub("%b[]", "[]") .. ","):gmatch("%s*(.-)%s*,") do values[#values + 1] = value end
    for name in left:gmatch("[%w_]+") do
      local field = table.remove(values, 1)
      names[name] = field and (field:match("^(ns%.char[%w_.%[%]]*)$") or field:match("^(ns%.db[%w_.%[%]]*)$") or field:match("^(ns%.%a+%.[%w_.%[%]]+) or {}$")) or nil
    end
    return
  end
  local plain = code:gsub("%b[]", ""):gsub("[=~<>]=", "?"):gsub("=%s*[%w_.]+", "= ?"):gsub(",%s+", ",")
  for targets in plain:gmatch("([%w_.,]+)%s*=") do
    for field in targets:gmatch("%f[%w_]ns%.(char%.[%w.]+)") do write(field, file) end
    for field in targets:gmatch("%f[%w_]ns%.(db%.[%w.]+)") do write(field, file) end
  end
  for field in plain:gmatch("table%.%w+%(ns%.(char%.[%w.]+)") do write(field, file) end
end

do -- each way to write a field is seen, and reading one is not
  local function second(...) -- whether these lines of another file write a field that Log.lua owns
    writers = { ["char.log"] = "src/Base/Log.lua" }
    local ok = true
    for _, line in ipairs({ "local function other()", ... }) do ok = pcall(checkWrites, line, "src/Any.lua") and ok end
    writers, names = {}, {}
    return not ok
  end
  for _, lines in ipairs({ { "  ns.char.log = {}" }, { "  ns.char.log[1] = e" }, { "  table.insert(ns.char.log, e)" }, { "  local log = ns.char.log", "  log[#log + 1] = e" },
    { "  local a, log = 1, ns.char.log", "  table.remove(log, i)" }, { "  local char = ns.char", "  char.log = nil" } }) do G.eq(second(unpack(lines)), true, table.concat(lines)) end
  for _, lines in ipairs({ { "  local e = ns.char.log[1]" }, { "  local log = ns.char.log", "  if log[1] == e then return #log end" },
    { "  local log = ns.char.log", "end", "local function next()", "  log = nil" },
    { "  local log = ns.char.log", "  return { log = 1 }" } }) do G.eq(second(unpack(lines)), false, table.concat(lines)) end
end

-- Every file has one row in the module table of the contract.
local told = {}
for line in io.lines(G.path("docs/ARCHITECTURE.md")) do
  for name in (line:match("^|.*") or ""):gmatch("`([%w/]+%.lua)`") do
    assert(not told[name], name .. " has two rows in docs/ARCHITECTURE.md")
    told[name] = true
  end
end

-- A profile is its settings: only its own file names it, so that no rule or text depends on which one it is.
local function checkProfiles(line, file)
  local code = line:gsub("%-%-.*", "")
  for _, p in ipairs(G.ns.Planner.PROFILES) do
    assert(not code:find("%f[%w]" .. p.label .. "%f[%W]") and not code:find('"' .. p.key .. '"', 1, true),
      file .. " names a profile, which is the job of Planner/Profiles.lua: " .. line)
  end
end

local listed = {}
for _, file in ipairs(G.files()) do
  assert(not listed[file], file .. " is listed twice")
  listed[file] = true
  local addons, planner = file:find("^src/Addons/"), file:find("^src/Planner/")
  local facts = addons or file:find("^src/Data/") or file:find("^src/Base/") and file ~= "src/Base/Visits.lua"
  assert(told[file:sub(5)], file .. " has no row in docs/ARCHITECTURE.md")
  for line in io.lines(G.path(file)) do
    local code = line:gsub('"[^"]*"', '""'):gsub("%-%-.*", "")
    for _, name in ipairs(addons and {} or ADDONS) do
      assert(not code:find("%f[%w_.]" .. name .. "%f[^%w_]"), file .. " reads another addon, which is the job of src/Addons: " .. line)
    end
    checkWrites(code, file)
    if file ~= "src/Planner/Profiles.lua" then checkProfiles(line, file) end
    checkRules(RULES, code, file)
    checkRules(WORDS, (line:gsub("^%s*%-%-.*", "")), file)
    for name, owner in pairs(CALLS) do
      assert(file == "src/Stops/" .. owner .. ".lua" or not code:find("%f[%w_]" .. name .. "%("), file .. " calls " .. name .. ", which is the job of " .. owner .. ".lua")
    end
    for name in code:gmatch("%f[%w_]ns%.(%w+)") do
      assert(not (facts and above[name]), file .. " only knows facts, but uses " .. tostring(above[name]) .. ": " .. line)
    end
    assert(file:find("^src/UI/") or file == "src/Base/Visits.lua" or not code:find("%f[%w_]ns%.UI%f[^%w_]"),
      file .. " uses the window, which is the job of ns.Refresh and ns.RefreshStep: " .. line)
    for _, name in ipairs(file:find("^src/Plan/") and not LEADS[file] and STOPS or {}) do
      assert(not code:find("%f[%w_]ns%." .. name .. "%f[^%w_]"), file .. " uses a stop, but does not lead there: " .. line)
    end
    assert(not (planner and code:find("%f[%w_]C_%u")), file .. " asks the game, but the planner only calculates: " .. line)
  end
end
local found = assert(io.popen('find "' .. G.path("src") .. '" -name "*.lua"'))
for path in found:lines() do
  local file = path:match("(src/.*)$")
  assert(listed[file], file .. " is not in OneButtonGold.toc")
end
found:close()
for name in pairs(told) do assert(listed["src/" .. name], name .. " has a row in docs/ARCHITECTURE.md, but does not exist") end
