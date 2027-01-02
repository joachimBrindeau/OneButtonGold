-- Builds the shared window buttons.
local _, ns = ...

-- Holds the label of a button between two edges: the game then cuts it with dots at any size.
-- Without the anchor the game gave it, which would keep it from following the edges.
function ns.UI.OneLine(button, justify)
  local label = button:GetFontString()
  label:ClearAllPoints()
  label:SetJustifyH(justify)
  label:SetWordWrap(false)
  return label
end

function ns.UI.SecureButton(name, template)
  local b = CreateFrame("Button", name, UIParent, template)
  b:Hide()
  b:SetFrameStrata("DIALOG")
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("useOnKeyDown", false) -- once per click, on release
  return b
end

-- The title of a tooltip, and what it is about.
function ns.UI.Describe(tooltip, title, about)
  GameTooltip_SetTitle(tooltip, title)
  if about then GameTooltip_AddNormalLine(tooltip, about) end
end
-- One tooltip for all buttons. Each part is fixed text, or a function that tells what holds now.
function ns.UI.Explain(button, title, hint, about)
  local parts = { title = title, hint = hint, about = about }
  local function told(part) return GetValueOrCallFunction(parts, part) end
  button:SetMotionScriptsWhileDisabled(true)
  button:SetScript("OnEnter", function()
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    ns.UI.Describe(GameTooltip, told("title"), told("about"))
    local instruction = told("hint")
    if instruction then GameTooltip_AddInstructionLine(GameTooltip, instruction) end
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", GameTooltip_Hide)
end

-- An icon at the top right of a window, x from its edge. art: an atlas, or the path of a texture.
function ns.UI.IconButton(owner, x, art, run, ...)
  local button = CreateFrame("Button", nil, owner)
  button:SetSize(16, 16)
  button:SetPoint("TOPRIGHT", x, -34)
  ns.UI.Explain(button, ...)
  local kind = art:find("\\", 1, true) and "Texture" or "Atlas"
  button["SetNormal" .. kind](button, art)
  button["SetHighlight" .. kind](button, art, "ADD")
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", run)
  return button
end
