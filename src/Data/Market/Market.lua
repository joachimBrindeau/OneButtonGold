-- Identifies the Auction House whose prices and sales we keep.
local _, ns = ...

-- The Auction House is shared by all realms with the same rules, one for each faction. The game has no name for it.
ns.On("PLAYER_LOGIN", function()
  local function rule(name) return C_GameRules.IsGameRuleActive(Enum.GameRule[name]) end
  local pvp, rp = rule("PvPRuleset"), rule("RPRuleset")
  local rules = pvp and rp and "RPPvP" or pvp and "PvP" or rp and "RP" or rule("HardcoreRuleset") and "HC" or "PvE"
  ns.market = rules .. " " .. UnitFactionGroup("player")
  for _, saved in ipairs({ ns.db.prices, ns.db.sales }) do saved[ns.market] = saved[ns.market] or {} end
end)
