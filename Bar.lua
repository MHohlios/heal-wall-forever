-- HealWall: one member's or pet's bar on a secure unit button a group header made.
-- Health and power values are secret in combat: they go straight to the status bars,
-- with no arithmetic or comparisons on them.
local _, ns = ...

local TEXTURE = "Interface\\Buttons\\WHITE8x8"   -- flat, so the bars are solid colors
local GREY = { r = 0.5, g = 0.5, b = 0.5 }
local MANA_COLOR = { r = 0.184, g = 0.384, b = 0.722 }
local SMALL_ICON = 14     -- Renew and Weakened Soul, stacked at the left end
local MENDING_ICON = 16   -- Prayer of Mending, in its own spot
local DEBUFF_NAME_HEIGHT = 8
local OWNER_TEXT_SIZE = 8   -- a pet bar's owner name
local INSET = 2
local RENEW_MARK = 6        -- a compact bar's squares
local MENDING_MARK = 7
local SHIELD_MARK = 6
local WEAKENED_SOUL_MARK = 6
-- Two lines inside the lit edge: 14 pixels on a bar without mana, 12 above a mana strip,
-- where the lines' boxes overlap by 2
local COMPACT_TEXT_SIZE = 7
local COMPACT_EDGE_CLEARANCE = 3   -- the compact lit edge and its keyline
local LABEL_DROP = 2   -- lowers a big bar's labels from the Mending icon's top into the 4-pixel lit edge
-- The role letter after a player's name: dim white, a little smaller than the name
local ROLE_TEXT_SIZE, COMPACT_ROLE_TEXT_SIZE = 8, 6
local ROLE_GAP, COMPACT_ROLE_GAP = 4, 2
local ROLE_ALPHA = 0.55
local MY_HEAL_COLOR = { r = 0.2, g = 0.75, b = 0.45, a = 0.5 }
local OTHERS_HEAL_COLOR = { r = 0.15, g = 0.55, b = 0.35, a = 0.4 }
local MAX_INCOMING_HEAL_OVERFLOW = 1.05   -- incoming heals may run 5% of the bar past full, as Blizzard's
local LOWER_LEFT_VERTEX = 2    -- of a texture's four, for SetVertexOffset

-- Splits incoming heals into mine and others', clamped to the missing health plus the
-- overflow, so the secret amounts go straight to the bars with no arithmetic here
local healPrediction = CreateUnitHealPredictionCalculator()
healPrediction:SetIncomingHealClampMode(Enum.UnitIncomingHealClampMode.MissingHealth)
healPrediction:SetIncomingHealOverflowPercent(MAX_INCOMING_HEAL_OVERFLOW)

local UNIT_EVENTS = {
  "UNIT_HEALTH", "UNIT_MAXHEALTH",
  "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_NAME_UPDATE", "UNIT_IN_RANGE_UPDATE", "UNIT_HEAL_PREDICTION",
  "UNIT_THREAT_SITUATION_UPDATE",
}
-- Only for bars that show mana, which depends on the unit's class
local POWER_EVENTS = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER" }

-- Each heal layer spans the whole health range, so its fill is to scale with the health fill
local function UpdateMaxHealth(bar)
  local maxHealth = UnitHealthMax(bar.unit)
  bar.Health:SetMinMaxValues(0, maxHealth)
  bar.MyHeals:SetMinMaxValues(0, maxHealth)
  bar.OthersHeals:SetMinMaxValues(0, maxHealth)
end

local function UpdateHealth(bar)
  bar.Health:SetValue(UnitHealth(bar.unit))
end

local function UpdateHealPrediction(bar)
  UnitGetDetailedHealPrediction(bar.unit, "player", healPrediction)
  local _, mine, others = healPrediction:GetIncomingHeals()
  bar.MyHeals:SetValue(mine)
  bar.OthersHeals:SetValue(others)
end

local function UpdateMana(bar)
  bar.Mana:SetValue(UnitPower(bar.unit, Enum.PowerType.Mana))
end

local function UpdateMaxMana(bar)
  bar.Mana:SetMinMaxValues(0, UnitPowerMax(bar.unit, Enum.PowerType.Mana))
  UpdateMana(bar)
end

local function RegisterPowerEvents(bar)
  for _, event in ipairs(POWER_EVENTS) do
    if bar.showsMana then bar:RegisterUnitEvent(event, bar.unit) else bar:UnregisterEvent(event) end
  end
