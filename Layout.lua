-- HealWall: sizes and the pure decisions behind the group display
local _, ns = ...

ns.BAR_WIDTH = 130
ns.BAR_HEIGHT = 40
ns.PET_BAR_HEIGHT = ns.BAR_HEIGHT / 2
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

-- The same group's pets, under its players. The pet header sorts by roster order only:
-- it has no ASSIGNEDROLE grouping.
function ns.PetHeaderAttributes(group)
  local attributes = ns.HeaderAttributes(group)
  attributes.groupBy, attributes.groupingOrder = nil, nil
  attributes.initialConfigFunction = string.format(
    [[self:SetWidth(%d) self:SetHeight(%d)]], ns.BAR_WIDTH, ns.PET_BAR_HEIGHT)
  return attributes
end

-- What a bar shows: its height, how many curable debuff icons, and its aura spots beside
-- them. A pet bar keeps only Prayer of Mending and one debuff, to stay small.
function ns.BarParts(isPet, playerClass)
  local isPriest = playerClass == "PRIEST"
  if isPet then
    return {
      height = ns.PET_BAR_HEIGHT,
      maxDebuffs = 1,
      spots = isPriest and { "prayerOfMending" } or {},
    }
  end
  local spots = { "debuffName", "loudCrowdControl", "loudBossOrRole" }
  if isPriest then
    for _, spot in ipairs({ "renew", "weakenedSoul", "prayerOfMending" }) do spots[#spots + 1] = spot end
  end
  return { height = ns.BAR_HEIGHT, maxDebuffs = ns.MAX_DEBUFFS, spots = spots }
end

-- The unit that owns a pet header's unit: pet, partypetN or raidpetN
function ns.PetOwnerUnit(petUnit)
  if petUnit == "pet" then return "player" end
  return (petUnit:gsub("pet", "", 1))
end

-- A pet's health color: its owner's class color, a third of the way to grey
local SOFTEN = 1 / 3
function ns.SofterColor(color)
  local function Soften(value) return value + (0.5 - value) * SOFTEN end
  return { r = Soften(color.r), g = Soften(color.g), b = Soften(color.b) }
end

-- Anchor offsets are in the frame's own scaled units. Converting them keeps the frame's
-- top-left corner in the same place on screen when its scale changes.
function ns.RescaledOffset(offset, oldScale, newScale)
  return offset * oldScale / newScale
end
