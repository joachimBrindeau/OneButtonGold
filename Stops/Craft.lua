-- Crafts the planned recipes of the profession that is open.
local _, ns = ...
local M = {}
ns.Craft = M

-- How many times the materials in the bags allow this line to be crafted. The second result is true when bag space allows fewer.
function M.Craftable(line)
  if #ns.Sources.MissingTools(line.recipe) > 0 then return 0 end
  local n = line.left
  for _, i in ipairs(line.inputs) do n = math.min(n, math.floor(ns.Free(i.id) / i.qty)) end
  local room = math.floor(ns.Room(line.output, true) / line.yield)
  return math.min(n, room), room < n
end

local batch -- the crafts the player asked for, until they are made or the game says it stopped: { line, done, total, at }
-- at: when the game last gave a sign of it. It can drop an order without a word, as when the Auction House was open.

-- What misses a place, like a fire or an anvil, waits for it. What can be made here goes first.
function M.Step()
  local prof, missing = ns.Sources.OpenProfession(), nil
  if not prof then return end
  local casting, _, _, _, _, _, _, _, spell = UnitCastingInfo("player")
  if batch and spell == batch.line.recipe then batch.at = time() end
  if batch and (not casting or spell == batch.line.recipe) and time() - batch.at < ns.ANSWER / 2 then
    local l = batch.line
    return ns.Step("craft", ("Crafting %d of %d %s..."):format((batch.done + 1) * l.yield, batch.total * l.yield, ns.Name(l.output)))
  end
  batch = nil
  if casting then return ns.Step("craft", "Casting " .. casting .. "...") end
  for _, line in ipairs(ns.Lines()) do
    local n = line.kind == "craft" and line.prof == prof and M.Craftable(line) or 0
    if n > 0 then
      local places, what = ns.Sources.Unmet(line.recipe, false), ("%d %s"):format(n * line.yield, ns.Name(line.output))
      if ns.Sources.Cooldown(line.recipe) > 0 then
        ns.Planner.Cut(line, 0)
        ns.Changed(line.output, "On cooldown")
      elseif places then -- Blizzard's own button is disabled then too
        missing = missing or ns.Core.Go("craft", "Missing: " .. table.concat(places, ", "), ns.Nearest(places[1]), "Needed nearby to craft " .. what)
      else
        return ns.Step("craft", "Craft " .. what, function()
          batch = { line = line, done = 0, total = n, at = time() }
          C_TradeSkillUI.CraftRecipe(line.recipe, n)
        end)
      end
    end
  end
  return missing
end
-- The game has no event for coming near a fire or an anvil.
C_Timer.NewTicker(1, function() if ns.at.craft and ns.UI then ns.UI.ShowStep() end end)

-- Leaves only this craft in Blizzard's recipe list, for the player to click. Selecting it from addon code
-- can block crafting until a /reload, and C_TradeSkillUI.OpenRecipe closes the window (found by SkillUpForever).
local wanted, wantedAt
local function searchBox() return ProfessionsFrame and ProfessionsFrame.CraftingPage.RecipeList.SearchBox end

local function find()
  if not wanted or wanted.prof ~= ns.Sources.OpenProfession() then return end
  local info = time() - wantedAt < 10 and C_TradeSkillUI.GetRecipeInfo(wanted.recipe)
  wanted = nil
  local box = info and searchBox()
  if box then box:SetText(info.name) end
end

-- At once when the profession is open, else as soon as it opens.
function M.Find(line)
  wanted, wantedAt = line, time()
  find()
end

local function castChanged(unit) if unit == "player" then ns.Refresh() end end

ns.On("TRADE_SKILL_LIST_UPDATE", function()
  ns.Opened("craft", ProfessionsFrame)
  if wanted then C_Timer.After(0, find) end -- after Blizzard has set up its own window
end)
ns.On("TRADE_SKILL_CLOSE", function() batch = nil ns.Closed("craft") end)
ns.On("UNIT_SPELLCAST_START", castChanged)
ns.On("UNIT_SPELLCAST_STOP", castChanged)
ns.On("UNIT_SPELLCAST_INTERRUPTED", function(unit) if unit == "player" then batch = nil ns.Refresh() end end)

-- Refused: the materials, a tool or the place are missing, or the bags are full.
local function refused()
  if not batch then return end
  batch = nil
  ns.Refresh()
end
local function castFailed(unit, _, spell)
  if unit == "player" and batch and batch.line.recipe == spell then refused() end
end
ns.On("UNIT_SPELLCAST_FAILED", castFailed)
ns.On("UNIT_SPELLCAST_FAILED_QUIET", castFailed)
ns.On("UI_ERROR_MESSAGE", function() if not UnitCastingInfo("player") then refused() end end)

local function countBatch()
  batch.done, batch.at = batch.done + 1, time()
  if batch.done < batch.total then return end
  if batch.total > 1 then -- the player may have looked away. The icon only flashes when the game is in the background
    PlaySound(SOUNDKIT.READY_CHECK)
    FlashClientIcon()
  end
  batch = nil
end

local cooling -- the recipe made last: the game tells its cooldown a little later
ns.On("SPELL_UPDATE_COOLDOWN", function()
  local r = cooling and ns.char.recipes[cooling]
  if r then r.ready = ns.Sources.ReadyAt(cooling) or r.ready end -- other spells bring this event too
end)

-- Counts one craft of a line, at what its materials really cost.
local function made(l)
  ns.Settle()
  local cost = 0
  for _, i in ipairs(l.inputs) do cost = cost + i.qty * math.max(i.unit, ns.char.paid[i.id] or 0) end
  l.unitCost = math.max(l.unitCost, cost / l.yield)
  ns.Pay(l.output, l.unitCost)
  ns.Log("crafted", { id = l.output, qty = l.yield })
  cooling = l.recipe
  -- Parts are not posted. P.Parts counts them from the bags.
  if l.part then l.runs = l.runs - 1 else l.left, l.toPost = l.left - 1, l.toPost + l.yield end
  -- All made: show the other recipes again, unless the player searched for something else.
  local box = (l.part and l.runs or l.left) == 0 and searchBox()
  if box and box:GetText() == C_TradeSkillUI.GetRecipeInfo(l.recipe).name then box:SetText("") end
  ns.Refresh()
end

-- One successful cast is one craft.
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  if unit ~= "player" then return end
  if batch and batch.line.recipe == spell then countBatch() end
  for _, l in ipairs(ns.Lines()) do
    if l.recipe == spell and l.left > 0 then return made(l) end
  end
end)
