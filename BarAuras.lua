-- HealWall: each bar's aura container, filled by the game from the rules in Auras.lua.
-- Containers are built with the bar, out of combat: building or enabling one in combat is
-- a hard error. Once built, their buttons can't be touched while auras are secret, so
-- everything is set up here and only the cure labels change later, out of combat.
local _, ns = ...

local TEXT_SIZE = 8
local CURABLE_EDGE = 3   -- the edge's colored band, before its 1-pixel black keyline
local COMPACT_CURABLE_EDGE = 2
local LOUD_EDGE = 4
local KEYLINE = 1
local DEBUFF_BORDER = 2
local COMPACT_DEBUFF_BORDER = 1
local RENEW_GREEN = { 0.25, 0.75, 0.35 }
local MENDING_GOLD = { 0.91, 0.77, 0.28 }
local SHIELD_WHITE, SHIELD_BORDER = { 0.9, 0.94, 1 }, { 0.35, 0.48, 0.72 }
local WEAKENED_SOUL_RED = { 0.63, 0.23, 0.16 }

local function Hex(red, green, blue) return CreateColor(red / 255, green / 255, blue / 255) end

-- Bright colors that stand out from the dark bar. The type is secret in combat, so the game
-- paints them from this map.
local DISPEL_COLORS = {
  Magic = Hex(0x2e, 0x8b, 0xff),
  Disease = Hex(0xff, 0xa3, 0x1a),
  Curse = Hex(0xb0, 0x4c, 0xff),
  Poison = Hex(0x3d, 0xdc, 0x3d),
}

local cureLabels = {}
local debuffLabels = {}   -- { button, text } for every debuff icon built

local function SmallText(button)
  local text = button:CreateFontString(nil, "OVERLAY")
  text:SetFont(GameFontHighlightSmall:GetFont(), TEXT_SIZE, "OUTLINE")
  return text
end

local function AddIcon(button, inset)
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", inset, -inset)
  icon:SetPoint("BOTTOMRIGHT", -inset, inset)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  button:SetIcon(icon)
end

local function AddTimeLeft(button)
  local text = SmallText(button)
  text:SetPoint("BOTTOMRIGHT", 1, -1)
  button:SetDurationText(text, {})
end

-- A white texture the game tints with the aura's dispel type color
local function AddTypeColor(button, texture)
  texture:SetColorTexture(1, 1, 1)
  button:AddDispelTypeTexture(texture, {
    style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
    customDispelColorMap = DISPEL_COLORS,
  })
end

-- Clicks fall through to the bar beneath, so they still cast on that player (D5). Hover
-- stays on only where the game's tooltip is wanted (D4). The game forbids the aura
-- buttons' scripts, so they can't be hooked: a pointer landing straight on a debuff icon
-- doesn't start the drag ring, though entering the bar or its drag area does.
local function PassClicksThrough(button, showsTooltip)
  button:SetMouseClickEnabled(false)
  button:SetMouseMotionEnabled(showsTooltip)
end

-- Plays once each time the button appears, such as a Prayer of Mending landing on this bar
local function AddFlash(button)
  local glow = button:CreateTexture(nil, "OVERLAY")
  glow:SetAllPoints()
  glow:SetColorTexture(1, 1, 1)
  glow:SetAlpha(0)
  local flash = button:CreateAnimationGroup()
  local fade = flash:CreateAnimation("Alpha")
  fade:SetTarget(glow)
  fade:SetFromAlpha(0.9)
  fade:SetToAlpha(0)
  fade:SetDuration(0.8)
  button:AddAuraShownAnimation(flash)
end

-- Dims and relights the whole button once as it appears
local function AddPulse(button)
  local pulse = button:CreateAnimationGroup()
  local dim = pulse:CreateAnimation("Alpha")
  dim:SetFromAlpha(1)
  dim:SetToAlpha(0.2)
  dim:SetDuration(0.25)
  dim:SetOrder(1)
  local relight = pulse:CreateAnimation("Alpha")
  relight:SetFromAlpha(0.2)
  relight:SetToAlpha(1)
  relight:SetDuration(0.25)
  relight:SetOrder(2)
  button:AddAuraShownAnimation(pulse)
end

