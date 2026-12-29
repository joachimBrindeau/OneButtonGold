-- Formats item names, money, or messages for the player.
local _, ns = ...

function ns.Say(text) print(NORMAL_FONT_COLOR:WrapTextInColorCode("One Button Gold:") .. " " .. text) end
ns.LOADING = "Loading..."

local names = {} -- names the game had not loaded yet: true while we wait, false once it has answered
function ns.Name(id)
  local name = C_Item.GetItemNameByID(id)
  if name then return name end
  if names[id] == nil then names[id] = true C_Item.RequestLoadItemDataByID(id) end
  return names[id] and ns.LOADING or "item " .. id
end

-- An amount of an item, for the button and the chat. qty: a number, or a text such as "2 of 5".
function ns.Goods(qty, id) return qty .. " " .. ns.Name(id) end
function ns.ItemProgress(item)
  local done = item.done or item.bags and item.bags + item.mail
  return done and ("%d of %d"):format(done, done + item.qty)
end
-- A number of things: "1 item", "2 items".
function ns.Many(n, what) return n .. " " .. what .. (n == 1 and "" or "s") end
function ns.Money(copper) return GetMoneyString(math.floor(copper + 0.5), true) end
-- Coppers say nothing in a sum of gold, nor silver in a hundred.
function ns.Rounded(copper)
  local unit = copper >= 1000000 and 10000 or copper >= 10000 and 100 or 1
  return ns.Money(math.floor(copper / unit + 0.5) * unit)
end

-- Money gained is green, money lost is red.
function ns.Signed(copper, money)
  return copper < 0 and RED_FONT_COLOR:WrapTextInColorCode("-" .. money(-copper)) or GREEN_FONT_COLOR:WrapTextInColorCode("+" .. money(copper))
end

-- Names arrive one by one, and for other addons too: show ours together, on the next frame.
local showNames = ns.Once(function() ns.Refresh() end)
ns.On("ITEM_DATA_LOAD_RESULT", function(id)
  if not names[id] then return end
  names[id] = false
  ns.logged = ns.logged + 1
  showNames()
end)

-- How long something takes, in the words of the game. rough: only its largest unit.
function ns.Duration(seconds, rough) return SecondsToTime(math.max(rough and 90 or 60, seconds), true, false, rough and 1 or 2) end
