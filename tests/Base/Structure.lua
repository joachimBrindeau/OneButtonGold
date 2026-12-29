-- Exercises that each file keeps to the job of its folder.
local G = ...

local ADDONS = { "ATTC", "ForeverDBAPI", "GetLibQuestieDB", "Polestar", "QuestieLoader", "ShortestPathForever", "TomTom", "TSM_API" }
local WINDOWS = { "Auction", "Craft", "Lesson", "Mail", "Merchant", "Trainer", "UI" } -- the modules of Stops and UI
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
    for _, name in ipairs(facts and WINDOWS or {}) do
      assert(not code:find("%f[%w_]ns%." .. name .. "%f[^%w_]"), file .. " uses a window, but only knows facts: " .. line)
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
