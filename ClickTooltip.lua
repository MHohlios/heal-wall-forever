-- HealWall: the click tooltip. Hovering a bar shows who it is, their health and mana, then
-- lists the active spec's clicks, with the held modifier's group highlighted. It goes beside the display or where the
-- game puts its own tooltips, as chosen. It is a plain frame of its own, laid
-- out in columns like the approved mockup, so it works in combat without touching the
-- bars' secure click handling. Health and power are secret in combat, so they go straight
-- into SetFormattedText, which accepts them, with no arithmetic or comparison on them.
local _, ns = ...

local WIDTH = 300
local PADDING = 8
local TITLE_HEIGHT = 18
local INFO_HEIGHT = 14   -- each line under the name
local GROUP_HEIGHT = 16
local ROW_HEIGHT = 18
local ICON_SIZE = 16
local BUTTON_WIDTH = 64
local VITAL_HEIGHT = 14   -- the Health and Mana rows
local LABEL_WIDTH = 58
local PERCENT_WIDTH = 34
local GAP = 6   -- between the display and the tooltip, and between a row's columns
local TEXTURE = "Interface\\Buttons\\WHITE8x8"

local GROUP_COLOR = { r = 0.95, g = 0.79, b = 0.3 }
local HELD_COLOR = { r = 0.5, g = 1, b = 0.69 }
local INFO_GREY = 0.8
local ZONE_COLOR = { r = 0.62, g = 0.83, b = 1 }
local HEALTH_COLOR = { r = 0.5, g = 0.85, b = 0.56 }
local MANA_COLOR = { r = 0.5, g = 0.66, b = 1 }
local STATUS_COLOR = { r = 0.67, g = 0.67, b = 0.67 }
local HELD_ROW_ALPHA = 0.12
local RANK_GREY = 0.6

local tooltip = CreateFrame("Frame", "HealWallClickTooltip", UIParent, "BackdropTemplate")
tooltip:SetFrameStrata("TOOLTIP")
tooltip:SetWidth(WIDTH)
tooltip:SetClampedToScreen(true)
tooltip:SetBackdrop({ bgFile = TEXTURE, edgeFile = TEXTURE, edgeSize = 1 })
tooltip:SetBackdropColor(0.03, 0.03, 0.06, 0.94)
tooltip:SetBackdropBorderColor(0.35, 0.35, 0.42)
tooltip:Hide()

local title = tooltip:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
title:SetPoint("TOPLEFT", PADDING, -PADDING)

tooltip.Info = tooltip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
tooltip.Info:SetTextColor(INFO_GREY, INFO_GREY, INFO_GREY)
tooltip.Zone = tooltip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
tooltip.Zone:SetTextColor(ZONE_COLOR.r, ZONE_COLOR.g, ZONE_COLOR.b)

-- The Health and Mana rows: a label, "current / max" and the percentage
local function NewVital(label)
  local vital = {}
  local function NewText() return tooltip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall") end
  vital.Label = NewText()
  vital.Label:SetText(label)
  vital.Label:SetTextColor(INFO_GREY, INFO_GREY, INFO_GREY)
  vital.Label:SetWidth(LABEL_WIDTH)
  vital.Label:SetJustifyH("LEFT")
  vital.Percent = NewText()
  vital.Percent:SetWidth(PERCENT_WIDTH)
  vital.Percent:SetJustifyH("RIGHT")
  vital.Numbers = NewText()
  vital.Numbers:SetPoint("LEFT", vital.Label, "RIGHT", GAP, 0)
  vital.Numbers:SetPoint("RIGHT", vital.Percent, "LEFT", -GAP, 0)
  vital.Numbers:SetJustifyH("LEFT")
  vital.Numbers:SetWordWrap(false)
  return vital
end

tooltip.Health, tooltip.Mana = NewVital("Health"), NewVital("Mana")

-- Group labels and rows, built as they are first needed and reused. Each remembers the
-- prefix of the modifier group it shows, for the highlight.
local groupLabels, rows = {}, {}

local function GroupLabel(index)
  groupLabels[index] = groupLabels[index] or tooltip:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  return groupLabels[index]
end

local function Row(index)
  if rows[index] then return rows[index] end
  local row = CreateFrame("Frame", nil, tooltip)
  row:SetSize(WIDTH - 2 * PADDING, ROW_HEIGHT)

  row.Highlight = row:CreateTexture(nil, "BACKGROUND")
  row.Highlight:SetAllPoints()
  row.Highlight:SetColorTexture(HELD_COLOR.r, HELD_COLOR.g, HELD_COLOR.b, HELD_ROW_ALPHA)

  row.Icon = row:CreateTexture(nil, "ARTWORK")
  row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
  row.Icon:SetPoint("LEFT", 2, 0)

  row.Button = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  row.Button:SetPoint("LEFT", row.Icon, "RIGHT", GAP, 0)
  row.Button:SetWidth(BUTTON_WIDTH)
  row.Button:SetJustifyH("LEFT")
  row.Button:SetTextColor(0.8, 0.8, 0.8)

  row.Spell = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  row.Spell:SetPoint("LEFT", row.Button, "RIGHT", GAP, 0)
  row.Spell:SetJustifyH("LEFT")
  row.Spell:SetWordWrap(false)

  row.Rank = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  row.Rank:SetPoint("RIGHT", -2, 0)
  row.Rank:SetTextColor(RANK_GREY, RANK_GREY, RANK_GREY)
  row.Spell:SetPoint("RIGHT", row.Rank, "LEFT", -GAP, 0)

  rows[index] = row
  return row