end

-- Aggro is status 2 or 3, tanking; 1 is only high threat. The corner is a status bar from
-- 1 to 2, so the game fills it or not without a comparison here: the status may be secret.
local function UpdateAggro(bar)
  local status = UnitThreatSituation(bar.unit)
  -- nil means no monster has them on its threat list; a secret can't even be tested
  if not issecretvalue(status) then status = status or 0 end
  bar.Aggro:SetValue(status)
end

-- D13: whether a player is charmed may be secret, so the game sets the mark's alpha from it.
-- A pet's bar has no mark.
local function UpdateCharm(bar)
  if bar.isPet then return end
  local charmed = UnitIsCharmed(bar.unit)
  bar.Charm:SetAlphaFromBoolean(charmed, 1, 0)
  bar.CharmTag:SetAlphaFromBoolean(charmed, 1, 0)
end

local function ReadStatus(bar)
  local unit = bar.unit
  return ns.UnitStatus(UnitIsConnected(unit), UnitIsDead(unit), UnitIsGhost(unit))
end

-- Class color while alive and connected; grey with a label when dead or offline
local function PaintStatus(bar)
  local status = bar.status
  local health = status and GREY or bar.healthColor
  local mana = status and GREY or MANA_COLOR
  bar.Health:SetStatusBarColor(health.r, health.g, health.b)
  bar.Mana:SetStatusBarColor(mana.r, mana.g, mana.b)
  bar.Status:SetText(status or "")
end

-- Repaints only when the unit dies, releases, revives or goes on or offline
local function UpdateStatus(bar)
  local status = ReadStatus(bar)
  if status == bar.status then return end
  bar.status = status
  PaintStatus(bar)
  ns.BuffsChanged(bar)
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
  local healthHeight, manaHeight = ns.BarHeights(bar.parts.height, bar.showsMana)
  bar.Health:SetHeight(healthHeight)
  bar.Mana:SetHeight(manaHeight)
  bar.Mana:SetShown(bar.showsMana)
end

local function Known(value)
  if issecretvalue(value) then return nil end
  return value
end

-- The member's role, nil for none or while the game keeps it secret. The Main Tank mark
-- comes from the raid roster, as Blizzard's raid frames read it (UnitFrameUtil.lua).
local function ReadRole(unit)
  local raidIndex = Known(UnitInRaid(unit))
  local raidRole = raidIndex and Known((select(10, GetRaidRosterInfo(raidIndex))))
  return ns.GroupRole(Known(UnitGroupRolesAssigned(unit)), raidRole)
end

-- With a role letter, the name is as wide as its text, up to the room the letter leaves,
-- so a long name is cut short and the letter, right after it, stays whole. A secret name
-- can't be measured, so it takes all that room, the letter at its end.
local function FitNameBeforeTag(bar, name)
  local width = bar.nameRoom - bar.roleRoom
  local textWidth = not issecretvalue(name) and Known(bar.Name:GetUnboundedStringWidth())
  if textWidth then width = math.min(textWidth, width) end
  bar.Name:SetWidth(width)
end

-- A player's role, read afresh: roles changed, or the token holds someone else. Without
-- a letter the name has all its room.
local function UpdateRole(bar)
  if bar.isPet or not bar.unit then return end
  bar.role = ReadRole(bar.unit)
  local tag = ns.RoleTag(bar.role)
  bar.Role:SetText(tag)
  if tag then FitNameBeforeTag(bar, UnitName(bar.unit)) else bar.Name:SetWidth(bar.nameRoom) end
end
ns.UpdateBarRole = UpdateRole

