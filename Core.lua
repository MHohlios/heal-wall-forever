-- HealWall: namespace and saved tables
local ADDON, ns = ...
HealWall = ns

ns.ACCOUNT_DEFAULTS = { version = 1 }
ns.CHARACTER_DEFAULTS = { version = 1 }

-- The saved table, or a new one, with each missing key filled from defaults.
-- Values already saved are kept.
function ns.ApplyDefaults(saved, defaults)
  saved = saved or {}
  for key, value in pairs(defaults) do
    if saved[key] == nil then saved[key] = value end
  end
  return saved
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, _, name)
  if name ~= ADDON then return end
  HealWallDB = ns.ApplyDefaults(HealWallDB, ns.ACCOUNT_DEFAULTS)
  HealWallCharDB = ns.ApplyDefaults(HealWallCharDB, ns.CHARACTER_DEFAULTS)
  self:UnregisterEvent("ADDON_LOADED")
end)
