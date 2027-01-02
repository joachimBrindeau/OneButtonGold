-- Formats item names, money, or messages for the player.
local _, ns = ...

function ns.Say(text) print(NORMAL_FONT_COLOR:WrapTextInColorCode("One Button Gold:") .. " " .. text) end
ns.LOADING = "Loading..."

ns.KnownName = ns.Fact(function(id) return C_Item.GetItemNameByID(id) end) -- nil while it loads
function ns.Name(id)
  local name = ns.KnownName(id)
  if name then return name end
  return ns.AskItem(id) and ns.LOADING or "item " .. id
end

-- An amount of an item, for the button and the chat. qty: a number, or a text such as "2 of 5".
function ns.Goods(qty, id) return qty .. " " .. ns.Name(id) end
-- How far something is: "2 of 5". The only way to word it.
function ns.Of(done, all) return ("%d of %d"):format(done, all) end
-- Which of several this is. Nil for the only one, as that tells nothing.
function ns.Turn(at, all) return (all or 1) > 1 and ns.Of(at, all) or nil end
function ns.ItemProgress(item)
  local done = item.done or item.bags and item.bags + item.mail
  return done and ns.Of(done, done + item.qty)
end
-- A number of things: "1 item", "2 items".
function ns.Many(n, what) return n .. " " .. what .. (n == 1 and "" or "s") end
function ns.Money(copper) return GetMoneyString(Round(copper), true) end
-- Coppers say nothing in a sum of gold, nor silver in a hundred.
function ns.Rounded(copper)
  local unit = copper >= 1000000 and 10000 or copper >= 10000 and 100 or 1
  return ns.Money(Round(copper / unit) * unit)
end

-- Money gained is green, money lost is red.
function ns.Signed(copper, money)
  return copper < 0 and RED_FONT_COLOR:WrapTextInColorCode("-" .. money(-copper)) or GREEN_FONT_COLOR:WrapTextInColorCode("+" .. money(copper))
end

-- How long something takes, in the words of the game. detail: "rough" for only its largest unit, "exact" for seconds too when it
-- is less than a minute. Else a minute at least.
function ns.Duration(seconds, detail)
  if detail == "exact" and seconds < 60 then return SecondsToTime(seconds, false, false, 2, true) end
  local rough = detail == "rough"
  return SecondsToTime(math.max(rough and 90 or 60, seconds), true, false, rough and 1 or 2)
end