end

-- Marks the group the next click uses, following Shift, Ctrl and Alt as they change
local function Highlight()
  local held = ns.HeldModifierPrefix(IsShiftKeyDown(), IsControlKeyDown(), IsAltKeyDown())
  local function IsHeld(shown) return held ~= nil and shown.prefix == held end
  for _, label in ipairs(groupLabels) do
    local color = IsHeld(label) and HELD_COLOR or GROUP_COLOR
    label:SetTextColor(color.r, color.g, color.b)
  end
  for _, row in ipairs(rows) do row.Highlight:SetShown(IsHeld(row)) end
end

-- Beside the display, on the side with room, top edges level
local function PlaceBeside()
  local left, right, top = ns.DisplayEdges()
  if not left then return end
  local scale = UIParent:GetEffectiveScale()
  local side = ns.ClickTooltipSide(left, right, WIDTH * scale, UIParent:GetWidth() * scale)
  tooltip:ClearAllPoints()
  if side == "right" then
    tooltip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", right / scale + GAP, top / scale)
  else
    tooltip:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", left / scale - GAP, top / scale)
  end
end

-- Where the game puts its own tooltips, as GameTooltip_SetDefaultAnchor does: at the corner
-- of GameTooltipDefaultContainer, which sits bottom right and moves with Edit Mode
local function PlaceDefault()
  local point, _, _, offsetX, offsetY = GameTooltipDefaultContainer:GetPoint(1)
  tooltip:ClearAllPoints()
  tooltip:SetPoint(ns.DefaultTooltipCorner(point, offsetX, offsetY), GameTooltipDefaultContainer)
end

local function Place()
  if HealWallDB.clickTooltipPlace == "default" then PlaceDefault() else PlaceBeside() end
end

-- Nil for a value the game keeps secret, as it may in combat
local function Known(value)
  if issecretvalue(value) then return nil end
  return value
end

-- A player's class, or a pet's creature family such as Wolf, else its type such as Demon
local function KindOf(bar)
  if bar.isPet then return Known(UnitCreatureFamily(bar.unit)) or Known(UnitCreatureType(bar.unit)) end
  return Known(UnitClass(bar.unit))
end

-- Where a member is, nil when the game doesn't say: from the roster in a raid, otherwise from
-- the map, which answers only for the player and party members. A pet has no zone of its own.
local function ZoneOf(bar)
  if bar.isPet then return nil end
  if bar.isPlayer then return GetRealZoneText() end
  if IsInRaid() then
    local index = Known(UnitInRaid(bar.unit))
    return index and Known((select(7, GetRaidRosterInfo(index))))
  end
  local mapID = C_Map.GetBestMapForUnit(bar.unit)
  local map = mapID and C_Map.GetMapInfo(mapID)
  return map and map.name
end

-- Shows each line under the name the game gives, and returns how far down they reach
local function FillInfo(bar)
  local infoText, zoneText = ns.ClickTooltipInfo(UnitLevel(bar.unit), KindOf(bar), ZoneOf(bar), bar.role)
  local y = -PADDING - TITLE_HEIGHT
  for _, line in ipairs({ { tooltip.Info, infoText }, { tooltip.Zone, zoneText } }) do
    local fontString, text = line[1], line[2]
    fontString:SetShown(text ~= nil)
    if text then
      fontString:SetText(text)
      fontString:SetPoint("TOPLEFT", PADDING, y)
      y = y - INFO_HEIGHT
    end
  end
  return y
end

-- Whether the unit has a mana pool: a player's class says so, as for the bar's mana strip;
-- a pet has one when mana is its main power
local function HasMana(bar)
  if not bar.isPet then return bar.showsMana end
  return Known(UnitPowerType(bar.unit)) == Enum.PowerType.Mana
end

local function ShowVital(vital, y, color)
  vital.Label:SetPoint("TOPLEFT", PADDING, y)
  vital.Percent:SetPoint("TOPRIGHT", -PADDING, y)
  for _, text in ipairs({ vital.Label, vital.Numbers, vital.Percent }) do text:Show() end
  vital.Numbers:SetTextColor(color.r, color.g, color.b)
  vital.Percent:SetTextColor(color.r, color.g, color.b)