-- Who the unit is: its class, colors, mana bar and name
local function UpdateIdentity(bar)
  local unit = bar.unit
  -- A pet takes its owner's muted class color, softened, and has no mana bar
  local owner = bar.isPet and ns.PetOwnerUnit(unit) or unit
  bar.classFile = select(2, UnitClass(owner))
  local classColor = RAID_CLASS_COLORS[bar.classFile]
  local color = classColor and ns.MutedColor(classColor) or GREY
  bar.healthColor = bar.isPet and ns.SofterColor(color) or color
  bar.showsMana = not bar.isPet and ns.ShowsManaBar(bar.classFile)
  RegisterPowerEvents(bar)
  -- Secret on addon-restricted maps, where the bar keeps what it last knew for this unit
  local isPlayer = UnitIsUnit(unit, "player")
  if not issecretvalue(isPlayer) then bar.isPlayer = isPlayer end
  LayOutBars(bar)
  local name = UnitName(unit)
  bar.Name:SetText(name)
  -- A new name moves the letter after it; a bar without one has nothing to fit
  if ns.RoleTag(bar.role) then FitNameBeforeTag(bar, name) end
  -- A hidden header leaves a departed owner's pet token on its bar until it next updates.
  -- A compact pet's bar has no room for its owner's name.
  if bar.isPet and not bar.parts.isCompact then
    if UnitExists(owner) then bar.Owner:SetFormattedText("(%s)", UnitName(owner)) else bar.Owner:SetText("") end
  end
  if bar.showsMana then UpdateMaxMana(bar) end
end

-- Who the unit is and how it is, read afresh: the token may now hold someone else
local function UpdateOccupant(bar)
  UpdateIdentity(bar)
  UpdateMaxHealth(bar)
  UpdateHealth(bar)
  UpdateHealPrediction(bar)
  bar.status = ReadStatus(bar)
  PaintStatus(bar)
end

local function Refresh(bar)
  if not bar.unit then return end
  UpdateOccupant(bar)
  UpdateRole(bar)
  UpdateRange(bar)
  UpdateAggro(bar)
  UpdateCharm(bar)
  bar.Auras:UpdateAllAuras()   -- the unit token may now be someone else
  ns.BuffsChanged(bar)
end
ns.RefreshBar = Refresh

local function OnEvent(bar, event)
  if event == "UNIT_HEALTH" then
    UpdateHealth(bar)
    UpdateHealPrediction(bar)   -- the clamp follows the missing health
    UpdateStatus(bar)           -- dying and releasing arrive as health changes
  elseif event == "UNIT_MAXHEALTH" then
    UpdateMaxHealth(bar)
    UpdateHealth(bar)
    UpdateHealPrediction(bar)
  elseif event == "UNIT_HEAL_PREDICTION" then
    UpdateHealPrediction(bar)
  elseif event == "UNIT_POWER_UPDATE" then
    UpdateMana(bar)
  elseif event == "UNIT_MAXPOWER" then
    UpdateMaxMana(bar)
  elseif event == "UNIT_CONNECTION" then
    UpdateStatus(bar)
  elseif event == "UNIT_FLAGS" then
    UpdateStatus(bar)
    UpdateCharm(bar)   -- being charmed and freed both change the unit's flags
  elseif event == "UNIT_FACTION" then
    UpdateCharm(bar)   -- ...and its faction, as the game's party frames and aura containers expect
  elseif event == "UNIT_NAME_UPDATE" then
    -- As Blizzard's raid frames expect, the game may only now know the unit's class, or a
    -- new pet may have replaced the old one on the same token
    UpdateOccupant(bar)
    ns.BuffsChanged(bar)   -- the class and status decide which buffs are wanted
  elseif event == "UNIT_AURA" then
    ns.BuffsChanged(bar)
  elseif event == "UNIT_IN_RANGE_UPDATE" then
    UpdateRange(bar)
    ns.BuffsChanged(bar)   -- someone the client couldn't see may have come closer
  elseif event == "UNIT_THREAT_SITUATION_UPDATE" then
    UpdateAggro(bar)
  elseif event == "UNIT_PET" then
    Refresh(bar)
  end
end

-- The header sets "unit" as members join, leave or move, in combat too
local function OnAttributeChanged(bar, name, unit)
  if name ~= "unit" or unit == bar.unit then return end
  bar.unit = unit
  bar.isPlayer = nil   -- what the last unit was says nothing about this one
  bar:UnregisterAllEvents()
  ns.BuffsChanged(bar)
  if not unit then return end
  for _, event in ipairs(UNIT_EVENTS) do bar:RegisterUnitEvent(event, unit) end
  if bar.missingIcons then bar:RegisterUnitEvent("UNIT_AURA", unit) end
  if not bar.isPet then bar:RegisterUnitEvent("UNIT_FACTION", unit) end
  -- The owner summoning another pet keeps the token but changes who it is
  if bar.isPet then bar:RegisterUnitEvent("UNIT_PET", ns.PetOwnerUnit(unit)) end
  bar.Auras:SetUnit(unit)
  Refresh(bar)
