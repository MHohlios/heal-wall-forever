-- HealWall runs in WoW's Lua 5.1 sandbox
std = "lua51"
exclude_files = { ".direnv/", "result/" }

-- Globals the addon defines or writes into
globals = {
  "HealWall",
  "HealWallDB",             -- SavedVariables
  "HealWallCharDB",         -- SavedVariablesPerCharacter
}

-- WoW API the addon reads
read_globals = {
  "CreateFrame",
}

files["spec/"] = { std = "+busted" }
