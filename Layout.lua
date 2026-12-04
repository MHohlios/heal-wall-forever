-- HealWall: sizes and the pure decisions behind the group display
local _, ns = ...

ns.BAR_WIDTH = 130
ns.BAR_HEIGHT = 40
ns.ROW_GAP = 2
ns.COLUMN_GAP = 4
ns.PARTY_GROUPS = 8
ns.GROUP_SIZE = 5
ns.OUT_OF_RANGE_ALPHA = 0.4
ns.DEBUFF_ICON = 14     -- up to MAX_DEBUFFS curable debuffs at a bar's right end
ns.DEBUFF_SPACING = 2
ns.MAX_DEBUFFS = 3

local MANA_SHARE = 0.1
local CLASSES_WITHOUT_MANA = { WARRIOR = true, ROGUE = true }

-- Druids keep the mana bar in every form, so only the class decides.
function ns.ShowsManaBar(classFile)
  return not CLASSES_WITHOUT_MANA[classFile]
end

function ns.BarHeights(barHeight, showsMana)
  if not showsMana then return barHeight, 0 end
  local manaHeight = math.floor(barHeight * MANA_SHARE + 0.5)
  return barHeight - manaHeight, manaHeight
end

-- The label a bar shows instead of plain health, or nil for a living, connected player.
function ns.UnitStatus(isConnected, isDead, isGhost)
  if not isConnected then return "Offline" end
  if isGhost then return "Ghost" end
  if isDead then return "Dead" end
  return nil
end

-- Secure header attributes for one party group's column: its raid group, tanks then
-- healers then everyone else. Group 1 is also the whole party, or the player alone.
-- Unassigned roles all group as NONE, so the game's normal order stands.
function ns.HeaderAttributes(group)
  return {
    showRaid = true,
    showParty = group == 1,
    showPlayer = group == 1,
    showSolo = group == 1,
    groupFilter = tostring(group),
    groupBy = "ASSIGNEDROLE",
    groupingOrder = "TANK,HEALER,DAMAGER,NONE",
    point = "TOP",
    yOffset = -ns.ROW_GAP,
    unitsPerColumn = ns.GROUP_SIZE,
    maxColumns = 1,
    minWidth = 0.1,   -- an empty group's column collapses, so later columns close up
    template = "SecureUnitButtonTemplate",
    initialConfigFunction = string.format(
      [[self:SetWidth(%d) self:SetHeight(%d)]], ns.BAR_WIDTH, ns.BAR_HEIGHT),
  }
end

-- Anchor offsets are in the frame's own scaled units. Converting them keeps the frame's
-- top-left corner in the same place on screen when its scale changes.
function ns.RescaledOffset(offset, oldScale, newScale)
  return offset * oldScale / newScale
end
