-- Creates the shared window and docks its side windows.
local _, ns = ...

ns.UI = { NEXT_BINDING = "ONEBUTTONGOLD_NEXT", GEAR_ATLAS = "questlog-icon-setting",
  NOTE_ICON = "Interface\\Icons\\INV_Misc_Note_01", TO_DO_ICON = "Interface\\RaidFrame\\ReadyCheck-Waiting" }

local sides = {}
local GAP = 4
local WIDTH = 440 -- the smallest, and the first

local function placeSides(main)
  if not main:IsShown() then return end
  local left, right = main:GetLeft(), main:GetRight()
  if not left or not right then return end
  local leftRoom, rightRoom = left - UIParent:GetLeft(), UIParent:GetRight() - right
  local leftUsed, rightUsed = 0, 0
  for _, side in ipairs(sides[main]) do
    local window = side.frame
    if window:IsShown() and side.docked and not side.moving and not window.grip:IsActive() then
      local space = window:GetWidth() + GAP
      -- Anchor to the main window itself, never to a sibling that may close.
      local atRight = space + rightUsed <= rightRoom
        or (space + leftUsed > leftRoom and rightUsed > 0 and leftUsed == 0)
      local own, other, offset = "RIGHT", "LEFT", -(leftUsed + GAP)
      if atRight then
        own, other, offset = "LEFT", "RIGHT", rightUsed + GAP
        rightUsed = rightUsed + space
      else
        leftUsed = leftUsed + space
      end
      window:ClearAllPoints()
      window:SetPoint("TOP" .. own, main, "TOP" .. other, offset, 0)
      if not ns.db[side.sizeKey] then window:SetPoint("BOTTOM" .. own, main, "BOTTOM" .. other, offset, 0) end
    end
  end
end

-- Starts hidden. sizeKey tells ns.db where to keep its size; the game remembers drag positions by name.
function ns.UI.NewWindow(name, title, sizeKey, options)
  options = options or {}
  local main = options.main
  local window = CreateFrame("Frame", name, UIParent, "ButtonFrameTemplate,ClickToDragTemplate")
  window:Hide()
  local size = ns.db[sizeKey] or { WIDTH, main and main:GetHeight() or 344 }
  window:SetSize(math.max(WIDTH, size[1]), size[2])
  window:SetResizable(true)
  window:EnableMouse(true)
  window:SetFrameStrata("HIGH")
  window:SetClampedToScreen(true)
  window:SetTitle(title)
  ButtonFrameTemplate_HidePortrait(window)
  if options.insetTop then
    local point, parent, edge, x = window.Inset:GetPointByName("TOPLEFT")
    window.Inset:SetPoint(point, parent, edge, x, -options.insetTop)
  end
  FrameTemplate_SetButtonBarHeight(window, options.insetBottom or 66)
  tinsert(UISpecialFrames, name)
  window.grip = CreateFrame("Button", nil, window, "PanelResizeButtonTemplate")
  window.grip:SetPoint("BOTTOMRIGHT", -4, 4)
  window.grip:Init(window, WIDTH, 240) -- the smallest size

  local side
  if main then
    side = { frame = window, sizeKey = sizeKey, docked = window:GetNumPoints() == 0 }
    tinsert(sides[main], side)
    window:SetDontSavePosition(side.docked)
    window:HookScript("OnDragStart", function() side.moving = true end)
  else
    sides[window] = {}
    if window:GetNumPoints() == 0 then window:SetPoint("RIGHT", -100, 0) end -- Blizzard's open at the left
  end
  local root = main or window
  window:HookScript("OnDragStop", function()
    if side then
      side.docked, side.moving = false, false
      window:SetDontSavePosition(false)
      window:SetUserPlaced(true)
    end
    placeSides(root)
  end)
  window.grip:SetOnResizeStoppedCallback(function()
    ns.db[sizeKey] = { window:GetSize() }
    if side and side.docked then window:SetUserPlaced(false) end -- StartSizing is not a drag to a new place
    placeSides(root)
  end)
  window:HookScript("OnShow", function()
    placeSides(root)
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
  end)
  window:HookScript("OnHide", function()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
    if side then placeSides(root)
    else for _, child in ipairs(sides[window]) do child.frame:Hide() end end
  end)
  if options.list then ns.UI.CreateList(window) end
  return window
end

-- What scrolls inside a window, and its bar. room: what stays free at the right for the bar, gap: the space before it.
function ns.UI.ScrollArea(window, template, room, gap)
  local area = CreateFrame("Frame", nil, window, template)
  area:SetPoint("TOPLEFT", window.Inset, 6, -5)
  area:SetPoint("BOTTOMRIGHT", window.Inset, -room, 5)
  local bar = CreateFrame("EventFrame", nil, window, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", area, "TOPRIGHT", gap, 0)
  bar:SetPoint("BOTTOMLEFT", area, "BOTTOMRIGHT", gap, 0)
  return area, bar
end

function ns.UI.Text(owner, font, ...)
  local s = owner:CreateFontString(nil, "ARTWORK", font)
  s:SetPoint(...)
  return s
end
