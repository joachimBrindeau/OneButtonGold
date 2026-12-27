-- Formats item names, money, or messages for the player.
local _, ns = ...

function ns.Say(text) print(NORMAL_FONT_COLOR:WrapTextInColorCode("Next Gold:") .. " " .. text) end
ns.LOADING = "Loading..."

local names = {} -- names the game had not loaded yet: true while we wait, false once it has answered
function ns.Name(id)
  local name = C_Item.GetItemNameByID(id)
  if name then return name end
  if names[id] == nil then names[id] = true C_Item.RequestLoadItemDataByID(id) end
  return names[id] and ns.LOADING or "item " .. id
end
function ns.Money(copper) return GetMoneyString(math.floor(copper + 0.5), true) end

-- Names arrive one by one, and for other addons too: show ours together, on the next frame.
local arriving
ns.On("ITEM_DATA_LOAD_RESULT", function(id)
  if not names[id] then return end
  names[id] = false
  ns.logged = ns.logged + 1
  if not arriving then arriving = true C_Timer.After(0, function() arriving = nil ns.Refresh() end) end
end)
