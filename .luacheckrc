std = "lua51"
max_line_length = 170 -- so that fewer lines means less code, not longer lines
exclude_files = { ".release", ".lua", ".luarocks" } -- CI installs Lua in the last two

-- Globals the addon sets or changes.
globals = {
  "BINDING_NAME_NEXTGOLD_NEXT", "BINDING_NAME_NEXTGOLD_TOGGLE", "NextGoldCharDB", "NextGoldDB",
  "NextGold_Next", "NextGold_Toggle", "SLASH_NEXTGOLD1", "SLASH_NEXTGOLD2", "SlashCmdList",
  "StaticPopupDialogs",
}

-- Game and addon globals the addon reads. A name missing here is a typo, or a new call to add.
read_globals = {
  "ATTACHMENTS_MAX_RECEIVE", "AUCTIONATOR_SAVEDVARS", "AUCTION_EXPIRED_MAIL_SUBJECT",
  "AUCTION_REMOVED_MAIL_SUBJECT", "AuctionHouseFrame", "Auctionator", "AutoLootMailItem",
  "ButtonFrameTemplate_HidePortrait", "BuyMerchantItem", "CANCEL", "C_AuctionHouse", "C_Container", "C_Item",
  "C_Mail", "C_Map", "C_MerchantFrame", "C_Spell", "C_SpellBook", "C_SuperTrack", "C_Timer", "C_TooltipInfo",
  "C_TradeSkillUI", "ClearOverrideBindings", "CreateKeyChordStringUsingMetaKeyState", "ColorManager", "CreateDataProvider", "CreateFrame",
  "CreateScrollBoxListLinearView", "CreateVector2D", "ERR_BAG_FULL", "ERR_INV_FULL", "ERR_ITEM_MAX_COUNT",
  "ERR_NOT_ENOUGH_MONEY", "ERR_PURCHASE_LEVEL_TOO_LOW", "Enum", "FlashClientIcon", "FormatShortDate", "GREEN_FONT_COLOR", "GameFontDisable", "GameFontHighlight",
  "GameFontHighlightSmall", "GameFontNormal", "GameFontNormalSmall", "GameTooltip",
  "GameTooltip_AddBlankLineToTooltip", "GameTooltip_AddDisabledLine", "GameTooltip_AddErrorLine",
  "GameTooltip_AddInstructionLine", "GameTooltip_AddNormalLine", "GameTooltip_Hide", "GameTime_GetFormattedTime", "GetBindingAction", "GetBindingKey", "GetBindingName",
  "GetBindingText", "GetCurrentBindingSet", "GetInboxHeaderInfo", "GetInboxInvoiceInfo", "GetInboxItem", "GetInboxNumItems",
  "GetLibQuestieDB", "GetMerchantItemID", "GetMerchantItemMaxStack", "GetMerchantNumItems", "GetMoney",
  "GetMoneyString", "GetProfessionInfo", "GetProfessions", "GetSpellBaseCooldown", "HandleModifiedItemClick",
  "HONOR_TODAY", "HONOR_YESTERDAY", "HasNewMail", "InCombatLockdown", "IsKeyPressIgnoredForBinding", "IsModifiedClick", "ItemLocation", "MailFrame", "MenuUtil",
  "MerchantFrame", "MoneyInputFrame_GetCopper", "MoneyInputFrame_ResetMoney", "MoneyInputFrame_SetCopper",
  "NORMAL_FONT_COLOR", "NUM_BAG_SLOTS", "NUM_TOTAL_EQUIPPED_BAG_SLOTS", "PlaySound", "Polestar", "ProfessionsFrame",
  "QuestieLoader", "RED_FONT_COLOR", "SOUNDKIT", "SaveBindings", "ScrollBoxConstants", "ScrollUtil", "SecondsToTime", "ShortestPathForever",
  "SetBinding", "SetOverrideBinding", "SetOverrideBindingClick", "StaticPopup_Show", "TSM_API", "TomTom", "UIParent", "UISpecialFrames", "UiMapPoint",
  "UnitCastingInfo", "UnitFactionGroup", "UnitGUID", "UnitName", "UnitPosition", "bit", "date", "hooksecurefunc", "issecretvalue", "strsplit", "time",
  "tinsert",
}

-- The tests replace the game's globals and reuse short names.
files["tests"] = { max_line_length = false, ignore = { "1", "212", "421", "431" } }
