-- HealWall: namespace, saved tables and the after-combat queue
local ADDON, ns = ...
HealWall = ns

-- x and y place the display's top-left corner, measured from the screen's bottom-left.
-- minimapAngle places the minimap button, in degrees anticlockwise from the right.
-- raidSide puts the raid's other groups "right" or "left" of my group.
-- smallRaidLayout shows the other groups of a raid of up to 10 players compact beside my big
-- group, "mine", as big, "both", or every group compact with mine first, "small";
-- bigRaidLayout does the same in bigger raids, "mine", "all" or "small".
-- buffButtonSize makes the buff buttons "large", as wide as a bar, or "small", one icon.
-- clickTooltipPlace puts the click tooltip "beside" the display, or at the game's "default"
-- tooltip spot.
-- curableDebuffLook shows a curable debuff as an "edge" round the health bar, or as the
-- "bar", the health fill in its type color.
-- settingsLeft and settingsTop place the settings window once it's dragged; until then it
-- opens in the middle of the screen.
ns.ACCOUNT_DEFAULTS = {
  version = 1, locked = false, scale = 1, x = 40, y = 600, clickTooltip = true, minimapAngle = 225,
  raidSide = "right", buffButtonSize = "large", clickTooltipPlace = "beside",
  smallRaidLayout = "mine", bigRaidLayout = "mine", curableDebuffLook = "edge",
}
ns.CHARACTER_DEFAULTS = { version = 1, prayerWhen = "three" }

-- The saved table, or a new one, with each missing key filled from defaults.
-- Values already saved are kept.
function ns.ApplyDefaults(saved, defaults)
  saved = saved or {}
  for key, value in pairs(defaults) do
    if saved[key] == nil then saved[key] = value end
  end
  return saved
end

-- Secure frames can't change in combat. Runs fn now, or once combat ends; a later call
-- with the same key replaces an earlier one still waiting.
local waiting = {}
function ns.WhenOutOfCombat(key, fn)
  if InCombatLockdown() then
    waiting[key] = fn
  else
    fn()
  end
end

local function RunWaiting()
  for key, fn in pairs(waiting) do
    waiting[key] = nil
    fn()
  end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:SetScript("OnEvent", function(self, event, name)
  if event == "ADDON_LOADED" then
    if name ~= ADDON then return end
    HealWallDB = ns.ApplyDefaults(HealWallDB, ns.ACCOUNT_DEFAULTS)
    HealWallCharDB = ns.ApplyDefaults(HealWallCharDB, ns.CHARACTER_DEFAULTS)
    self:UnregisterEvent("ADDON_LOADED")
  elseif event == "PLAYER_LOGIN" then
    ns.SetUpClicks()
    ns.WhenOutOfCombat("build", ns.CreateDisplay)
    ns.CreateSettings()
    ns.CreateMinimapButton()
  else
    RunWaiting()
  end
end)
