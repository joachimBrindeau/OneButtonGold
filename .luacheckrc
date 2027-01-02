std = "lua51"
max_line_length = 170 -- so that fewer lines means less code, not longer lines
exclude_files = { ".release", ".lua", ".luarocks" } -- CI installs Lua in the last two

-- Globals the addon sets or changes.
globals = {
  "BINDING_NAME_ONEBUTTONGOLD_NEXT", "BINDING_NAME_ONEBUTTONGOLD_TOGGLE", "OneButtonGoldAnswer", "OneButtonGoldCharDB", "OneButtonGoldDB",
  "OneButtonGold_Next", "OneButtonGold_Toggle", "SLASH_ONEBUTTONGOLD1", "SLASH_ONEBUTTONGOLD2", "SlashCmdList",
}

-- Game and addon globals the addon reads. A name missing here is a typo, or a new call to add.
read_globals = {
  "ACCEPT", "Accumulate", "CONTINUE", "COMPLETE_QUEST", "CountTable", "tFilter",
  "C_DateAndTime", "C_TaskQuest", "GetLootSlotType", "GetLootSourceInfo", "GetNumLootItems", "GetNumQuestLogRewards", "GetQuestLogRewardInfo", "GetQuestLogRewardMoney", "HaveQuestRewardData",
  "C_QuestOffer", "GetMerchantItemCostInfo", "GetNumQuestCurrencies", "GetNumQuestItems", "GetQuestItemInfo", "GetQuestItemLink",
  "CallErrorHandler", "CopyTable", "GetOrCreateTableEntry", "C_AddOnProfiler", "EventRegistry", "GetAddOnMemoryUsage", "UpdateAddOnMemoryUsage",
  "PutItemInBag", "ATTC", "ATTACHMENTS_MAX_RECEIVE", "AUCTION_EXPIRED_MAIL_SUBJECT", "AUCTION_REMOVED_MAIL_SUBJECT",
  "AuctionHouseFrame", "AuctionHouseFrameDisplayMode", "AuctionHouseUtil", "AutoLootMailItem", "bit", "ButtonFrameTemplate_HidePortrait",
  "BuyMerchantItem", "BuyTrainerService", "C_AddOns", "EventUtil", "C_AuctionHouse", "C_Log", "C_Bank", "C_Container", "C_CurrencyInfo", "C_GameRules", "C_GossipInfo", "C_Item", "C_Mail",
  "C_Map", "C_MerchantFrame", "C_Ping", "C_PlayerInteractionManager", "C_QuestLog", "C_Reputation", "C_Spell",
  "C_SpellBook", "C_SuperTrack", "C_Timer", "C_TooltipInfo", "C_TradeSkillUI", "C_Trainer", "CalculateDistance", "CANCEL", "ClearCursor", "ClearOverrideBindings", "debugprofilestop", "DIFFICULT_DIFFICULTY_COLOR", "EASY_DIFFICULTY_COLOR", "FAIR_DIFFICULTY_COLOR",
  "ColorManager", "CONTAINER_SLOTS", "CreateDataProvider", "CreateFrame", "CreateScrollBoxLinearView", "CreateScrollBoxListLinearView", "CreateSimpleTextureMarkup", "FormatPercentageRounded", "BASE_MOVEMENT_SPEED", "HIGHLIGHT_FONT_COLOR", "Round", "CreateVector2D", "date",
  "Enum", "ERR_BAG_FULL", "ERR_INV_FULL", "ERR_ITEM_MAX_COUNT", "ERR_NEWTAXIPATH", "ERR_NOT_ENOUGH_MONEY", "ERR_PURCHASE_LEVEL_TOO_LOW",
  "FlashClientIcon", "FormatShortDate", "FrameTemplate_SetButtonBarHeight", "GameFontDisable", "GameFontHighlight",
  "GameFontNormal", "GameTime_GetFormattedTime", "GameTooltip", "GENERAL", "NONE",
  "GameTooltip_AddBlankLineToTooltip", "GameTooltip_AddDisabledLine", "GameTooltip_AddErrorLine",
  "GameTooltip_AddInstructionLine", "GameTooltip_AddNormalLine", "GameTooltip_Hide", "GameTooltip_SetTitle", "GetBindingAction", "GetBindingKey", "GetBindingName", "GetBindingText",
  "CreateKeyChordStringUsingMetaKeyState", "GetConvertedKeyOrButton", "GetCurrentBindingSet", "GetCVarBool", "GetCurrentKeyBoardFocus", "IsKeyPressIgnoredForBinding", "NOT_BOUND", "SaveBindings", "SetBinding",
  "GetInboxHeaderInfo", "GetInboxInvoiceInfo", "GetInboxItem", "GetInboxNumItems", "GetKeysArray", "GetLibQuestieDB", "GetLocale",
  "ForeverDB", "ForeverDBAPI", "GetBuybackItemInfo", "GetMerchantFilter", "GetMerchantItemCostItem", "GetMerchantItemID", "GetMerchantItemMaxStack", "GetMerchantNumItems", "GetMoney", "GetMoneyString", "MAX_ITEM_COST",
  "GetNumTrainerServices", "GetProfessionInfo", "GetProfessions", "GetSpellBaseCooldown", "GetTrainerServiceAbilityReq", "GetTrainerServiceCost",
  "GetTrainerServiceInfo", "GetTrainerServiceNumAbilityReq", "GetTrainerServiceSkillReq", "GetTrainerServiceStepIndex", "GREEN_FONT_COLOR", "HandleModifiedItemClick",
  "HasNewMail", "HONOR_TODAY", "HONOR_YESTERDAY", "DONE", "SETTINGS", "SECONDS_PER_HOUR", "SECONDS_PER_DAY", "hooksecurefunc", "InCombatLockdown", "IsPlayerMoving", "IsModifiedClick", "IsShiftKeyDown",
  "issecretvalue", "ItemLocation", "ITEM_SPELL_KNOWN", "ITEMS", "LE_LOOT_FILTER_ALL", "MailFrame", "MenuUtil", "MerchantFrame", "Minimap", "MoneyFrame_SetType", "MoneyInputFrame_GetCopper",
  "MoneyInputFrame_ResetMoney", "MoneyInputFrame_SetCopper", "MoneyInputFrame_SetNextFocus", "MoneyInputFrame_SetPreviousFocus", "NORMAL_FONT_COLOR", "NUM_BAG_SLOTS",
  "NUM_TOTAL_EQUIPPED_BAG_SLOTS", "PlaySound", "PlaySoundFile", "Polestar", "ProfessionsFrame", "QuestieLoader", "RED_FONT_COLOR", "SAVE",
  "ScrollBoxConstants", "ScrollUtil", "SecondsToTime", "securecallfunction", "SetMerchantFilter", "SetOverrideBinding", "SetOverrideBindingClick", "SetTrainerServiceTypeFilter",
  "ShortestPathForever", "SLASH_PING1", "SOUNDKIT", "SquareButton_SetIcon", "StaticPopup_FindVisible", "StopSound", "strsplit", "time",
  "tAppendAll", "tCompare", "tContains", "tFilter", "GetValueOrCallFunction", "tinsert", "TomTom", "TSM_API", "UiMapPoint", "UIParent", "UISpecialFrames", "UnitCastingInfo", "UnitExists",
  "UnitClass", "UnitFactionGroup", "UnitGUID", "UnitLevel", "UnitName", "UnitPosition", "UnitRace",
  "GetNumQuestChoices", "GetQuestID", "GetQuestMoneyToGet", "GetTime", "GetTimePreciseSec", "GetTitleText", "IsQuestCompletable", "QuestFrameDetailPanel",
  "QuestFrameProgressPanel", "QuestFrameRewardPanel", "QuestProgressCompleteButton_OnClick", "QuestRewardCompleteButton_OnClick",
  "QuestDetailAcceptButton_OnClick",
}

-- The tests replace the game's globals and reuse short names.
files["tests"] = { max_line_length = false, ignore = { "1", "212", "421", "431" } }
