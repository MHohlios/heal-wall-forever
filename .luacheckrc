-- HealWall runs in WoW's Lua 5.1 sandbox
std = "lua51"
exclude_files = { ".direnv/", "result/" }

-- Globals the addon defines or writes into
globals = {
  "HealWall",
  "HealWallDB",             -- SavedVariables
  "HealWallCharDB",         -- SavedVariablesPerCharacter
  "SLASH_HEALWALL1",
  "SlashCmdList",
  "StaticPopupDialogs",
}

-- WoW API the addon reads
read_globals = {
  "CreateFrame", "InCombatLockdown", "Settings", "UIParent", "Enum", "RAID_CLASS_COLORS",
  "UnitClass", "UnitName", "UnitExists", "UnitIsUnit", "UnitHealth", "UnitHealthMax", "UnitPower", "UnitPowerMax",
  "UnitIsConnected", "UnitIsDead", "UnitIsGhost", "UnitInRange", "UnitIsVisible", "issecretvalue",
  "UnitThreatSituation", "IsInRaid", "UnitInRaid", "GetRaidRosterInfo",
  "CreateUnitHealPredictionCalculator", "UnitGetDetailedHealPrediction",
  "C_SpellBook", "C_Spell", "C_StringUtil", "C_SpecializationInfo", "C_UnitAuras", "C_Secrets", "C_Timer",
  "GetTime", "RegisterStateDriver", "RegisterAttributeDriver",
  "AnchorUtil", "AuraContainerSortMethod", "AuraContainerSortDirection", "GameFontHighlightSmall",
  "StaticPopup_Show", "StaticPopup_Hide", "GetNumSpecGroups", "YES", "NO",
  "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown", "SetCursor",
  "Minimap", "GameTooltip", "GetCursorPosition", "CreateColor", "IsInGroup", "C_Item", "UnitLevel",
  "UISpecialFrames", "HideUIPanel", "SettingsPanel", "STANDARD_TEXT_FONT", "BreakUpLargeNumbers",
  "GameTooltipDefaultContainer", "GetRealZoneText", "C_Map", "UnitCreatureFamily", "UnitCreatureType",
}

files["spec/"] = { std = "+busted" }
