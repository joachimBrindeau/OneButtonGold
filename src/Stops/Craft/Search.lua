-- Shows a planned craft in Blizzard's recipe list.
local _, ns = ...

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
function ns.Craft.Find(line)
  wanted, wantedAt = line, time()
  find()
end

-- All made: show the other recipes again, unless the player searched for something else.
function ns.Craft.Unfind(line)
  local box, info = searchBox(), C_TradeSkillUI.GetRecipeInfo(line.recipe) -- nil when the game no longer has it at hand
  if box and info and box:GetText() == info.name then box:SetText("") end
end

-- After Blizzard has set up its own window.
ns.On("TRADE_SKILL_LIST_UPDATE", function() if wanted then C_Timer.After(0, find) end end)
