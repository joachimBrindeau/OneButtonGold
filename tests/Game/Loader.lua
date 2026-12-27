-- Loads addon files in TOC order for a test namespace.
local G = ...

-- Another version of the addon can be tested by naming its folder:
--   mkdir /tmp/old && git archive 717229a | tar x -C /tmp/old && NEXTGOLD_DIR=/tmp/old lua tests/run.lua
local DIR = os.getenv("NEXTGOLD_DIR") or "."

function G.files()
  local files = {}
  for l in io.lines(DIR .. "/NextGold.toc") do
    local file = l:match("^([^#].*%.lua)%s*$")
    if file then files[#files + 1] = file end
  end
  assert(#files > 0, "NextGold.toc lists no Lua files")
  return files
end

-- Loads into ns the files of NextGold.toc, in order, that wanted(file) accepts.
function G.load(ns, wanted)
  local found
  for _, f in ipairs(G.files()) do
    if wanted(f) then found = true assert(loadfile(DIR .. "/" .. f))("NextGold", ns) end
  end
  assert(found, "nothing to load from NextGold.toc")
  return ns
end
function G.window(f) return f:find("^src/UI/") ~= nil end
function G.only(name) return function(f) return f == name end end
function G.planner() return G.load({}, G.only("src/Plan/Planner.lua")).Planner end
