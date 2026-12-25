-- lua tests/ui.lua : runs UI.lua against simulated frames. Layout still needs the real client.
local function eq(a, b, what) if a ~= b then error(("%s: expected %s, got %s"):format(what, tostring(b), tostring(a)), 2) end end
local rows, init, menu = {}, nil, {}

-- Only these methods exist: a misspelled one fails the test.
local plain = { "SetSize", "SetHeight", "SetPoint", "ClearAllPoints", "SetFrameStrata", "SetClampedToScreen", "SetMovable",
  "EnableMouse", "RegisterForDrag", "StartMoving", "StopMovingOrSizing", "SetTitle", "SetAutoFocus", "SetNumeric",
  "SetMaxLetters", "SetJustifyH", "SetWordWrap", "SetHighlightTexture", "RegisterForClicks", "SetTexture", "SetFontObject" }
local M = {}
for _, m in ipairs(plain) do M[m] = function() end end
local function new() return setmetatable({ shown = true, scripts = {} }, { __index = M }) end
function M:SetScript(e, f) self.scripts[e] = f end
function M:Show() if not self.shown then self.shown = true if self.scripts.OnShow then self.scripts.OnShow(self) end end end
function M:Hide() self.shown = false end
function M:SetShown(s) if s then self:Show() else self:Hide() end end
function M:IsShown() return self.shown end
function M:SetText(t) self.text = t end
function M:SetEnabled(e) self.enabled = e end
function M:SetNumber(n) self.number = n end
function M:GetNumber() return self.number or 0 end
function M:HasFocus() return self.focus end
function M:ClearFocus() self.focus = nil end
function M:CreateFontString() return new() end
function M:CreateTexture() return new() end
function M:SetDataProvider(p) rows = p for _, d in ipairs(p) do local r = new() init(r, d) init(r, d) d.row = r end end

CreateFrame = function() local f = new() f.Inset = new() return f end
UIParent, UISpecialFrames, SlashCmdList, tinsert = new(), {}, {}, table.insert
ButtonFrameTemplate_HidePortrait, GameTooltip_Hide = function() end, function() end
CreateDataProvider = function(t) return t end
ScrollBoxConstants = { RetainScrollPosition = true }
ScrollUtil = { InitScrollBoxListWithScrollBar = function() end }
CreateScrollBoxListLinearView = function() return { SetElementExtent = function() end, SetElementInitializer = function(_, _, f) init = f end } end
SecondsToTime = function(s) return s .. "s" end
C_Item = { GetItemIconByID = function() return 1 end }
GameTooltip = { lines = {}, SetOwner = function() end, SetItemByID = function() end, Show = function() end,
  AddLine = function(t, l) t.lines[#t.lines + 1] = l end, AddDoubleLine = function(t, l) t.lines[#t.lines + 1] = l end }
MenuUtil = { CreateContextMenu = function(_, f) f(nil, { CreateTitle = function() end, CreateButton = function(_, t, g) menu[t] = g end }) end }

local line = { unitCost = 1, price = 2, usual = 3, days = 6 }
local step, age, budget, ran, planned, skipped = { phase = "plan", text = "Make a plan" }, nil, 20000, 0, 0, nil
local lines, plan = {}, nil
local C = { Name = function(id) return "Item" .. id end, Money = function(c) return c .. "c" end, NextStep = function() return step end,
  Phases = function() return { { key = "buy", label = "Buy", items = { { id = 1, qty = 2, line = line } } }, { key = "post", label = "Post", items = {} } } end,
  PlanInfo = function() return plan end, ScanAge = function() return age end, Budget = function() return budget end,
  SetBudget = function(c) budget = c end, MakePlan = function() planned = planned + 1 end, Lines = function() return lines end,
  Run = function() ran = ran + 1 end, Skip = function(_, forever) skipped = forever and "never" or "once" end }
local ns = { Core = C }
assert(loadfile("UI.lua"))("NextGold", ns)
ns.UI.Refresh() -- before login: must be harmless
ns.UI.Create()

ns.UI.Dock(new()) eq(#rows, 0, "stays closed without a plan")
SlashCmdList.NEXTGOLD() eq(#rows, 2, "opens anywhere with no scan and no plan")
age, plan = 90000, { profit = 500 }
rows[1].row.scripts.OnClick(rows[1].row, "LeftButton") eq(#rows, 3, "a step expands")
rows[1].row.scripts.OnEnter(rows[1].row) eq(#GameTooltip.lines, 0, "no tooltip on a step")
rows[2].row.scripts.OnEnter(rows[2].row) assert(#GameTooltip.lines >= 5, "item tooltip explains the price")
rows[2].row.scripts.OnClick(rows[2].row, "RightButton") menu["Never suggest"]() eq(skipped, "never", "right-click menu")
NextGold_Next() eq(ran, 1, "key does the next step when open")
SlashCmdList.NEXTGOLD() NextGold_Next() eq(ran, 1, "key only opens the window when closed")
SlashCmdList.NEXTGOLD() lines, step = { line }, { phase = "buy", text = "Buy" }
rows = {} ns.UI.Dock(new()) assert(#rows > 0, "docks and opens when there is something to do")
print("ui tests passed")
