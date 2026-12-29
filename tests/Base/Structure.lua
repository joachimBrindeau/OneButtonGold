-- Exercises that each file keeps to the job of its folder.
local G = ...

local ADDONS = { "ATTC", "ForeverDBAPI", "GetLibQuestieDB", "Polestar", "QuestieLoader", "ShortestPathForever", "TomTom", "TSM_API" }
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
local listed = {}
for _, file in ipairs(G.files()) do
  assert(not listed[file], file .. " is listed twice")
  listed[file] = true
  local addons, planner = file:find("^src/Addons/"), file:find("^src/Planner/")
  local facts = addons or file:find("^src/Data/")
  for line in io.lines(G.path(file)) do
    local code = line:gsub('"[^"]*"', '""'):gsub("%-%-.*", "")
    for _, name in ipairs(addons and {} or ADDONS) do
      assert(not code:find("%f[%w_.]" .. name .. "%f[^%w_]"), file .. " reads another addon, which is the job of src/Addons: " .. line)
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