local function BuildDebuffIcon(button)
  button:SetSize(ns.DEBUFF_ICON, ns.DEBUFF_ICON)
  local border = button:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints()
  AddTypeColor(button, border)
  AddIcon(button, DEBUFF_BORDER)
  AddTimeLeft(button)
  local label = SmallText(button)
  label:SetPoint("TOPLEFT", -1, 1)
  button:SetDispelTypeText(label, { customDispelTextMap = cureLabels })
  debuffLabels[#debuffLabels + 1] = { button = button, text = label }
  PassClicksThrough(button, true)
end

-- A compact bar's debuff: the icon in a thin border of its type color, too small for a
-- time or a cure label
local function BuildCompactDebuffIcon(button)
  button:SetSize(ns.COMPACT_DEBUFF_ICON, ns.COMPACT_DEBUFF_ICON)
  local border = button:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints()
  AddTypeColor(button, border)
  AddIcon(button, COMPACT_DEBUFF_BORDER)
  PassClicksThrough(button, true)
end

-- A compact bar's plain square in one color, with a thin border, shown while the aura is
local function MarkBuilder(color, borderColor)
  return function(button)
    local border = button:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(unpack(borderColor))
    local square = button:CreateTexture(nil, "ARTWORK")
    square:SetPoint("TOPLEFT", 1, -1)
    square:SetPoint("BOTTOMRIGHT", -1, 1)
    square:SetColorTexture(unpack(color))
    PassClicksThrough(button, false)
  end
end

local function BuildDebuffName(button)
  local name = SmallText(button)
  name:SetAllPoints()
  name:SetJustifyH("LEFT")
  name:SetWordWrap(false)
  button:SetSpellName(name)
  PassClicksThrough(button, false)
end

local SIDES = {
  { "TOPLEFT", "TOPRIGHT", "SetHeight" },
  { "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight" },
  { "TOPLEFT", "BOTTOMLEFT", "SetWidth" },
  { "TOPRIGHT", "BOTTOMRIGHT", "SetWidth" },
}
local INWARD = { TOPLEFT = { 1, -1 }, TOPRIGHT = { -1, -1 }, BOTTOMLEFT = { 1, 1 }, BOTTOMRIGHT = { -1, 1 } }

-- Four lines of one thickness running round the inside of the button, inset from its edge
local function AddOutline(button, inset, thickness)
  local lines = {}
  for _, side in ipairs(SIDES) do
    local line = button:CreateTexture(nil, "OVERLAY")
    for _, corner in ipairs({ side[1], side[2] }) do
      line:SetPoint(corner, INWARD[corner][1] * inset, INWARD[corner][2] * inset)
    end
    line[side[3]](line, thickness)
    lines[#lines + 1] = line
  end
  return lines
end

-- The bar's edge in the debuff's type color, with a black keyline inside it so the color
-- shows on any class color
local function EdgeBuilder(thickness, pulses)
  return function(button)
    for _, line in ipairs(AddOutline(button, 0, thickness)) do AddTypeColor(button, line) end
    for _, line in ipairs(AddOutline(button, thickness, KEYLINE)) do line:SetColorTexture(0, 0, 0) end
    if pulses then AddPulse(button) end
    PassClicksThrough(button, false)
  end
end

-- D7: a Loud debuff's edge is thicker and pulses once as it lights
local BuildLoudEdge = EdgeBuilder(LOUD_EDGE, true)

local function BuildTimedIcon(button)
  AddIcon(button, 1)
  AddTimeLeft(button)
  PassClicksThrough(button, false)
end

-- The game leaves a count of 1 blank by default, but the last charge matters (A3)
local function ChargesFormatter()
  local formatter = C_StringUtil.CreateNumericRuleFormatter()
  formatter:SetBreakpoints({ { threshold = 0, format = "" }, { threshold = 1, format = "%d" } })
  return formatter
end

local function BuildPrayerOfMending(button)
  AddIcon(button, 1)
  local charges = SmallText(button)
  charges:SetPoint("TOPRIGHT", 1, 1)
  button:SetApplicationCount(charges, { formatter = ChargesFormatter() })
  AddFlash(button)
  PassClicksThrough(button, false)
end

local NEWEST_FIRST = {
  sortMethod = AuraContainerSortMethod.AuraInstanceIDOnly,
  sortDirection = AuraContainerSortDirection.Reverse,
}

-- A spot showing one aura, the first by its sort, covering anchor
local function AddSlot(container, key, rule, anchor, build, sort)
  local frame = container:AddAuraSlot(key, rule.filter, {
    candidateFilters = rule.candidates,
    initializeFrame = build,
    sortMethod = sort and sort.sortMethod,
    sortDirection = sort and sort.sortDirection,
  })
  frame:SetAllPoints(anchor)
  return frame
end

-- How each aura spot is built: its rule (the spot's own name unless given), the area
-- Bar.lua reserved for it (when none, the health bar, so an edge leaves the mana strip
-- showing), its look and, for an edge, its frame level above the health bar's
local SPOTS = {
  debuffName = { rule = "curableDebuffs", area = "DebuffName", build = BuildDebuffName, sort = NEWEST_FIRST },
  curableEdge = {
    rule = "curableDebuffs", build = EdgeBuilder(CURABLE_EDGE), sort = NEWEST_FIRST, level = ns.CURABLE_EDGE_LEVEL,
  },
  compactCurableEdge = {
    rule = "curableDebuffs", build = EdgeBuilder(COMPACT_CURABLE_EDGE), sort = NEWEST_FIRST,
    level = ns.CURABLE_EDGE_LEVEL,
  },
  loudCrowdControl = { build = BuildLoudEdge, level = ns.LOUD_EDGE_LEVEL },
  loudBossOrRole = { build = BuildLoudEdge, level = ns.LOUD_EDGE_LEVEL },
  renew = { area = "Renew", build = BuildTimedIcon },
  weakenedSoul = { area = "WeakenedSoul", build = BuildTimedIcon },
  prayerOfMending = { area = "PrayerOfMending", build = BuildPrayerOfMending },
  renewMark = { rule = "renew", area = "Renew", build = MarkBuilder(RENEW_GREEN, { 0, 0, 0 }) },
  prayerOfMendingMark = {
    rule = "prayerOfMending", area = "PrayerOfMending", build = MarkBuilder(MENDING_GOLD, { 1, 1, 1 }),
  },
  shieldMark = { rule = "powerWordShield", area = "Shield", build = MarkBuilder(SHIELD_WHITE, SHIELD_BORDER) },
  weakenedSoulMark = {
    rule = "weakenedSoul", area = "WeakenedSoul", build = MarkBuilder(WEAKENED_SOUL_RED, { 0, 0, 0 }),
  },
}

-- Builds the bar's container into the areas Bar.lua reserved, with the spots its parts list
function ns.AddBarAuras(bar)
  local areas = bar.AuraAreas
  local container = CreateFrame("AuraContainer", nil, bar.Health, "CustomAuraContainerTemplate")
  container:SetPoint("BOTTOMRIGHT", areas.Debuffs)
  container:SetFlowLayoutAnchorPoint("BOTTOMRIGHT")
  container:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Left, AnchorUtil.FlowDirection.Up)
  -- The header hasn't given every bar a unit yet; a hidden bar's container shows nothing
  container:SetUnit(bar.unit or "player")
  -- Its icons sit a level above it, over the edges and the aggro corner
  local healthLevel = bar.Health:GetFrameLevel()
  container:SetFrameLevel(healthLevel + ns.AURA_LEVEL)

  local rules = ns.AURA_RULES
  local debuffs = rules.curableDebuffs
  local icon = bar.parts.debuffIcon
  container:AddAuraGroup("curableDebuffs", debuffs.filter, {
    maxFrameCount = bar.parts.maxDebuffs,
    candidateFilters = debuffs.candidates,
    sortMethod = NEWEST_FIRST.sortMethod,
    sortDirection = NEWEST_FIRST.sortDirection,
    initializeFrame = bar.parts.isCompact and BuildCompactDebuffIcon or BuildDebuffIcon,
    layout = { elementWidth = icon, elementHeight = icon, elementSpacing = ns.DEBUFF_SPACING },
  })
  for _, key in ipairs(bar.parts.spots) do
    local spot = SPOTS[key]
    local anchor = spot.area and areas[spot.area] or bar.Health
    local frame = AddSlot(container, key, rules[spot.rule or key], anchor, spot.build, spot.sort)
    if spot.level then frame:SetFrameLevel(healthLevel + spot.level) end
  end

  container:SetEnabled(true)
  bar.Auras = container
end

-- Gives every debuff icon, built now or later, the labels for the current bindings. Only
-- out of combat: the icons can't be touched while auras are secret.
function ns.SetCureLabels(labels)
  cureLabels = labels
  for _, label in ipairs(debuffLabels) do
    label.button:SetDispelTypeText(label.text, { customDispelTextMap = labels })
  end
end
