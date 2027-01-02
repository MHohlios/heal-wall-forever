-- HealWall: sizes and the pure decisions behind the group display
local _, ns = ...

-- Big bars, as my group's, and the compact bars the raid's other groups take in the "mine"
-- layout, and every group in the "small" one. A pet's bar is as wide as its owner's and half as tall.
ns.BAR_WIDTH = 130
ns.BAR_HEIGHT = 40
ns.COMPACT_WIDTH = 66
ns.COMPACT_HEIGHT = 20
ns.ROW_GAP = 2              -- between bars, and between a group's players and its pets
ns.PANEL_GAP = 8            -- between my group and the compact groups, and between big columns
ns.COMPACT_COLUMN_GAP = 3
ns.COMPACT_ROW_GAP = 8
ns.COMPACT_COLUMNS = 4      -- a row of raid groups, compact or big
ns.SMALL_RAID_SIZE = 10     -- the most players a raid has to take the small raids' layout
ns.LABEL_HEIGHT = 12        -- the label above my group, "Group 3 (you)"
ns.COMPACT_LABEL_HEIGHT = 10   -- the label above a compact group, "G1"
ns.PARTY_GROUPS = 8
ns.GROUP_SIZE = 5
ns.OUT_OF_RANGE_ALPHA = 0.4
ns.DEBUFF_ICON = 14     -- up to MAX_DEBUFFS curable debuffs, and a grey one after them, at a bar's right end
ns.COMPACT_DEBUFF_ICON = 8
ns.DEBUFF_SPACING = 2
ns.MAX_DEBUFFS = 3
ns.AGGRO_SIZE = 10      -- the aggro corner's two short sides
ns.COMPACT_AGGRO_SIZE = 6
ns.MISSING_ICON = 13    -- a missing buff's icon, its red outline included
ns.COMPACT_MISSING_ICON = 7

-- Frame levels above the health bar's, each layer drawn over the one before. The aura
-- icons sit one level above their container.
--
-- The debuff marks' priority, the highest first (D9 to D13): a curable Loud edge, then a
-- curable edge or Whole-bar color, then mind control, then a grey can't-dispel edge. Each
-- mark draws over the ones below it, and an edge at least as thick covers them, so the
-- game shows the winner without HealWall reading which auras are there. The Whole-bar
-- color is the exception: it sits under the grey and mind-control edges, so they still
-- frame it, and the heals on the way sit over them, so a heal reaching the bar's end
-- shows whole. Only edges compete: a grey debuff's icon follows the curable ones, and its
-- name and the "MC" tag draw over a Whole-bar color.
ns.WHOLE_BAR_LEVEL = 1
ns.UNCURABLE_LEVEL = 2
ns.CHARM_LEVEL = 3
ns.HEAL_LEVEL = 4         -- my incoming heals and other healers'
ns.CURABLE_EDGE_LEVEL = 5
ns.LABEL_LEVEL = 6        -- the bar's names and status, and a grey debuff's name
ns.CHARM_TAG_LEVEL = 7
ns.LOUD_EDGE_LEVEL = 8
ns.AGGRO_LEVEL = 9
ns.AURA_LEVEL = 10
ns.MISSING_ICONS_LEVEL = 10   -- over the edges, under the aura icons and the debuff's name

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

-- A bar's width and height
function ns.BarSize(isPet, isCompact)
  local width = isCompact and ns.COMPACT_WIDTH or ns.BAR_WIDTH
  local height = isCompact and ns.COMPACT_HEIGHT or ns.BAR_HEIGHT
  return width, isPet and height / 2 or height
end

local function SizeBars(attributes, isPet, isCompact)
  attributes.initialConfigFunction = string.format(
    [[self:SetWidth(%d) self:SetHeight(%d)]], ns.BarSize(isPet, isCompact))
end

-- Secure header attributes for one raid group's column, "mine", "big" or "compact": tanks
-- then healers then everyone else. My group's column is also the whole party, or the player
-- alone; the other groups' columns show only in a raid. Unassigned roles all group as NONE,
-- so the game's normal order stands.
function ns.HeaderAttributes(group, kind)
  local isMine, isCompact = kind == "mine", kind == "compact"
  local attributes = {
    showRaid = true,
    showParty = isMine,
    showPlayer = isMine,
    showSolo = isMine,
    groupFilter = tostring(group),
    groupBy = "ASSIGNEDROLE",
    groupingOrder = "TANK,HEALER,DAMAGER,NONE",
    point = "TOP",
    yOffset = -ns.ROW_GAP,
    unitsPerColumn = ns.GROUP_SIZE,
    maxColumns = 1,
    minWidth = 0.1,   -- an empty group's column collapses
    -- Not SecureUnitButtonTemplate: its click drops Target and Menu on any click the game's
    -- own Click Casting doesn't bind to them, which by default is all but plain left and right
    template = "SecureActionButtonTemplate",
  }
  SizeBars(attributes, false, isCompact)
  return attributes
end

-- The same group's pets, under its players. The pet header sorts by roster order only:
-- it has no ASSIGNEDROLE grouping.
function ns.PetHeaderAttributes(group, kind)
  local attributes = ns.HeaderAttributes(group, kind)
  attributes.groupBy, attributes.groupingOrder = nil, nil
  SizeBars(attributes, true, kind == "compact")
  return attributes
end