end

local function HideVital(vital)
  for _, text in ipairs({ vital.Label, vital.Numbers, vital.Percent }) do text:Hide() end
end

-- The Health row, and the Mana row for a unit with mana, from y down, returning how far
-- they reach. A dead, ghost or offline unit says so on the Health row and has no Mana row.
local function FillVitals(bar, y)
  local unit = bar.unit
  local health, mana = tooltip.Health, tooltip.Mana
  local status = ns.UnitStatus(UnitIsConnected(unit), UnitIsDead(unit), UnitIsGhost(unit))
  ShowVital(health, y, status and STATUS_COLOR or HEALTH_COLOR)
  y = y - VITAL_HEIGHT
  if status then
    health.Numbers:SetText(status)
    health.Percent:SetText("")
    HideVital(mana)
    return y
  end
  health.Numbers:SetFormattedText("%s / %s", BreakUpLargeNumbers(UnitHealth(unit)),
    BreakUpLargeNumbers(UnitHealthMax(unit)))
  health.Percent:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, CurveConstants.ScaleTo100))
  if not HasMana(bar) then
    HideVital(mana)
    return y
  end
  ShowVital(mana, y, MANA_COLOR)
  mana.Numbers:SetFormattedText("%s / %s", BreakUpLargeNumbers(UnitPower(unit, Enum.PowerType.Mana)),
    BreakUpLargeNumbers(UnitPowerMax(unit, Enum.PowerType.Mana)))
  mana.Percent:SetFormattedText("%.0f%%", UnitPowerPercent(unit, Enum.PowerType.Mana, false, CurveConstants.ScaleTo100))
  return y - VITAL_HEIGHT
end

local function FillRow(row, fill, prefix)
  row.prefix = prefix
  row.Icon:SetTexture(fill.spellID and C_Spell.GetSpellTexture(fill.spellID))
  row.Button:SetText(fill.button)
  row.Spell:SetText(fill.text)
  row.Rank:SetText(fill.rank)
end

-- Lays out every group from y down, hiding what's left over from a longer list
local function Fill(groups, y)
  local rowCount = 0
  for index, group in ipairs(groups) do
    local label = GroupLabel(index)
    label.prefix = group.modifier.prefix
    label:SetText(group.modifier.label)
    label:SetPoint("TOPLEFT", PADDING, y)
    label:Show()
    y = y - GROUP_HEIGHT
    for _, fill in ipairs(group.rows) do
      rowCount = rowCount + 1
      local row = Row(rowCount)
      FillRow(row, fill, group.modifier.prefix)
      row:SetPoint("TOPLEFT", PADDING, y)
      row:Show()
      y = y - ROW_HEIGHT
    end
  end
  for index = #groups + 1, #groupLabels do groupLabels[index]:Hide() end
  for index = rowCount + 1, #rows do rows[index]:Hide() end
  tooltip:SetHeight(PADDING - y)
end

-- The bar being hovered and the clicks listed for it
local hovered, hoveredGroups

local function Render()
  title:SetText(UnitName(hovered.unit))
  Fill(hoveredGroups, FillVitals(hovered, FillInfo(hovered)))
  Highlight()
end

-- The events that change what the Health and Mana rows say, for the hovered unit
local VITAL_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER" }

-- A bar's OnEnter
function ns.ShowClickTooltip(bar)
  if not HealWallDB.clickTooltip then return end
  local groups = ns.ClickTooltipGroups(ns.AppliedClicks())
  if #groups == 0 then return end
  hovered, hoveredGroups = bar, groups
  Render()
  Place()
  tooltip:UnregisterAllEvents()
  tooltip:RegisterEvent("MODIFIER_STATE_CHANGED")
  for _, event in ipairs(VITAL_EVENTS) do tooltip:RegisterUnitEvent(event, bar.unit) end
  tooltip:Show()
end

-- A bar's OnLeave, which also fires when the pointer moves onto a debuff icon, so the
-- icon's own tooltip shows instead
function ns.HideClickTooltip()
  hovered = nil
  tooltip:UnregisterAllEvents()
  tooltip:Hide()
end

-- Lays it out again while shown, as when the hovered member's role changes
function ns.RefreshClickTooltip()
  if hovered then Render() end
end

tooltip:SetScript("OnEvent", function(_, event)
  if event == "MODIFIER_STATE_CHANGED" then Highlight() else Render() end
end)

-- Places it again while shown, as the display's edges change
function ns.PlaceClickTooltip()
  if tooltip:IsShown() then Place() end
end

-- Edit Mode places the default spot through its SetPoint, on a layout change, a snap or an
-- arrow-key nudge. Dragging it takes the pointer off the bars, so the tooltip is hidden then.
hooksecurefunc(GameTooltipDefaultContainer, "SetPoint", ns.PlaceClickTooltip)