end

local function NewStatusBar(parent)
  local statusBar = CreateFrame("StatusBar", nil, parent)
  statusBar:SetStatusBarTexture(TEXTURE)
  return statusBar
end

-- A layer as wide as the health bar, starting where the previous fill ends. The layers
-- sit over the grey and mind-control edges and under the curable and Loud edges, the
-- names and the aura icons.
local function NewHealLayer(bar, previousFill, color)
  local layer = NewStatusBar(bar.Content)
  layer:SetStatusBarColor(color.r, color.g, color.b, color.a)
  layer:SetPoint("TOPLEFT", previousFill, "TOPRIGHT")
  layer:SetPoint("BOTTOMLEFT", previousFill, "BOTTOMRIGHT")
  layer:SetWidth(bar.parts.width)
  layer:SetFrameLevel(bar.Health:GetFrameLevel() + ns.HEAL_LEVEL)
  return layer
end

-- My heals on the way, then other healers', past the end of the health fill
local function AddHealPrediction(bar)
  bar.Health:SetFrameLevel(bar.Health:GetFrameLevel() + 1)
  bar.MyHeals = NewHealLayer(bar, bar.Health:GetStatusBarTexture(), MY_HEAL_COLOR)
  bar.OthersHeals = NewHealLayer(bar, bar.MyHeals:GetStatusBarTexture(), OTHERS_HEAL_COLOR)
end

-- A red right triangle in the top-right corner, above the health and heal layers and the
-- debuff edges, and under the aura icons, so it never covers one
local function AddAggroCorner(bar)
  local corner = NewStatusBar(bar.Content)
  local size = bar.parts.aggroSize
  corner:SetSize(size, size)
  corner:SetPoint("TOPRIGHT")
  corner:SetFrameLevel(bar.Health:GetFrameLevel() + ns.AGGRO_LEVEL)
  corner:SetStatusBarColor(1, 0, 0)
  corner:SetMinMaxValues(1, 2)
  -- Folding the lower-left vertex onto the upper-left leaves the triangle
  corner:GetStatusBarTexture():SetVertexOffset(LOWER_LEFT_VERTEX, 0, size)
  bar.Aggro = corner
end

-- Plain frames marking where each aura spot goes (decision 8). The auras sit inside
-- them, so the left-end auras never reach the debuff icons (A4).
local function ReserveAuraAreas(bar)
  local health = bar.Health
  local areas = {}

  local function AddDebuffArea(count)
    local area = CreateFrame("Frame", nil, health)
    area:SetSize(count * ns.DEBUFF_ICON + (count - 1) * ns.DEBUFF_SPACING, ns.DEBUFF_ICON)
    area:SetPoint("BOTTOMRIGHT", -INSET, INSET)
    return area
  end
  -- The curable icons' row: the status text stops before it
  areas.Debuffs = AddDebuffArea(bar.parts.maxDebuffs)
  -- The whole row, with a grey crowd control icon after the curable ones on a big bar: the
  -- icons are laid out in it, and a grey debuff's name stops before it. A dead or offline
  -- player shows no icons, so the status text needs only the curable room.
  areas.DebuffRow = bar.parts.showsUncurableIcon and AddDebuffArea(bar.parts.maxDebuffs + 1) or areas.Debuffs

  if bar.isPet then
    areas.PrayerOfMending = CreateFrame("Frame", nil, health)
    areas.PrayerOfMending:SetSize(MENDING_ICON, MENDING_ICON)
    areas.PrayerOfMending:SetPoint("TOPLEFT", INSET, -INSET)
    bar.AuraAreas = areas
    return
  end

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

  -- The first debuff's name, in small text under the player's name
  areas.DebuffName = CreateFrame("Frame", nil, health)
  areas.DebuffName:SetHeight(DEBUFF_NAME_HEIGHT)
  areas.DebuffName:SetPoint("TOPLEFT", areas.PrayerOfMending, "TOPRIGHT", INSET,
    -(DEBUFF_NAME_HEIGHT + INSET + LABEL_DROP))
  areas.DebuffName:SetPoint("RIGHT", -INSET, 0)

  -- A grey crowd control debuff's name, on the status line, ending where the icon row starts
  areas.UncurableName = CreateFrame("Frame", nil, health)
  areas.UncurableName:SetHeight(DEBUFF_NAME_HEIGHT)
  areas.UncurableName:SetPoint("BOTTOMLEFT", areas.PrayerOfMending, "BOTTOMRIGHT", INSET, -2 * INSET - LABEL_DROP)
  areas.UncurableName:SetPoint("RIGHT", areas.DebuffRow, "LEFT", -INSET, 0)

  bar.AuraAreas = areas
