-- Crafts the planned recipes of the profession that is open.
local _, ns = ...
local M = {}
ns.Craft = M

-- How many times the materials in the bags allow this line to be crafted.
function M.Craftable(line)
  local n = line.left
  for _, i in ipairs(line.inputs) do n = math.min(n, math.floor(ns.Free(i.id) / i.qty)) end
  return n
end

function M.Step()
  local prof = ns.Sources.OpenProfession()
  if not prof then return end
  if UnitCastingInfo("player") then return { phase = "craft", text = "Crafting...", wait = true } end
  for _, line in ipairs(ns.Lines()) do
    local n = line.kind == "craft" and line.prof == prof and M.Craftable(line) or 0
    if n > 0 then
      if ns.Sources.Cooldown(line.recipe) > 0 then
        ns.Say(ns.Name(line.output) .. " is on cooldown, so I left it out.")
        line.left, line.runs = 0, 0
      else
        return { phase = "craft", text = ("Craft %d %s"):format(n * line.yield, ns.Name(line.output)),
          run = function() C_TradeSkillUI.CraftRecipe(line.recipe, n) end }
      end
    end
  end
end

-- Leaves only this craft in Blizzard's recipe list, for the player to click. Selecting it from addon code
-- can block crafting until a /reload, and C_TradeSkillUI.OpenRecipe closes the window (found by SkillUpForever).
local wanted, wantedAt
local function find()
  if not wanted or wanted.prof ~= ns.Sources.OpenProfession() then return end
  local info = time() - wantedAt < 10 and C_TradeSkillUI.GetRecipeInfo(wanted.recipe)
  wanted = nil
  if info and ProfessionsFrame then ProfessionsFrame.CraftingPage.RecipeList.SearchBox:SetText(info.name) end
end

-- At once when the profession is open, else as soon as it opens.
function M.Find(line)
  wanted, wantedAt = line, time()
  find()
end

local function castEnded(unit) if unit == "player" then ns.Refresh() end end

ns.On("TRADE_SKILL_LIST_UPDATE", function()
  ns.Opened("craft", ProfessionsFrame)
  if wanted then C_Timer.After(0, find) end -- after Blizzard has set up its own window
end)
ns.On("TRADE_SKILL_CLOSE", function() ns.Closed("craft") end)
ns.On("UNIT_SPELLCAST_STOP", castEnded)
ns.On("UNIT_SPELLCAST_INTERRUPTED", castEnded)

-- One successful cast is one craft.
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  if unit ~= "player" then return end
  for _, l in ipairs(ns.Lines()) do
    if l.recipe == spell and l.left > 0 then
      local cost = 0
      for _, i in ipairs(l.inputs) do cost = cost + i.qty * math.max(i.unit, ns.char.paid[i.id] or 0) end
      l.unitCost = math.max(l.unitCost, cost / l.yield)
      ns.Pay(l.output, l.unitCost)
      -- Parts are not posted. P.Parts counts them from the bags.
      local r = ns.char.recipes[spell]
      if r then C_Timer.After(1, function() local left = ns.Sources.Cooldown(spell) r.ready = left > 0 and time() + left or nil end) end
      if l.part then l.runs = l.runs - 1 else l.left, l.toPost = l.left - 1, l.toPost + l.yield end
      local box = ProfessionsFrame and ProfessionsFrame.CraftingPage.RecipeList.SearchBox
      -- All made: show the other recipes again, unless the player searched for something else.
      if box and (l.part and l.runs or l.left) == 0 and box:GetText() == C_TradeSkillUI.GetRecipeInfo(spell).name then box:SetText("") end
      return ns.Refresh()
    end
  end
end)
