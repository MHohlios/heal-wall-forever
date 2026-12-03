-- HealWall: one member's bar on a secure unit button the group header made.
-- Health and power values are secret in combat: they go straight to the status bars,
-- with no arithmetic or comparisons on them.
local _, ns = ...

local TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local GREY = { r = 0.5, g = 0.5, b = 0.5 }
local MANA_COLOR = { r = 0.0, g = 0.45, b = 1.0 }
local SMALL_ICON = 14     -- Renew and Weakened Soul, stacked at the left end
local MENDING_ICON = 18   -- Prayer of Mending, in its own spot
local DEBUFF_ICON = 16    -- up to 3 curable debuffs at the right end
local DEBUFF_SLOTS = 3
local INSET = 2

local UNIT_EVENTS = {
  "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER",
  "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_NAME_UPDATE", "UNIT_IN_RANGE_UPDATE",
}

local function UpdateHealth(bar)
  bar.Health:SetMinMaxValues(0, UnitHealthMax(bar.unit))
  bar.Health:SetValue(UnitHealth(bar.unit))
end

local function UpdateMana(bar)
  if not bar.showsMana then return end
  bar.Mana:SetMinMaxValues(0, UnitPowerMax(bar.unit, Enum.PowerType.Mana))
  bar.Mana:SetValue(UnitPower(bar.unit, Enum.PowerType.Mana))
end

-- Class color while alive and connected; grey with a label when dead or offline
local function UpdateStatus(bar)
  local unit = bar.unit
  local status = ns.UnitStatus(UnitIsConnected(unit), UnitIsDead(unit), UnitIsGhost(unit))
  local health = status and GREY or RAID_CLASS_COLORS[bar.classFile] or GREY
  local mana = status and GREY or MANA_COLOR
  bar.Health:SetStatusBarColor(health.r, health.g, health.b)
  bar.Mana:SetStatusBarColor(mana.r, mana.g, mana.b)
  bar.Status:SetText(status or "")
end

-- UnitInRange's answer is secret, so the fade is applied without reading it.
-- The player's own bar never fades: the game reports no range for yourself.
local function UpdateRange(bar)
  if bar.isPlayer then
    bar.Content:SetAlpha(1)
  else
    bar.Content:SetAlphaFromBoolean(UnitInRange(bar.unit), 1, ns.OUT_OF_RANGE_ALPHA)
  end
end

local function LayOutBars(bar)
  local healthHeight, manaHeight = ns.BarHeights(ns.BAR_HEIGHT, bar.showsMana)
  bar.Health:SetHeight(healthHeight)
  bar.Mana:SetHeight(manaHeight)
  bar.Mana:SetShown(bar.showsMana)
end

local function Refresh(bar)
  local unit = bar.unit
  if not unit then return end
  bar.classFile = select(2, UnitClass(unit))
  bar.showsMana = ns.ShowsManaBar(bar.classFile)
  -- Secret on addon-restricted maps, where the bar keeps what it last knew for this unit
  local isPlayer = UnitIsUnit(unit, "player")
  if not issecretvalue(isPlayer) then bar.isPlayer = isPlayer end
  LayOutBars(bar)
  bar.Name:SetText(UnitName(unit))
  UpdateHealth(bar)
  UpdateMana(bar)
  UpdateStatus(bar)
  UpdateRange(bar)
end
ns.RefreshBar = Refresh

local function OnEvent(bar, event)
  if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
    UpdateHealth(bar)
    UpdateStatus(bar)       -- dying and releasing arrive as health changes
  elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" then
    UpdateMana(bar)
  elseif event == "UNIT_IN_RANGE_UPDATE" then
    UpdateRange(bar)
  else
    Refresh(bar)
  end
end

-- The header sets "unit" as members join, leave or move, in combat too
local function OnAttributeChanged(bar, name, unit)
  if name ~= "unit" or unit == bar.unit then return end
  bar.unit = unit
  bar.isPlayer = nil   -- what the last unit was says nothing about this one
  bar:UnregisterAllEvents()
  if not unit then return end
  for _, event in ipairs(UNIT_EVENTS) do bar:RegisterUnitEvent(event, unit) end
  Refresh(bar)
end

local function NewStatusBar(parent)
  local statusBar = CreateFrame("StatusBar", nil, parent)
  statusBar:SetStatusBarTexture(TEXTURE)
  return statusBar
end

-- Empty frames marking where Milestone 3 puts its aura containers (decision 8). They
-- exist before combat so the containers can be built into them ahead of time.
local function ReserveAuraAreas(bar)
  local health = bar.Health
  local areas = {}

  areas.Renew = CreateFrame("Frame", nil, health)
  areas.Renew:SetSize(SMALL_ICON, SMALL_ICON)
  areas.Renew:SetPoint("TOPLEFT", INSET, -INSET)

  areas.WeakenedSoul = CreateFrame("Frame", nil, health)
  areas.WeakenedSoul:SetSize(SMALL_ICON, SMALL_ICON)
  areas.WeakenedSoul:SetPoint("TOPLEFT", areas.Renew, "BOTTOMLEFT", 0, -INSET)

  areas.PrayerOfMending = CreateFrame("Frame", nil, health)
  areas.PrayerOfMending:SetSize(MENDING_ICON, MENDING_ICON)
  areas.PrayerOfMending:SetPoint("LEFT", areas.Renew, "RIGHT", INSET, 0)
  areas.PrayerOfMending:SetPoint("TOP", 0, -INSET)

  areas.Debuffs = CreateFrame("Frame", nil, health)
  areas.Debuffs:SetSize(DEBUFF_SLOTS * DEBUFF_ICON + (DEBUFF_SLOTS - 1) * INSET, DEBUFF_ICON)
  areas.Debuffs:SetPoint("BOTTOMRIGHT", -INSET, INSET)

  bar.AuraAreas = areas
end

-- Builds the bar's visuals once, out of combat. Everything drawn sits in Content, a
-- plain frame, so fading for range never touches the protected button.
function ns.SetUpBar(bar)
  bar:RegisterForClicks("AnyUp")
  bar:SetAttribute("*type1", "target")

  local content = CreateFrame("Frame", nil, bar)
  content:SetAllPoints()
  bar.Content = content

  local background = content:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0.08, 0.08, 0.08, 0.85)

  bar.Health = NewStatusBar(content)
  bar.Health:SetPoint("TOPLEFT")
  bar.Health:SetPoint("TOPRIGHT")
  bar.Mana = NewStatusBar(content)
  bar.Mana:SetPoint("TOPLEFT", bar.Health, "BOTTOMLEFT")
  bar.Mana:SetPoint("TOPRIGHT", bar.Health, "BOTTOMRIGHT")

  ReserveAuraAreas(bar)

  local areas = bar.AuraAreas
  bar.Name = bar.Health:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bar.Name:SetPoint("TOPLEFT", areas.PrayerOfMending, "TOPRIGHT", INSET, 0)
  bar.Name:SetPoint("RIGHT", -INSET, 0)
  bar.Name:SetJustifyH("LEFT")
  bar.Name:SetWordWrap(false)

  bar.Status = bar.Health:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  bar.Status:SetPoint("BOTTOMLEFT", areas.PrayerOfMending, "BOTTOMRIGHT", INSET, -2 * INSET)
  bar.Status:SetPoint("RIGHT", areas.Debuffs, "LEFT", -INSET, 0)
  bar.Status:SetJustifyH("LEFT")

  bar:SetScript("OnAttributeChanged", OnAttributeChanged)
  bar:SetScript("OnEvent", OnEvent)
end