end

-- The role letter, after the name's text, and the room the letter takes from the name.
-- Measured now, out of combat, with nothing secret on the bar.
local function AddRoleTag(bar, size, gap, nameRoom)
  local role = bar.Labels:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  -- The game has no bold Latin face, so an outline makes the letter heavier than the name
  role:SetFont(GameFontHighlightSmall:GetFont(), size, "OUTLINE")
  role:SetTextColor(1, 1, 1, ROLE_ALPHA)
  role:SetPoint("BOTTOMLEFT", bar.Name, "BOTTOMRIGHT", gap, 0)
  local widest = 0
  for _, tag in ipairs({ ns.RoleTag("TANK"), ns.RoleTag("HEALER") }) do
    role:SetText(tag)
    widest = math.max(widest, role:GetUnboundedStringWidth())
  end
  role:SetText(nil)
  bar.Role, bar.roleRoom, bar.nameRoom = role, gap + widest, nameRoom
  bar.Name:SetWidth(nameRoom)
end

-- The name runs from after the Mending icon to the bar's right inset
local function PlacePlayerLabels(bar)
  local areas = bar.AuraAreas
  bar.Name:SetPoint("TOPLEFT", areas.PrayerOfMending, "TOPRIGHT", INSET, -LABEL_DROP)
  local nameLeft = INSET + SMALL_ICON + INSET + MENDING_ICON + INSET
  AddRoleTag(bar, ROLE_TEXT_SIZE, ROLE_GAP, bar.parts.width - nameLeft - INSET)
  bar.Status:SetPoint("BOTTOMLEFT", areas.PrayerOfMending, "BOTTOMRIGHT", INSET, -2 * INSET - LABEL_DROP)
  bar.Status:SetPoint("RIGHT", areas.Debuffs, "LEFT", -INSET, 0)
end

-- One line: the pet's name, its owner's name in smaller, dimmer text, and a status
-- label at the right end, before the debuff icon
local function PlacePetLabels(bar)
  local areas = bar.AuraAreas
  bar.Name:SetPoint("LEFT", areas.PrayerOfMending, "RIGHT", INSET, 0)

  bar.Owner = bar.Labels:CreateFontString(nil, "OVERLAY")
  bar.Owner:SetFont(GameFontHighlightSmall:GetFont(), OWNER_TEXT_SIZE)
  bar.Owner:SetTextColor(0.7, 0.7, 0.7)
  bar.Owner:SetPoint("LEFT", bar.Name, "RIGHT", INSET, 0)
  bar.Owner:SetPoint("RIGHT", areas.Debuffs, "LEFT", -INSET, 0)
  bar.Owner:SetJustifyH("LEFT")
  bar.Owner:SetWordWrap(false)

  bar.Status:SetPoint("RIGHT", areas.Debuffs, "LEFT", -INSET, 0)
end

local function NewArea(parent, size)
  local area = CreateFrame("Frame", nil, parent)
  area:SetSize(size, size)
  return area
end

local function HasSpot(bar, key)
  for _, spot in ipairs(bar.parts.spots) do
    if spot == key then return true end
  end
  return false
end

