-- Creates the shared resizable window frame.
local _, ns = ...

ns.UI = { WIDTH = 440, NOTE_ICON = "Interface\\Icons\\INV_Misc_Note_01" }
ns.UI.open = { changes = true } -- the open sections of both windows. Only an automatically opened one closes when its step ends

-- A hidden window with a list, that can be resized. saved: where ns.db keeps its size.
function ns.UI.NewWindow(name, title, parent, template, saved)
  local window = CreateFrame("Frame", name, parent, template)
  window:Hide()
  local size = ns.db[saved] or { ns.UI.WIDTH, 344 }
  window:SetSize(math.max(ns.UI.WIDTH, size[1]), size[2])
  window:SetResizable(true)
  window:EnableMouse(true)
  window:SetTitle(title)
  ButtonFrameTemplate_HidePortrait(window)
  window.grip = CreateFrame("Button", nil, window, "PanelResizeButtonTemplate")
  window.grip:SetPoint("BOTTOMRIGHT", -4, 4)
  window.grip:Init(window, ns.UI.WIDTH, 240) -- the smallest size
  window.grip:SetOnResizeStoppedCallback(function() ns.db[saved] = { window:GetSize() } ns.UI.PlaceLog() end)
  ns.UI.CreateList(window)
  return window
end

function ns.UI.Text(owner, font, ...)
  local s = owner:CreateFontString(nil, "ARTWORK", font)
  s:SetPoint(...)
  return s
end
