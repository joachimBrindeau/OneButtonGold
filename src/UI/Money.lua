-- Formats amounts for display.
local _, ns = ...

-- Coppers say nothing in a sum of gold, nor silver in a hundred.
function ns.UI.Rounded(copper)
  local unit = copper >= 1000000 and 10000 or copper >= 10000 and 100 or 1
  return ns.Money(math.floor(copper / unit + 0.5) * unit)
end

-- Money gained is green, money lost is red.
function ns.UI.Signed(copper, money)
  return copper < 0 and RED_FONT_COLOR:WrapTextInColorCode("-" .. money(-copper)) or GREEN_FONT_COLOR:WrapTextInColorCode("+" .. money(copper))
end
