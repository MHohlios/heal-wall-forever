-- HealWall: the click tooltip. Hovering a bar lists the active spec's clicks beside the
-- display, with the held modifier's group highlighted. It is a plain frame of its own, laid
-- out in columns like the approved mockup, so it works in combat without touching the
-- bars' secure click handling.
local _, ns = ...

local WIDTH = 300
local PADDING = 8
local TITLE_HEIGHT = 18
local GROUP_HEIGHT = 16
local ROW_HEIGHT = 18
local ICON_SIZE = 16
local BUTTON_WIDTH = 64
local GAP = 6   -- between the display and the tooltip, and between a row's columns
local TEXTURE = "Interface\\Buttons\\WHITE8x8"

local GROUP_COLOR = { r = 0.95, g = 0.79, b = 0.3 }
local HELD_COLOR = { r = 0.5, g = 1, b = 0.69 }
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
local function Place()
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

local function FillRow(row, fill, prefix)
  row.prefix = prefix
  row.Icon:SetTexture(fill.spellID and C_Spell.GetSpellTexture(fill.spellID))
  row.Button:SetText(fill.button)
  row.Spell:SetText(fill.text)
  row.Rank:SetText(fill.rank)
end

-- Lays out every group from the top down, hiding what's left over from a longer list
local function Fill(groups)
  local y = -PADDING - TITLE_HEIGHT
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

-- A bar's OnEnter
function ns.ShowClickTooltip(bar)
  if not HealWallDB.clickTooltip then return end
  local groups = ns.ClickTooltipGroups(ns.AppliedClicks())
  if #groups == 0 then return end
  title:SetText(UnitName(bar.unit))
  Fill(groups)
  Highlight()
  Place()
  tooltip:RegisterEvent("MODIFIER_STATE_CHANGED")
  tooltip:Show()
end

-- A bar's OnLeave, which also fires when the pointer moves onto a debuff icon, so the
-- icon's own tooltip shows instead
function ns.HideClickTooltip()
  tooltip:UnregisterEvent("MODIFIER_STATE_CHANGED")
  tooltip:Hide()
end

tooltip:SetScript("OnEvent", Highlight)
-- Each frame while shown, so it stays beside the display as columns fill or empty
tooltip:SetScript("OnUpdate", Place)