-- The raid's other groups, in group-number order, one for each of their columns
function ns.CompactGroups(myGroup)
  local groups = {}
  for group = 1, ns.PARTY_GROUPS do
    if group ~= myGroup then groups[#groups + 1] = group end
  end
  return groups
end

-- Where a compact column sits: its row and its place in the row, both from 0
function ns.CompactSlot(index)
  return math.floor((index - 1) / ns.COMPACT_COLUMNS), (index - 1) % ns.COMPACT_COLUMNS
end

-- Where a first-row compact column starts, from my column's left edge: right of my column,
-- or mirrored to its left on the "left" side. Place 0 is nearest my column either way.
function ns.CompactColumnX(place, side)
  local fromMyColumn = ns.PANEL_GAP + place * (ns.COMPACT_WIDTH + ns.COMPACT_COLUMN_GAP)
  if side == "left" then return -(fromMyColumn + ns.COMPACT_WIDTH) end
  return ns.BAR_WIDTH + fromMyColumn
end

-- Where a column of a grid with my column first starts, from my column's left edge: four to
-- a row, each step apart, right of my column or, mirrored, left of it on the "left" side.
-- Its row and its x.
local function SlotAfterMine(index, side, step)
  local row, place = ns.CompactSlot(index + 1)   -- my column takes the first slot
  local x = place * step
  return row, side == "left" and -x or x
end

-- Where a big column of the raid's other groups starts, as my column's size
function ns.BigSlot(index, side)
  return SlotAfterMine(index, side, ns.BAR_WIDTH + ns.PANEL_GAP)
end

-- Where a compact column of the raid's other groups starts in the "small" layout, my compact
-- column first
function ns.SmallSlot(index, side)
  return SlotAfterMine(index, side, ns.COMPACT_WIDTH + ns.COMPACT_COLUMN_GAP)
end

-- The layout each saved choice picks
local LAYOUT_OF_CHOICE = { mine = "mine", both = "big", all = "big", small = "small" }

-- The raid's other groups go "big", at my group's size, "mine", compact beside my big group,
-- or "small", every group compact with mine first: a raid of up to SMALL_RAID_SIZE players
-- takes the small raids' choice, "mine", "both" or "small", and a bigger one the bigger
-- raids', "mine", "all" or "small". Outside a raid, "mine".
function ns.RaidLayout(inRaid, memberCount, smallChoice, bigChoice)
  if not inRaid then return "mine" end
  return LAYOUT_OF_CHOICE[memberCount <= ns.SMALL_RAID_SIZE and smallChoice or bigChoice]
end

-- The label above my group: its number in a raid, none in a party or alone
function ns.MyGroupLabel(group, inRaid)
  return inRaid and string.format("Group %d (you)", group) or ""
end

-- The label above my compact group in the "small" layout
function ns.MyCompactGroupLabel(group)
  return string.format("G%d (you)", group)
end

-- What a bar shows: its size, how many curable debuff icons and how big, and its aura
-- spots beside them. A player's bar lights its edge for a curable debuff, a thicker one for
-- a Loud debuff and a grey one for one I can't cure, with its icon and name on a big bar.
-- A pet bar keeps only Prayer of Mending and one debuff, to stay small. A compact bar keeps
-- one debuff, thinner edges, and marks my Renew, Prayer of Mending, anyone's Power Word:
-- Shield and my Weakened Soul with squares.
function ns.BarParts(isPet, isCompact, playerClass)
  local isPriest = playerClass == "PRIEST"
  local width, height = ns.BarSize(isPet, isCompact)
  local parts = {
    isCompact = isCompact, width = width, height = height, maxDebuffs = 1,
    debuffIcon = isCompact and ns.COMPACT_DEBUFF_ICON or ns.DEBUFF_ICON,
    aggroSize = isCompact and ns.COMPACT_AGGRO_SIZE or ns.AGGRO_SIZE,
    spots = {},
  }
  local priestSpots
  if isCompact then
    if not isPet then
      parts.spots = {
        "wholeBar", "compactCurableEdge", "compactLoudCrowdControl", "compactLoudBossOrRole", "compactLoudPriority",
        "compactUncurableCrowdControl", "compactUncurablePriority",
      }
    end
    priestSpots = isPet and { "prayerOfMendingMark" }
      or { "renewMark", "prayerOfMendingMark", "shieldMark", "weakenedSoulMark" }
  elseif isPet then
    priestSpots = { "prayerOfMending" }
  else
    parts.maxDebuffs = ns.MAX_DEBUFFS
    parts.showsUncurableIcon = true
    parts.spots = {
      "wholeBar", "curableEdge", "debuffName", "loudCrowdControl", "loudBossOrRole", "loudPriority",
      "uncurableCrowdControl", "uncurablePriority", "uncurableCrowdControlName",
    }
    priestSpots = { "renew", "weakenedSoul", "prayerOfMending" }
  end
  if isPriest then
    for _, spot in ipairs(priestSpots) do parts.spots[#parts.spots + 1] = spot end
  end
  return parts
end

-- The unit that owns a pet header's unit: pet, partypetN or raidpetN
function ns.PetOwnerUnit(petUnit)
  if petUnit == "pet" then return "player" end
  return (petUnit:gsub("pet", "", 1))
end

-- Each channel of color, the given share of the way to a grey of the given shade
local function TowardGrey(color, shade, share)
  local function Mix(value) return value + (shade - value) * share end
  return { r = Mix(color.r), g = Mix(color.g), b = Mix(color.b) }
end

-- A member's health color: the class color, toned down toward dark grey
function ns.MutedColor(color) return TowardGrey(color, 0.15, 0.35) end

-- A pet's health color: its owner's muted color, a third of the way to mid grey
function ns.SofterColor(color) return TowardGrey(color, 0.5, 1 / 3) end

-- Anchor offsets are in the frame's own scaled units. Converting them keeps the frame's
-- top-left corner in the same place on screen when its scale changes.
function ns.RescaledOffset(offset, oldScale, newScale)
  return offset * oldScale / newScale
end
