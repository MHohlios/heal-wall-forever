-- HealWall: each bar's aura container, filled by the game from the rules in Auras.lua.
-- Containers are built with the bar, out of combat: building or enabling one in combat is
-- a hard error. Once built, their buttons can't be touched while auras are secret, so
-- everything is set up here and only the cure labels change later, out of combat.
local _, ns = ...

local TEXT_SIZE = 8
local CURABLE_EDGE = 3   -- the edge's colored band, before its 1-pixel black keyline
local COMPACT_CURABLE_EDGE = 2
local LOUD_EDGE = 4
local COMPACT_LOUD_EDGE = 3
local CHARM_TEXT_SIZE, COMPACT_CHARM_TEXT_SIZE = 7, 5
local KEYLINE = 1
local DEBUFF_BORDER = 2
local COMPACT_DEBUFF_BORDER = 1
local RENEW_GREEN = { 0.25, 0.75, 0.35 }
local MENDING_GOLD = { 0.91, 0.77, 0.28 }
local SHIELD_WHITE, SHIELD_BORDER = { 0.9, 0.94, 1 }, { 0.35, 0.48, 0.72 }
local WEAKENED_SOUL_RED = { 0.63, 0.23, 0.16 }
local BAR_BACKGROUND = { 0.08, 0.08, 0.08 }   -- as Bar.lua's, behind the health bar
local UNCURABLE_GREY = { 0x9a / 255, 0xa0 / 255, 0xa6 / 255 }   -- can't dispel: heal through it
local CHARM_MAGENTA = { 0x8a / 255, 0x1f / 255, 0x5c / 255 }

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
local curableMarks = {}   -- { edge, cover = textures, fill = texture } for every curable edge built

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

