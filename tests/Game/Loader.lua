-- Loads addon files in TOC order for a test namespace.
local G = ...

-- Another version of the addon can be tested by naming its folder:
--   mkdir /tmp/old && git archive 717229a | tar x -C /tmp/old && ONEBUTTONGOLD_DIR=/tmp/old lua tests/run.lua
local DIR = os.getenv("ONEBUTTONGOLD_DIR") or "."

-- The data file is built at each release from Blizzard's API. Tests read the one built from saved answers (tools/test_data.py).
local BUILT = { ["src/Data/Published.lua"] = "tests/Game/Published.lua" }

function G.path(file) return DIR .. "/" .. (BUILT[file] or file) end

function G.files()
  local files = {}
  for l in io.lines(G.path("OneButtonGold.toc")) do
    local file = l:match("^([^#].*%.lua)%s*$")
    if file then files[#files + 1] = file end
  end
  assert(#files > 0, "OneButtonGold.toc lists no Lua files")
  return files
end

-- Each file is read once: running its chunk again makes new locals, as a /reload does.
local chunks = {}
local function chunk(file)
  chunks[file] = chunks[file] or assert(loadfile(G.path(file)))
  return chunks[file]
end

-- Loads into ns the files of OneButtonGold.toc, in order, that wanted(file) accepts.
function G.load(ns, wanted)
  local found
  for _, f in ipairs(G.files()) do
    if wanted(f) then
      found = true
      -- Each event has a frame of its own: what it asks to draw is drawn at its end. With G.realFrames only G.frameEnds draws.
      local once = ns.Once
      if f == "src/Base/Visits.lua" and once and not G.realFrames then
        ns.Once = function(fn)
          local due
          G.draw = function() if due then due = nil fn() end end
          return function() due = true end
        end
      end
      chunk(f)("OneButtonGold", ns)
      if f == "src/Base/Visits.lua" then ns.Once = once end
    end
  end
  assert(found, "nothing to load from OneButtonGold.toc")
  return ns
end
function G.window(f) return f:find("^src/UI/") ~= nil end
function G.planner() return G.load({}, function(f) return f:find("/Planner/") end).Planner end
-- What the planner is told of a player who has nothing yet, with no trips and no sales. w: what differs, and prices by item.
function G.env(w)
  local function none() end
  local function zero() return 0 end
  local env = { recipes = {}, skip = {}, price = function(id) return w.prices[id] end, vendor = none, errand = none,
    seconds = zero, have = zero, free = zero, deposit = zero, sales = function() return 0, 0 end }
  for k, v in pairs(w) do env[k] = v end
  return env
end