-- A compact bar's spots, all at its right end: the Prayer of Mending square in the top
-- corner with the Renew square and then a priest's Shield square before it, and one debuff
-- icon under them, with a priest's Weakened Soul square before it. A compact pet's bar is
-- too short for two rows, so its debuff sits before its square.
local function ReserveCompactAuraAreas(bar)
  local health = bar.Health
  local areas = {}
  areas.PrayerOfMending = NewArea(health, MENDING_MARK)
  areas.Debuffs = NewArea(health, bar.parts.debuffIcon)
  areas.DebuffRow = areas.Debuffs
  if bar.isPet then
    areas.PrayerOfMending:SetPoint("RIGHT", -INSET, 0)
    areas.Debuffs:SetPoint("RIGHT", areas.PrayerOfMending, "LEFT", -1, 0)
  else
    areas.PrayerOfMending:SetPoint("TOPRIGHT", -INSET, -1)
    areas.Renew = NewArea(health, RENEW_MARK)
    areas.Renew:SetPoint("RIGHT", areas.PrayerOfMending, "LEFT", -1, 0)
    areas.Debuffs:SetPoint("BOTTOMRIGHT", -INSET, 1)
    if HasSpot(bar, "shieldMark") then
      areas.Shield = NewArea(health, SHIELD_MARK)
      areas.Shield:SetPoint("RIGHT", areas.Renew, "LEFT", -1, 0)
    end
    if HasSpot(bar, "weakenedSoulMark") then
      areas.WeakenedSoul = NewArea(health, WEAKENED_SOUL_MARK)
      areas.WeakenedSoul:SetPoint("BOTTOMRIGHT", areas.Debuffs, "BOTTOMLEFT", -1, 0)
    end
  end
  bar.AuraAreas = areas
end

-- The name, cut where the squares or the debuff icon begin, and a status label under it,
-- or on the same line on a pet's bar
local function PlaceCompactLabels(bar)
  local areas = bar.AuraAreas
  local font = GameFontHighlightSmall:GetFont()
  bar.Name:SetFont(font, COMPACT_TEXT_SIZE)
  bar.Status:SetFont(font, COMPACT_TEXT_SIZE)
  if bar.isPet then
    bar.Name:SetPoint("LEFT", INSET, 0)
    bar.Name:SetPoint("RIGHT", areas.Debuffs, "LEFT", -1, 0)
    bar.Status:SetPoint("RIGHT", areas.Debuffs, "LEFT", -1, 0)
  else
    -- Inside the lit edge, which runs round the health bar
    local clear = COMPACT_EDGE_CLEARANCE
    bar.Name:SetPoint("TOPLEFT", clear, -clear)
    -- Up to the first square, 1 pixel before it
    local squares = INSET + MENDING_MARK + 1 + RENEW_MARK
    if areas.Shield then squares = squares + 1 + SHIELD_MARK end
    AddRoleTag(bar, COMPACT_ROLE_TEXT_SIZE, COMPACT_ROLE_GAP, bar.parts.width - clear - squares - 1)
    bar.Status:SetPoint("BOTTOMLEFT", clear, clear)
    bar.Status:SetPoint("RIGHT", areas.WeakenedSoul or areas.Debuffs, "LEFT", -1, 0)
  end
end

-- Builds a player's or a pet's bar once, out of combat, big or compact. Everything drawn
-- sits in Content, a plain frame, so fading for range never touches the protected button.
function ns.SetUpBar(bar, isPet, isCompact)
  bar.isPet = isPet
  bar.parts = ns.BarParts(isPet, isCompact, select(2, UnitClass("player")))
  bar:RegisterForClicks("AnyUp")
  ns.AddClickBar(bar)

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
  AddHealPrediction(bar)
  AddAggroCorner(bar)

  if isCompact then ReserveCompactAuraAreas(bar) else ReserveAuraAreas(bar) end

  -- The labels sit in their own frame, over the Whole-bar debuff color (D12)
  bar.Labels = CreateFrame("Frame", nil, bar.Health)
  bar.Labels:SetAllPoints()
  bar.Labels:SetFrameLevel(bar.Health:GetFrameLevel() + ns.LABEL_LEVEL)
  bar.Name = bar.Labels:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bar.Name:SetJustifyH("LEFT")
  bar.Name:SetWordWrap(false)
  bar.Status = bar.Labels:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  bar.Status:SetJustifyH("LEFT")
  if isCompact then
    PlaceCompactLabels(bar)
  elseif bar.isPet then
    PlacePetLabels(bar)
  else
    PlacePlayerLabels(bar)
  end

  ns.AddBarAuras(bar)
  if not isPet then
    ns.AddMissingIcons(bar)
    ns.AddCharmMark(bar)
  end

  bar:SetScript("OnAttributeChanged", OnAttributeChanged)
  bar:SetScript("OnEvent", OnEvent)
  bar:SetScript("OnEnter", ns.ShowClickTooltip)
  bar:SetScript("OnLeave", ns.HideClickTooltip)
end
