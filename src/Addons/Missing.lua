-- Lists the optional addons that are not there, for the setup and the plan.
local _, ns = ...

-- ForeverDB loads only when it is asked for, and is large: here we only look whether it could.
local function hasForeverDB() return ForeverDBAPI ~= nil or C_AddOns.IsAddOnLoadable("ForeverDB", nil, true) end

local ADDONS = { -- folder: when it is not the name
  { name = "QuestieDB", about = "Vendors and recipes", has = function() return (ns.HasQuestie()) end },
  { name = "Questie", about = "Mailboxes and auctioneers", has = function() return (select(2, ns.HasQuestie())) end },
  { name = "AllTheThings", about = "Where recipes come from", has = ns.HasAllTheThings },
  { name = "ForeverDB", about = "Drop chances", has = hasForeverDB },
  { name = "TradeSkillMaster", about = "What sells in your region", has = ns.HasTradeSkillMaster },
  { name = "Polestar or Shortest Path Forever", folder = "Polestar", about = "Travel times", has = function() return ns.RoutePlanner() ~= nil end },
  { name = "TomTom", about = "An arrow to the next stop", has = ns.HasTomTom },
}

-- { name, about, off } each. off: it is installed, but turned off or out of date.
function ns.MissingAddons()
  local out = {}
  for _, a in ipairs(ADDONS) do
    if not a.has() then out[#out + 1] = { name = a.name, about = a.about, off = C_AddOns.DoesAddOnExist(a.folder or a.name) } end
  end
  return out
end
