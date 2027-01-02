-- Crafts the planned recipes of the profession that is open.
local _, ns = ...
local M = {}
ns.Craft = M

function M.Lines()
  local out = ns.Deliveries.CraftParts()
  for _, l in ipairs(ns.Lines()) do if l.recipe then out[#out + 1] = l end end
  return out
end

function M.Skip(line)
  if ns.Deliveries.IsCraft(line) then return ns.Deliveries.SkipItem() end
  return { line = line }
end

-- How many times the materials in the bags allow this line to be crafted. The second result is true when bag space allows fewer.
function M.Craftable(line)
  if #ns.Sources.MissingTools(line.recipe) > 0 then return 0 end
  local delivery = ns.Deliveries.IsCraft(line)
  local stock = delivery and ns.Deliveries.CraftStock or ns.Free
  -- A queued cast cannot be withdrawn when the delivery ends.
  local n = delivery and math.min(line.left, 1) or line.left
  for _, i in ipairs(line.inputs) do n = math.min(n, math.floor(stock(i.id) / i.qty)) end
  if not line.output then return math.min(n, 1) end -- an enchant: each cast has a target of its own
  local room = math.floor(ns.Room(line.output, true) / line.yield)
  return math.min(n, room), room < n
end

-- Blizzard asks whether an enchant may replace another or bind the item. Only the player answers.
local function asks()
  for _, which in ipairs({ "REPLACE_TRADESKILL_ENCHANT", "REPLACE_ENCHANT", "BIND_ENCHANT" }) do
    if StaticPopup_FindVisible(which) then return true end
  end
end
ns.On("REPLACE_TRADESKILL_ENCHANT REPLACE_ENCHANT BIND_ENCHANT", ns.Refresh)
hooksecurefunc("StaticPopup_OnHide", function(dialog) if (dialog.which or ""):find("_ENCHANT$") then ns.Refresh() end end)

local START = 3 -- seconds the first cast of an order gets to begin
local batch -- crafts the player asked for, until they are made or the game says it stopped: { line, plan, done, total, at, started, target, had }
-- target: the item an enchant goes on, had: its link before.
-- at: when the game last gave a sign of it. It can drop an order without a word, as when the Auction House was open.
local function dropped() return not ns.Recent(batch.at, batch.started and ns.ANSWER / 2 or START) end
local function alive() batch.at, batch.started = time(), true end
function M.Prepare()
  local casting, _, _, _, _, _, _, _, spell = UnitCastingInfo("player")
  if batch then
    if spell == batch.line.recipe then alive() elseif asks() then batch.at = time() end
    if casting and spell ~= batch.line.recipe or dropped() then batch = nil end
  end
  if batch or casting then return end
  local prof = ns.Sources.OpenProfession()
  if not prof then return end
  local D = ns.Deliveries
  for _, line in ipairs(D.CraftParts()) do
    if line.prof == prof and line.left > 0 and ns.Sources.Cooldown(line.recipe) > 0 then
      D.Refuse(D.Next(), "On cooldown")
      break
    end
  end
  for _, line in ipairs(M.Lines()) do
    if line.prof == prof and M.Craftable(line) > 0 then
      if not D.IsCraft(line) and ns.Sources.Cooldown(line.recipe) > 0 then
        ns.CutCraft(line)
        ns.ChangedLine(line, "On cooldown")
      elseif not ns.Sources.Unmet(line.recipe, false) then
        return
      end
    end
  end
end

-- True while crafts that the player asked for are made, or anything is cast.
function M.Busy() return batch ~= nil or UnitCastingInfo("player") ~= nil end

-- What misses a place, like a fire or an anvil, waits for it. What can be made here goes first.
function M.Step()
  local prof, missing = ns.Sources.OpenProfession(), nil
  if asks() then return ns.Waiting("craft", "Answer the question about your enchant", nil, "The next one waits for it") end
  if batch then
    local l = batch.line
    return ns.Waiting("craft", "Crafting " .. ns.LineName(l), ns.Turn((batch.done + 1) * l.yield, batch.total * l.yield))
  end
  if not prof then return end
  local casting = UnitCastingInfo("player")
  if casting then return ns.Waiting("craft", "Casting " .. casting) end
  for _, line in ipairs(M.Lines()) do
    local n = line.prof == prof and M.Craftable(line) or 0
    if n > 0 then
      local places, what = ns.Sources.Unmet(line.recipe, false), ns.Crafts(line, n)
      local delivery, skip = ns.Deliveries.IsCraft(line), M.Skip(line)
      local guid, loc
      if not line.output then guid, loc = ns.Sources.Target(ns.char.recipes[line.recipe] or line) end
      if not (line.output or guid) then
        missing = missing or ns.Waiting("craft", "Looking for an item to enchant", nil, "The game has not told yet which of your items fit")
      elseif places then -- Blizzard's own button is disabled then too
        missing = missing or ns.Core.Go("craft", "Missing: " .. table.concat(places, ", "), ns.Nearest(places[1]), "Needed nearby to craft " .. what, skip)
      else
        return ns.Step("craft", "Craft " .. what, function() -- C.Run looked for the target again at this click
          batch = { line = line, plan = ns.char.plan, delivery = delivery, done = 0, total = n, at = time(),
            target = guid, had = guid and C_Item.GetItemLink(loc) }
          if guid then C_TradeSkillUI.CraftEnchant(line.recipe, 1, {}, loc)
          else C_TradeSkillUI.CraftRecipe(line.recipe, n) end
        end, guid and "Goes on your " .. C_Item.GetItemLink(loc), skip)
      end
    end
  end
  return missing
end
-- The game has no event for coming near a fire or an anvil.
C_Timer.NewTicker(1, function() if ns.at.craft then ns.RefreshStep() end end)

local function stopBatch() batch = nil ns.Refresh() end

ns.On("TRADE_SKILL_LIST_UPDATE", function() ns.Opened("craft", ProfessionsFrame) end)
ns.On("TRADE_SKILL_CLOSE", function() ns.Closed("craft") end)
ns.On("UNIT_SPELLCAST_START", function(unit, _, spell) -- before the button looks: a cast that starts too late is the player's own
  if unit ~= "player" or not batch or batch.line.recipe ~= spell then return end
  if dropped() then batch = nil else alive() end
end)
-- The batch may have ended. Looked at a moment later: the last craft may still have to be counted, and while a cast runs
-- it goes on.
local function mayHaveEnded()
  local order = batch
  if order then C_Timer.After(0.5, function() if batch == order and not UnitCastingInfo("player") then stopBatch() end end) end
end
-- The game can end a batch early without an interruption.
ns.On("UPDATE_TRADESKILL_CAST_STOPPED", function(isScrapping)
  if not isScrapping and batch and batch.started then mayHaveEnded() end
end)
ns.On("UNIT_SPELLCAST_START UNIT_SPELLCAST_STOP", function(unit) if unit == "player" then ns.Refresh() end end)
ns.On("UNIT_SPELLCAST_INTERRUPTED", function(unit) if unit == "player" then stopBatch() end end)

-- Refused: the materials, a tool or the place are missing, or the bags are full.
ns.On("UNIT_SPELLCAST_FAILED UNIT_SPELLCAST_FAILED_QUIET", function(unit, _, spell)
  if unit ~= "player" or not batch or batch.line.recipe ~= spell then return end
  stopBatch()
end)
ns.On("UI_ERROR_MESSAGE", mayHaveEnded) -- or it is about something else, between two crafts

local function countBatch()
  batch.done = batch.done + 1
  alive()
  if batch.done < batch.total then return end
  if batch.total > 1 then -- the player may have looked away. The icon only flashes when the game is in the background
    PlaySound(SOUNDKIT.READY_CHECK)
    FlashClientIcon()
  end
  batch = nil
end

-- What the bags hold once the casts so far are counted: { recipe, least = { [id] = n }, most = { [id] = n }, cast }.
-- cast: it succeeded, so only the bags are awaited. The game tells of the cast and of the bags in any order.
local due
local function counted()
  for id, n in pairs(due.least) do if ns.Bags(id) < n then return false end end
  for id, n in pairs(due.most) do if ns.Bags(id) > n then return false end end
  return true
end
local function settle()
  if due and due.cast and counted() then due = nil ns.Settled() end
end
ns.On("UNIT_SPELLCAST_START", function(unit, _, spell)
  if unit ~= "player" then return end
  local line = batch and batch.line.recipe == spell and batch.line
  for _, l in ipairs(line and {} or M.Lines()) do if l.recipe == spell then line = l break end end
  if not line then return end
  local before = due and due.cast and due.recipe == spell and due -- the bags still have to show the last one
  due = { recipe = spell, least = {}, most = {} }
  if line.output then due.least[line.output] = (before and before.least[line.output] or ns.Bags(line.output)) + line.yield end
  for _, i in ipairs(line.inputs) do due.most[i.id] = (before and before.most[i.id] or ns.Bags(i.id)) - i.qty end
end)
ns.On("UNIT_SPELLCAST_INTERRUPTED UNIT_SPELLCAST_FAILED", function(unit, _, spell)
  if unit == "player" and due and due.recipe == spell and not due.cast then due = nil end
end)
ns.On("BAG_UPDATE_DELAYED", settle)

local cooling -- the recipe made last: the game tells its cooldown a little later
ns.On("SPELL_UPDATE_COOLDOWN", function()
  ns.Sources.RefreshCooldown(cooling)
end)

-- Counts one craft of a line, at what its materials really cost.
local function made(l, order)
  ns.Settle()
  if order and order.delivery or l and ns.Deliveries.IsCraft(l) then ns.Deliveries.Began() else ns.Core.Began(order and order.plan) end
  local recipe = order and order.line or l
  local cost, spent = 0, 0 -- for the floor, never less than planned. spent: what we really paid
  for _, i in ipairs(recipe.inputs) do
    local paid = ns.char.paid[i.id]
    cost, spent = cost + i.qty * ns.Planner.MaterialCost(i.unit, paid), spent + i.qty * (paid or i.unit)
  end
  local unit = math.max(recipe.unitCost, cost / recipe.yield)
  if l then
    if ns.Planner.Made(l, unit) then M.Unfind(l) end
    if ns.Deliveries.IsCraft(l) then ns.Deliveries.SizeCrafts() end
  elseif recipe.output and not recipe.part then
    l = ns.LineFor(recipe, unit)
    ns.Planner.Returned(l, recipe.yield, recipe.yield)
    ns.Planner.Paid(l, unit)
  end
  if recipe.output then
    ns.Pay(recipe.output, spent / recipe.yield)
    ns.Brought(recipe.output, recipe.yield)
    ns.Log("crafted", { id = recipe.output, qty = recipe.yield })
  else ns.Ledger.Enchanted(ns.LineName(recipe), spent) end
  cooling = recipe.recipe
  ns.Refresh()
end

-- One successful cast is one craft.
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  if unit ~= "player" then return end
  local order = batch and batch.line.recipe == spell and batch
  if order then countBatch() end
  if order and order.target then ns.Sources.Enchanted(order.target, spell, order.had) end
  if order and order.delivery then return made(ns.Deliveries.IsCraft(order.line) and order.line or nil, order) end
  for _, l in ipairs(order and ns.Lines() or M.Lines()) do
    if l.recipe == spell and l.left > 0 and (not order or l.part == order.line.part) then return made(l, order) end
  end
  if order then made(nil, order) end
end)
-- After the craft is counted above.
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  if unit ~= "player" or not due or due.recipe ~= spell then return end
  due.cast = true
  settle()
end)
