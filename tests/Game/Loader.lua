-- Loads addon files in TOC order for a test namespace.
local G = ...

-- Another version of the addon can be tested by naming its folder:
--   mkdir /tmp/old && git archive 717229a | tar x -C /tmp/old && ONEBUTTONGOLD_DIR=/tmp/old lua tests/run.lua
local DIR = os.getenv("ONEBUTTONGOLD_DIR") or "."

function G.files()
  local files = {}
  for l in io.lines(DIR .. "/OneButtonGold.toc") do
    local file = l:match("^([^#].*%.lua)%s*$")
    if file then files[#files + 1] = file end
  end
  assert(#files > 0, "OneButtonGold.toc lists no Lua files")
  return files
end

-- Loads into ns the files of OneButtonGold.toc, in order, that wanted(file) accepts.
function G.load(ns, wanted)
  local found
  for _, f in ipairs(G.files()) do
    if wanted(f) then found = true assert(loadfile(DIR .. "/" .. f))("OneButtonGold", ns) end
  end
  assert(found, "nothing to load from OneButtonGold.toc")
  return ns
end
function G.window(f) return f:find("^src/UI/") ~= nil end
function G.planner() return G.load({}, function(f) return f:find("^src/Plan/Planner/") end).Planner end
