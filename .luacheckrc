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
}

-- WoW API the addon reads
read_globals = {
  "CreateFrame", "InCombatLockdown", "Settings", "UIParent", "Enum", "RAID_CLASS_COLORS",
  "UnitClass", "UnitName", "UnitExists", "UnitIsUnit", "UnitHealth", "UnitHealthMax", "UnitPower", "UnitPowerMax",
  "UnitIsConnected", "UnitIsDead", "UnitIsGhost", "UnitInRange", "UnitIsVisible", "issecretvalue",
  "UnitThreatSituation", "UnitIsCharmed", "IsInRaid", "UnitInRaid", "GetRaidRosterInfo", "UnitGroupRolesAssigned", "GetNumGroupMembers",
  "CreateUnitHealPredictionCalculator", "UnitGetDetailedHealPrediction",
  "C_SpellBook", "C_Spell", "C_StringUtil", "C_SpecializationInfo", "C_UnitAuras", "C_Secrets", "C_Timer",
  "GetTime", "RegisterStateDriver", "RegisterAttributeDriver",
  "AnchorUtil", "AuraContainerSortMethod", "AuraContainerSortDirection", "GameFontHighlightSmall",
  "GetNumSpecGroups",
  "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown", "SetCursor",
  "Minimap", "GameTooltip", "GetCursorPosition", "CreateColor", "IsInGroup", "C_Item", "UnitLevel",
  "UISpecialFrames", "HideUIPanel", "SettingsPanel", "STANDARD_TEXT_FONT", "BreakUpLargeNumbers",
  "GameTooltipDefaultContainer", "GetRealZoneText", "C_Map", "UnitCreatureFamily", "UnitCreatureType",
  "UnitPowerType", "UnitHealthPercent", "UnitPowerPercent", "CurveConstants", "hooksecurefunc",
  "C_AddOnProfiler", "PlaySound",
}

files["spec/"] = { std = "+busted" }