-- Four lines of one thickness running round the inside of the button, inset from its edge,
-- in the overlay layer unless given another
local function AddOutline(button, inset, thickness, layer)
  local lines = {}
  for _, side in ipairs(SIDES) do
    local line = button:CreateTexture(nil, layer or "OVERLAY")
    for _, corner in ipairs({ side[1], side[2] }) do
      line:SetPoint(corner, INWARD[corner][1] * inset, INWARD[corner][2] * inset)
    end
    line[side[3]](line, thickness)
    lines[#lines + 1] = line
  end
  return lines
end

-- The bar's edge in the debuff's type color, or in color when given, with a black keyline
-- inside it so the color shows on any class color. Returns its textures.
local function AddEdge(frame, thickness, color)
  local textures = AddOutline(frame, 0, thickness)
  for _, line in ipairs(textures) do
    if color then line:SetColorTexture(unpack(color)) else AddTypeColor(frame, line) end
  end
  for _, line in ipairs(AddOutline(frame, thickness, KEYLINE)) do
    line:SetColorTexture(0, 0, 0)
    textures[#textures + 1] = line
  end
  return textures
end

-- D7 and D10: a Loud debuff's edge is thicker and pulses once as it lights
local function LoudEdgeBuilder(thickness)
  return function(button)
    AddEdge(button, thickness)
    AddPulse(button)
    PassClicksThrough(button, false)
  end
end
local BuildLoudEdge = LoudEdgeBuilder(LOUD_EDGE)
local BuildCompactLoudEdge = LoudEdgeBuilder(COMPACT_LOUD_EDGE)

-- D12: the curable edge, or the Whole-bar look: the health fill in the type color
local function ShowCurableLook(mark)
  local wholeBar = HealWallDB.curableDebuffLook == "bar"
  for _, line in ipairs(mark.edge) do line:SetAlpha(wholeBar and 0 or 1) end
  for _, line in ipairs(mark.cover) do line:SetAlpha(wholeBar and 1 or 0) end
  mark.fill:SetAlpha(wholeBar and 1 or 0)
end

-- The curable edge, with the Whole-bar color over the health fill, shown as the saved look
-- says. Under the color, the bar's background hides the lower marks' edges, as the
-- curable edge does.
local function CurableEdgeBuilder(thickness)
  return function(button, bar)
    local mark = { edge = AddEdge(button, thickness), cover = AddOutline(button, 0, thickness + KEYLINE, "BORDER") }
    for _, line in ipairs(mark.cover) do line:SetColorTexture(unpack(BAR_BACKGROUND)) end
    mark.fill = button:CreateTexture(nil, "ARTWORK")
    mark.fill:SetAllPoints(bar.Health:GetStatusBarTexture())
    AddTypeColor(button, mark.fill)
    ShowCurableLook(mark)
    curableMarks[#curableMarks + 1] = mark
    PassClicksThrough(button, false)
  end
end

-- D9: a grey edge for a debuff I can't cure
local function UncurableEdgeBuilder(thickness)
  return function(button)
    AddEdge(button, thickness, UNCURABLE_GREY)
    PassClicksThrough(button, false)
  end
end
local BuildUncurableEdge = UncurableEdgeBuilder(CURABLE_EDGE)
local BuildCompactUncurableEdge = UncurableEdgeBuilder(COMPACT_CURABLE_EDGE)

-- ...and on a big bar its icon in a grey border, with its time left
local function BuildUncurableIcon(button)
  button:SetSize(ns.DEBUFF_ICON, ns.DEBUFF_ICON)
  local border = button:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints()
  border:SetColorTexture(unpack(UNCURABLE_GREY))
  AddIcon(button, DEBUFF_BORDER)
  AddTimeLeft(button)
  PassClicksThrough(button, true)
end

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

-- A spot showing one aura, the first by its sort, covering anchor. build gets the button
-- and the bar.
local function AddSlot(bar, key, rule, anchor, build, sort)
  local frame = bar.Auras:AddAuraSlot(key, rule.filter, {
    candidateFilters = rule.candidates,
    initializeFrame = function(button) build(button, bar) end,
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
    rule = "curableDebuffs", build = CurableEdgeBuilder(CURABLE_EDGE), sort = NEWEST_FIRST,
    level = ns.CURABLE_EDGE_LEVEL,
  },
  compactCurableEdge = {
    rule = "curableDebuffs", build = CurableEdgeBuilder(COMPACT_CURABLE_EDGE), sort = NEWEST_FIRST,
    level = ns.CURABLE_EDGE_LEVEL,
  },
  loudCrowdControl = { build = BuildLoudEdge, level = ns.LOUD_EDGE_LEVEL },
  loudBossOrRole = { build = BuildLoudEdge, level = ns.LOUD_EDGE_LEVEL },
  loudPriority = { build = BuildLoudEdge, level = ns.LOUD_EDGE_LEVEL },
  compactLoudCrowdControl = { rule = "loudCrowdControl", build = BuildCompactLoudEdge, level = ns.LOUD_EDGE_LEVEL },
  compactLoudBossOrRole = { rule = "loudBossOrRole", build = BuildCompactLoudEdge, level = ns.LOUD_EDGE_LEVEL },
  compactLoudPriority = { rule = "loudPriority", build = BuildCompactLoudEdge, level = ns.LOUD_EDGE_LEVEL },
  uncurableCrowdControl = { build = BuildUncurableEdge, level = ns.UNCURABLE_LEVEL },
  uncurablePriority = { build = BuildUncurableEdge, level = ns.UNCURABLE_LEVEL },
  compactUncurableCrowdControl = {
    rule = "uncurableCrowdControl", build = BuildCompactUncurableEdge, level = ns.UNCURABLE_LEVEL,
  },
  compactUncurablePriority = {
    rule = "uncurablePriority", build = BuildCompactUncurableEdge, level = ns.UNCURABLE_LEVEL,
  },
  -- A grey debuff's name on the status line, over a Whole-bar color and under the icons
  uncurableCrowdControlName = {
    rule = "uncurableCrowdControl", area = "UncurableName", build = BuildDebuffName, sort = NEWEST_FIRST,
    level = ns.LABEL_LEVEL,
  },
  uncurablePriorityName = {
    rule = "uncurablePriority", area = "UncurableName", build = BuildDebuffName, sort = NEWEST_FIRST,
    level = ns.LABEL_LEVEL,
  },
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

  bar.Auras = container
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
  -- D9: a grey debuff's icon comes next in the same row, left of the curable ones
  if bar.parts.showsUncurableIcons then
    for _, key in ipairs({ "uncurableCrowdControl", "uncurablePriority" }) do
      local rule = rules[key]
      container:AddAuraGroup(key .. "Icon", rule.filter, {
        maxFrameCount = 1,
        candidateFilters = rule.candidates,
        sortMethod = NEWEST_FIRST.sortMethod,
        sortDirection = NEWEST_FIRST.sortDirection,
        initializeFrame = BuildUncurableIcon,
        layout = { elementWidth = icon, elementHeight = icon, groupSpacing = ns.DEBUFF_SPACING },
      })
    end
  end
  for _, key in ipairs(bar.parts.spots) do
    local spot = SPOTS[key]
    local anchor = spot.area and areas[spot.area] or bar.Health
    local frame = AddSlot(bar, key, rules[spot.rule or key], anchor, spot.build, spot.sort)
    if spot.level then frame:SetFrameLevel(healthLevel + spot.level) end
  end

  container:SetEnabled(true)
end

-- Saves how curable debuffs show, "edge" or "bar", and shows every bar's that way now, or
-- when combat ends: the aura buttons can't be touched while auras are secret
function ns.SetCurableDebuffLook(look)
  HealWallDB.curableDebuffLook = look
  ns.WhenOutOfCombat("curableDebuffLook", function()
    for _, mark in ipairs(curableMarks) do ShowCurableLook(mark) end
  end)
end

-- A plain frame over the health bar, at a level above it, hidden until shown
local function NewMarkFrame(bar, level)
  local frame = CreateFrame("Frame", nil, bar.Health)
  frame:SetAllPoints(bar.Health)
  frame:SetFrameLevel(bar.Health:GetFrameLevel() + level)
  frame:SetAlpha(0)
  return frame
end

-- D13: a magenta edge, and an "MC" tag where the status goes, over a Whole-bar color.
-- Bar.lua sets their alpha from whether the unit is charmed.
function ns.AddCharmMark(bar)
  local isCompact = bar.parts.isCompact
  local mark = NewMarkFrame(bar, ns.CHARM_LEVEL)
  AddEdge(mark, isCompact and COMPACT_CURABLE_EDGE or CURABLE_EDGE, CHARM_MAGENTA)
  local tagFrame = NewMarkFrame(bar, ns.CHARM_TAG_LEVEL)
  local tag = tagFrame:CreateFontString(nil, "OVERLAY")
  tag:SetFont(GameFontHighlightSmall:GetFont(), isCompact and COMPACT_CHARM_TEXT_SIZE or CHARM_TEXT_SIZE)
  tag:SetPoint("BOTTOMLEFT", bar.Status, "BOTTOMLEFT", 2, 1)
  tag:SetText("MC")
  local back = tagFrame:CreateTexture(nil, "ARTWORK")
  back:SetPoint("TOPLEFT", tag, "TOPLEFT", -1, 0)
  back:SetPoint("BOTTOMRIGHT", tag, "BOTTOMRIGHT", 1, 0)
  back:SetColorTexture(unpack(CHARM_MAGENTA))
  local border = tagFrame:CreateTexture(nil, "BORDER")
  border:SetPoint("TOPLEFT", back, "TOPLEFT", -KEYLINE, KEYLINE)
  border:SetPoint("BOTTOMRIGHT", back, "BOTTOMRIGHT", KEYLINE, -KEYLINE)
  border:SetColorTexture(0, 0, 0)
  bar.Charm, bar.CharmTag = mark, tagFrame
end

-- Gives every debuff icon, built now or later, the labels for the current bindings. Only
-- out of combat: the icons can't be touched while auras are secret.
function ns.SetCureLabels(labels)
  cureLabels = labels
  for _, label in ipairs(debuffLabels) do
    label.button:SetDispelTypeText(label.text, { customDispelTextMap = labels })
  end
end
