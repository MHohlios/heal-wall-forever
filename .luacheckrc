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
  "UnitClass", "UnitName", "UnitIsUnit", "UnitHealth", "UnitHealthMax", "UnitPower", "UnitPowerMax",
  "UnitIsConnected", "UnitIsDead", "UnitIsGhost", "UnitInRange", "issecretvalue",
  "C_SpellBook", "C_Spell",
}

files["spec/"] = { std = "+busted" }

-- HealWallProbe, the throwaway Milestone 0 test addon
files["HealWallProbe/"] = {
  globals = {
    "HealWallProbeDB",        -- SavedVariables
    "SLASH_HWPROBE1",
    "SlashCmdList",
  },
  read_globals = {
    "AnchorUtil", "C_Secrets", "C_Timer", "C_UnitAuras", "Enum", "GetNumSubgroupMembers", "GetTime",
    "InCombatLockdown", "IsInGroup", "IsSpellKnown", "RegisterUnitWatch", "UIParent", "UISpecialFrames",
    "UnitClass", "UnitExists", "UnitGroupRolesAssigned", "UnitHealth", "UnitHealthMax",
    "issecretvalue", "time", "tinsert",
  },
}
