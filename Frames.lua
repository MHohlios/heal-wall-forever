-- HealWall: the group display, inside a root frame that is dragged and scaled. My group is
-- one column of big bars, and the root is its size and place. In a raid the other seven
-- groups sit beside it as compact columns, right of it or, mirrored, left of it, four across
-- and two rows down in group-number order. In the "big" raid layout (ns.RaidLayout) they
-- are as big as my group instead, four to a row with mine first. In the "small" layout every
-- group is compact, mine too, four to a row with mine first. Each column is a secure group
-- header with a pet header under it. The second row starts under the lowest bar of the
-- first, pets included, so its labels line up.
--
-- Headers can only be refiltered or moved out of combat, except by secure code as the
-- second row is when pets and players come and go. So each column keeps its slot
-- and only its group filter changes: when I move to another group, my column takes the
-- new group and the other columns take the rest, once combat ends. A header sizes its bars
-- only as it creates them, so each other group has a column in each layout, and my group a
-- big one and a compact one, all always placed; the columns of the layouts not in use show
-- nobody, as an empty group's, and hide, so no bar ever changes size or parts.
local _, ns = ...

local RING_WIDTH = 4
local RING_RESTING = { 0, 0, 0, 0.35 }
local RING_POINTED = { 1, 1, 1, 0.55 }
local MY_LABEL_SIZE = 9
local COMPACT_LABEL_SIZE = 8
local MY_LABEL_COLOR = { 1, 0.82, 0 }
local OTHERS_LABEL_COLOR = { 0.91, 0.91, 0.91 }

local root, ring
-- My group's column first, then my compact column, the compact columns, the big ones and the
-- small layout's, each in slot order.
-- Each has its players' and pets' headers and bars, the label above its first bar, its
-- width, the gap beside it on the raid groups' side and the room its label takes above the
-- players.
local columns = {}
local compactColumns, bigColumns, smallColumns = {}, {}, {}   -- the other groups' columns in each layout
local mySmallColumn  -- my group's compact column, in the "small" layout
local appliedGroup   -- the group my column was last set to show
local raidLayout     -- the layout last applied, "mine", "big" or "small"
local raidSide       -- the side the other columns were last placed on, "right" or "left"
local buttonRoom = 0 -- the room the buff button and consumable row take above the display
local rowWidth = 0   -- a full consumable row's width

local function PlaceRoot()
  root:ClearAllPoints()
  root:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", HealWallDB.x, HealWallDB.y)
  ns.PlaceClickTooltip()   -- beside the display's new place or scale
end

local function SavePosition()
  root:StopMovingOrSizing()
  HealWallDB.x, HealWallDB.y = root:GetLeft(), root:GetTop()
  PlaceRoot()
end

local function IsFilled(header)
  return header:GetAttribute("child1"):IsVisible()
end

-- The bottom of a filled column's last bar, its pets' if any are out
local function ColumnBottom(column)
  return (IsFilled(column.pets) and column.pets or column.players):GetBottom()
end

-- The display's edges in its own units: the root's top and left, the outer edges of the
-- columns with anyone in them and the bottom of the tallest column, pets included, or the
-- root's own while none has anyone. Empty columns and pet rows take no room, nor does the
-- root past my compact column in the "small" layout. A header fits its height to its shown
-- bars. Returns nothing while a rect is unresolved, as a header's is mid-layout.
local function DisplayBounds()
  local left, top = root:GetLeft(), root:GetTop()
  if not (left and top) then return end
  local right, bottom
  for _, column in ipairs(columns) do
    if IsFilled(column.players) then
      local columnLeft, columnRight = column.players:GetLeft(), column.players:GetRight()
      local columnTop, columnBottom = column.players:GetTop(), ColumnBottom(column)
      if not (columnLeft and columnRight and columnTop and columnBottom) then return end
      left = math.min(left, columnLeft)
      right = math.max(right or columnRight, columnRight)
      bottom = math.min(bottom or columnBottom, columnBottom)
    end
  end
  if not right then right, bottom = root:GetRight(), root:GetBottom() end
  if not (right and bottom) then return end
  return left, right, top, bottom
end

local function ColorRing(color)
  for _, edge in ipairs(ring.Edges) do edge.Fill:SetColorTexture(unpack(color)) end
end

local function IsPointerOverAny(areas)
  for _, area in ipairs(areas) do
    if area:IsShown() and area:IsMouseOver() then return true end
  end
  return false
end

local function IsPointerOverDisplay()
  return IsPointerOverAny(ring.Edges) or IsPointerOverAny(ring.Columns)
end

local function HideRingOnceThePointerLeaves(self)
  if IsPointerOverDisplay() then return end
  self:SetAlpha(0)
  self:SetScript("OnUpdate", nil)
end

-- Shows the unlocked ring while the pointer is over the display, bars and their gaps
-- included. Entering a drag area, a bar or a bar's debuff icon starts it, and it watches
-- each frame only until the pointer leaves the display. Moving between areas or onto a
-- bar keeps it watching, so it never flickers.
local function ShowRingWhilePointed()
  if not (ring:IsShown() and IsPointerOverDisplay()) then return end
  ring:SetAlpha(1)
  ring:SetScript("OnUpdate", HideRingOnceThePointerLeaves)
end
ns.ShowRingWhilePointed = ShowRingWhilePointed

-- Where the display is dragged from. The ring stays a plain frame without the mouse, so
-- the empty space under a short column still lets clicks through to the world.
local function NewDragArea()
  local area = CreateFrame("Frame", nil, ring)
  area:EnableMouse(true)
  area:RegisterForDrag("LeftButton")
  area:SetScript("OnDragStart", function()
    if not InCombatLockdown() then root:StartMoving() end
  end)
  area:SetScript("OnDragStop", function()
    ns.WhenOutOfCombat("position", SavePosition)
  end)
  area:SetScript("OnEnter", function()
    ShowRingWhilePointed()
    ColorRing(RING_POINTED)
    SetCursor("UI_MOVE_CURSOR")
  end)
  area:SetScript("OnLeave", function()
    ColorRing(RING_RESTING)
    SetCursor(nil)
  end)
  return area
end

-- Draws the ring as four edges that don't overlap, so the corners aren't darker
local function AddRingEdges()
  local function Edge(firstPoint, firstOffsetY, secondPoint, secondOffsetY)
    local edge = NewDragArea()
    edge:SetPoint(firstPoint, 0, firstOffsetY)
    edge:SetPoint(secondPoint, 0, secondOffsetY)
    edge.Fill = edge:CreateTexture(nil, "BORDER")
    edge.Fill:SetAllPoints()
    return edge
  end
  ring.Edges = {
    Edge("TOPLEFT", 0, "TOPRIGHT", 0),
    Edge("BOTTOMLEFT", 0, "BOTTOMRIGHT", 0),
    Edge("TOPLEFT", -RING_WIDTH, "BOTTOMLEFT", RING_WIDTH),
    Edge("TOPRIGHT", -RING_WIDTH, "BOTTOMRIGHT", RING_WIDTH),
  }
  ring.Edges[1]:SetHeight(RING_WIDTH)
  ring.Edges[2]:SetHeight(RING_WIDTH)
  ring.Edges[3]:SetWidth(RING_WIDTH)
  ring.Edges[4]:SetWidth(RING_WIDTH)
end

-- An invisible drag area behind each column's label and bars, and the column gap beside it
-- on the raid groups' side, so the thin gaps between bars drag too. The bars sit above it
-- and keep their clicks.
local function AddColumnAreas()
  for index in ipairs(columns) do
    ring.Columns[index] = NewDragArea()
  end
end

-- The ring sits RING_WIDTH outside the display on every side, and each filled column's
-- drag area reaches from its label down to its last bar. The outermost column on the raid
-- groups' side has no gap past it, so its area stops inside the ring. An unresolved rect
-- leaves the ring as it is; the next resize or roster refresh fits it.
local function FitRing()
  local left, right, top, bottom = DisplayBounds()
  if not left then return end
  ring:SetPoint("TOPLEFT", root, "TOPLEFT", left - root:GetLeft() - RING_WIDTH, RING_WIDTH)
  ring:SetSize(right - left + 2 * RING_WIDTH, top - bottom + 2 * RING_WIDTH)
  local isLeft = raidSide == "left"
  for index, area in ipairs(ring.Columns) do
    local column = columns[index]
    local filled = IsFilled(column.players)
    area:SetShown(filled)
    if filled then
      local players = column.players
      local isOutermost = isLeft and players:GetLeft() <= left or not isLeft and players:GetRight() >= right
      local gap = isOutermost and 0 or column.gap
      area:SetPoint("TOPLEFT", players, "TOPLEFT", isLeft and -gap or 0, column.labelSpace)
      area:SetSize(column.width + gap, players:GetTop() + column.labelSpace - ColumnBottom(column))
    end
  end
  ns.PlaceClickTooltip()   -- beside the display's new edges
end

-- A thin ring around the display, and the gaps between its bars, are where it's dragged
-- from, only while unlocked. It is a plain frame, so it can resize in combat as pets and
-- players come and go. The root holds protected frames, so the root itself can't resize
-- or move in combat.
local function CreateRing()
  ring = CreateFrame("Frame", "HealWallDragRing", root)
  ring:SetPoint("TOPLEFT", root, "TOPLEFT", -RING_WIDTH, RING_WIDTH)
  ring:SetFrameLevel(root:GetFrameLevel())
  AddRingEdges()
  ring.Columns = {}   -- the columns' drag areas, added once the columns are built
  ColorRing(RING_RESTING)
  ring:SetAlpha(0)
end

-- Builds a header's five bars before combat, so no bar or aura container is ever created
-- in combat. A starting index of 1 - GROUP_SIZE makes the header lay out GROUP_SIZE
-- buttons whatever the group's size; the pet header lays out its buttons the same way.
-- A bar sits over its column's drag area, so entering it shows the ring too. Adds them to
-- bars, so they are found without asking the header.
local function CreateBars(header, isPet, isCompact, bars)
  header:SetAttribute("startingIndex", 1 - ns.GROUP_SIZE)
  for i = 1, ns.GROUP_SIZE do
    local bar = header:GetAttribute("child" .. i)
    ns.SetUpBar(bar, isPet, isCompact)
    bar:HookScript("OnEnter", ShowRingWhilePointed)
    bars[#bars + 1] = bar
  end
  header:SetAttribute("startingIndex", 1)
end

local function NewHeader(name, template, attributes)
  local header = CreateFrame("Frame", name, root, template)
  for key, value in pairs(attributes) do
    header:SetAttribute(key, value)
  end
  return header
end

-- The group's name above the column's first bar, which the header always puts on top and
-- hides with the rest when the group is empty. On the button, not its faded content.
local function AddLabel(column, kind)
  local label = column.players:GetAttribute("child1"):CreateFontString(nil, "OVERLAY")
  label:SetFont(GameFontHighlightSmall:GetFont(), kind == "compact" and COMPACT_LABEL_SIZE or MY_LABEL_SIZE)
  label:SetTextColor(unpack(kind == "mine" and MY_LABEL_COLOR or OTHERS_LABEL_COLOR))
  label:SetPoint("BOTTOMLEFT", column.players:GetAttribute("child1"), "TOPLEFT", 0, ns.ROW_GAP)
  column.label = label
end

-- One group's players with its pets right under them, so the column grows down as pets
-- come out. With no pets the pet header shrinks to nothing. Kind is "mine", "big" or
-- "compact", as in ns.HeaderAttributes.
local function NewColumn(name, group, kind)
  local isCompact = kind == "compact"
  local players = NewHeader("HealWall" .. name, "SecureGroupHeaderTemplate", ns.HeaderAttributes(group, kind))
  local pets = NewHeader("HealWall" .. name .. "Pets", "SecureGroupPetHeaderTemplate",
    ns.PetHeaderAttributes(group, kind))
  pets:SetPoint("TOPLEFT", players, "BOTTOMLEFT", 0, -ns.ROW_GAP)
  players:Show()
  pets:Show()
  local bars = {}
  CreateBars(players, false, isCompact, bars)
  CreateBars(pets, true, isCompact, bars)
  local labelHeight = isCompact and ns.COMPACT_LABEL_HEIGHT or ns.LABEL_HEIGHT
  local column = {
    players = players, pets = pets, bars = bars,
    width = isCompact and ns.COMPACT_WIDTH or ns.BAR_WIDTH,
    gap = isCompact and ns.COMPACT_COLUMN_GAP or ns.PANEL_GAP,
    labelSpace = labelHeight + ns.ROW_GAP,
  }
  AddLabel(column, kind)
  return column
end

-- Another group's column, compact or big
local function AddOtherColumn(others, name, group, kind)
  local column = NewColumn(name, group, kind)
  others[#others + 1] = column
  columns[#columns + 1] = column
end

-- My group compact, first in the small layout's grid at the root's top left, its label
-- gold as my big column's. ApplyRaidLayout decides whom it shows.
local function AddMySmallColumn(group)
  local column = NewColumn("MyGroupSmall", group, "compact")
  column.label:SetTextColor(unpack(MY_LABEL_COLOR))
  column.players:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -column.labelSpace)
  columns[#columns + 1] = column
  mySmallColumn = column
end

-- Places a second row under the lowest bar of the row above it, pets included, so the
-- row's labels line up. Each second-row column hangs from the column above it. Restricted
-- code, run by the row's handler as self, so it moves the row in combat too. The game
-- refuses restricted code with the word "function" anywhere in it, comments included. The
-- handler's attributes: frame refs "abovePlayersN", "abovePetsN" and "belowN", each column
-- above's "aboveTopN" under the root's top, each column below's "belowLabelSpaceN", the
-- "barGap" between bars and the "rowGap" between the rows. An empty column takes no height.
local PLACE_ROW = [[
  local barGap = self:GetAttribute("barGap")
  local lowest, column = 0, 1
  while self:GetFrameRef("abovePlayers" .. column) do
    local bottom = self:GetAttribute("aboveTop" .. column) + barGap
    for part = 1, 2 do
      local header = self:GetFrameRef((part == 1 and "abovePlayers" or "abovePets") .. column)
      local shown, index = 0, 1
      local bar = header:GetFrameRef("child1")
      while bar do
        if bar:IsShown() then
          bottom = bottom + bar:GetHeight() + (shown > 0 and barGap or 0)
          shown = shown + 1
        end
        index = index + 1
        bar = header:GetFrameRef("child" .. index)
      end
    end
    lowest = max(lowest, bottom)
    column = column + 1
  end
  column = 1
  local below = self:GetFrameRef("below1")
  while below do
    local labelTop = lowest + self:GetAttribute("rowGap") - self:GetAttribute("aboveTop" .. column)
    below:SetPoint("TOPLEFT", self:GetFrameRef("abovePlayers" .. column), "TOPLEFT", 0,
      -(labelTop + self:GetAttribute("belowLabelSpace" .. column)))
    column = column + 1
    below = self:GetFrameRef("below" .. column)
  end
]]

-- Run by a bar above as it shows or hides, with the row's handler as control
local MOVE_ROW = [[control:RunAttribute("placeRow")]]

local secondRows = {}   -- the compact, the big and the small layout's

-- A row of columns under the row above, its columns in the same places. A secure handler
-- places it, again whenever a bar above shows or hides as players and pets come and go,
-- so it follows them in combat too. Out of combat only.
local function AddSecondRow(above, below, rowGap)
  local handler = CreateFrame("Frame", nil, root, "SecureHandlerBaseTemplate")
  handler:SetAttribute("placeRow", PLACE_ROW)
  handler:SetAttribute("barGap", ns.ROW_GAP)
  handler:SetAttribute("rowGap", rowGap)
  for index, column in ipairs(above) do
    handler:SetFrameRef("abovePlayers" .. index, column.players)
    handler:SetFrameRef("abovePets" .. index, column.pets)
    for _, header in ipairs({ column.players, column.pets }) do
      for i = 1, ns.GROUP_SIZE do
        local bar = header:GetAttribute("child" .. i)
        handler:WrapScript(bar, "OnShow", MOVE_ROW)
        handler:WrapScript(bar, "OnHide", MOVE_ROW)
      end
    end
  end
  for index, column in ipairs(below) do
    handler:SetFrameRef("below" .. index, column.players)
    handler:SetAttribute("belowLabelSpace" .. index, column.labelSpace)
  end
  secondRows[#secondRows + 1] = { handler = handler, above = above }
end

-- Places the second rows under where the columns above start now. Out of combat only.
local function PlaceSecondRows()
  for _, row in ipairs(secondRows) do
    for index, column in ipairs(row.above) do
      row.handler:SetAttribute("aboveTop" .. index, column.labelSpace)
    end
    row.handler:Execute(PLACE_ROW)
  end
end

-- The compact layout's second row under its first; the big layout's under my column and
-- the first three others, and the small layout's under my compact column and its first three
local function AddSecondRows()
  local perRow = ns.COMPACT_COLUMNS
  AddSecondRow({ unpack(compactColumns, 1, perRow) }, { unpack(compactColumns, perRow + 1) }, ns.COMPACT_ROW_GAP)
  AddSecondRow({ columns[1], unpack(bigColumns, 1, perRow - 1) }, { unpack(bigColumns, perRow) }, ns.PANEL_GAP)
  AddSecondRow({ mySmallColumn, unpack(smallColumns, 1, perRow - 1) }, { unpack(smallColumns, perRow) },
    ns.COMPACT_ROW_GAP)
end

-- A compact column in the first row hangs from the root, on the raid groups' side of my
-- column. One in the second row hangs from the column above it, as AddSecondRow places it.
local function PlaceCompactColumn(index)
  local column = compactColumns[index]
  local row, place = ns.CompactSlot(index)
  if row == 0 then
    column.players:SetPoint("TOPLEFT", root, "TOPLEFT", ns.CompactColumnX(place, raidSide), -column.labelSpace)
  end
end

-- A big column hangs the same way, the second row's first from my column
local function PlaceBigColumn(index)
  local column = bigColumns[index]
  local row, x = ns.BigSlot(index, raidSide)
  if row == 0 then
    column.players:SetPoint("TOPLEFT", root, "TOPLEFT", x, -column.labelSpace)
  end
end

-- And a small one, the second row's first from my compact column
local function PlaceSmallColumn(index)
  local column = smallColumns[index]
  local row, x = ns.SmallSlot(index, raidSide)
  if row == 0 then
    column.players:SetPoint("TOPLEFT", root, "TOPLEFT", x, -column.labelSpace)
  end
end

-- Out of combat only
local function PlaceOtherColumns()
  raidSide = HealWallDB.raidSide
  for index = 1, #compactColumns do
    PlaceCompactColumn(index)
    PlaceBigColumn(index)
    PlaceSmallColumn(index)
  end
end

local IN_RAID = { "showRaid" }
-- In a raid a header that doesn't show the raid shows my party, or me alone, if it may
-- (GetGroupHeaderType in SecureGroupHeaders.lua), so only one of my columns may show any.
-- The one that does shows them all, so I stay shown if the raid ends in combat.
local EVERYWHERE = { "showRaid", "showParty", "showPlayer", "showSolo" }

-- Shows whom the keys name in a column, or nobody. A column showing nobody hides its
-- headers once they have emptied their bars, as the game lays out only visible headers
-- again on each roster, name or pet event (SecureGroupHeader_OnEvent).
local function ShowColumn(column, keys, shown)
  local headers = { column.players, column.pets }
  for _, header in ipairs(headers) do
    if shown then header:Show() end
    for _, key in ipairs(keys) do header:SetAttribute(key, shown) end
    if not shown then header:Hide() end
  end
end

-- My compact column's width in the small layout, my big one's otherwise
local function MyColumnWidth()
  return raidLayout == "small" and ns.COMPACT_WIDTH or ns.BAR_WIDTH
end

-- The buff button, its tiles and the consumable row line up with my column's left edge, or
-- on the left side with its right edge, to grow left over the raid groups. Out of combat
-- only: they are secure.
local function PlaceAboveMyColumn()
  local alignsRight = raidSide == "left"
  ns.PlaceConsumableRow(alignsRight, MyColumnWidth())
  ns.PlaceBuffButton(alignsRight, MyColumnWidth())
end

-- Shows the other groups in the columns of the layout that applies, and nobody in the
-- other layouts', as in an empty group's. In the small layout my compact column shows my
-- group instead of my big one. Out of combat only.
local function ApplyRaidLayout(inRaid)
  local layout = ns.RaidLayout(inRaid, GetNumGroupMembers(), HealWallDB.smallRaidLayout, HealWallDB.bigRaidLayout)
  if layout == raidLayout then return end
  raidLayout = layout
  PlaceAboveMyColumn()
  for index = 1, #compactColumns do
    ShowColumn(compactColumns[index], IN_RAID, layout == "mine")
    ShowColumn(bigColumns[index], IN_RAID, layout == "big")
    ShowColumn(smallColumns[index], IN_RAID, layout == "small")
  end
  ShowColumn(columns[1], EVERYWHERE, layout ~= "small")
  ShowColumn(mySmallColumn, EVERYWHERE, layout == "small")
end

-- My group in a raid, from the roster; group 1, the whole party, otherwise. Nil when the
-- game keeps my raid index secret or the roster has no group for me yet, so the display
-- stays as it is.
local function MyGroup()
  if not IsInRaid() then return 1 end
  local index = UnitInRaid("player")
  if issecretvalue(index) then return nil end
  return select(3, GetRaidRosterInfo(index))
end

local function ShowGroup(column, group)
  column.players:SetAttribute("groupFilter", tostring(group))
  column.pets:SetAttribute("groupFilter", tostring(group))
end

-- Keeps my column and the room above it for the buff button and consumables on screen,
-- and, in a raid on the left side, the raid groups' first row too. A full consumable row
-- reaches past the root's right edge on the right side, or past my column's left edge on
-- the left side, where it lines up with my column's right edge; the button and its tiles
-- are never wider than a big bar. In the big and small layouts the first row is kept on
-- screen on the right side as well: its last column's right edge past the root's, which is
-- as wide as my big column. Out of combat only.
local function ClampToScreen(inRaid)
  local lastPlace = ns.COMPACT_COLUMNS - 1
  local layout = inRaid and raidLayout
  local aboveWidth = math.max(rowWidth, ns.BAR_WIDTH)
  local left, right = 0, aboveWidth - ns.BAR_WIDTH
  if raidSide == "left" then left, right = MyColumnWidth() - aboveWidth, 0 end
  if layout == "big" then
    local _, x = ns.BigSlot(lastPlace, raidSide)
    if raidSide == "left" then left = math.min(left, x) else right = math.max(right, x) end
  elseif layout == "small" then
    local _, x = ns.SmallSlot(lastPlace, raidSide)
    if raidSide == "left" then
      left = math.min(left, x)
    else
      right = math.max(right, x + ns.COMPACT_WIDTH - ns.BAR_WIDTH)
    end
  elseif inRaid and raidSide == "left" then
    left = math.min(left, ns.CompactColumnX(lastPlace, "left"))
  end
  root:SetClampRectInsets(left, right, buttonRoom, 0)
end

-- My column starts at the root's top, or under its label in a raid, and the big layout's
-- second row under it
local function PlaceMyColumn(inRaid)
  local column = columns[1]
  local labelSpace = inRaid and ns.LABEL_HEIGHT + ns.ROW_GAP or 0
  if labelSpace ~= column.labelSpace then
    column.labelSpace = labelSpace
    PlaceSecondRows()
  end
  column.players:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -column.labelSpace)
  ClampToScreen(inRaid)
  FitRing()
end

-- Points my column at my group and the other columns at the rest, in the layout that
-- applies. Out of combat only. Refilters only when my group changed, since every new
-- filter makes the headers relay out.
local function ApplyMyGroup()
  local inRaid = IsInRaid()
  ApplyRaidLayout(inRaid)
  PlaceMyColumn(inRaid)
  local myGroup = MyGroup()
  if not myGroup then return end
  columns[1].label:SetText(ns.MyGroupLabel(myGroup, inRaid))
  if myGroup == appliedGroup then return end
  appliedGroup = myGroup
  ShowGroup(columns[1], myGroup)
  ShowGroup(mySmallColumn, myGroup)
  mySmallColumn.label:SetText(ns.MyCompactGroupLabel(myGroup))
  for index, group in ipairs(ns.CompactGroups(myGroup)) do
    for _, others in ipairs({ compactColumns, bigColumns, smallColumns }) do
      ShowGroup(others[index], group)
      others[index].label:SetText("G" .. group)
    end
  end
end

local function ForEachBar(update)
  for _, column in ipairs(columns) do
    for _, bar in ipairs(column.bars) do update(bar) end
  end
end

-- The header keeps a unit token on a bar when someone else takes that slot. A roster
-- update also brings the raid leader's Main Tank marks, as Blizzard's raid frames expect.
local function OnEvent(_, event)
  if event == "PLAYER_ROLES_ASSIGNED" then
    ForEachBar(ns.UpdateBarRole)
  else
    ForEachBar(ns.RefreshBar)
    ns.WhenOutOfCombat("myGroup", ApplyMyGroup)
  end
  ns.RefreshClickTooltip()   -- the hovered member's role may have changed
end

-- Called once at login, out of combat
function ns.CreateDisplay()
  root = CreateFrame("Frame", "HealWallFrame", UIParent)
  root:SetSize(ns.BAR_WIDTH, ns.BAR_HEIGHT)
  root:SetMovable(true)
  root:SetClampedToScreen(true)
  root:SetScale(HealWallDB.scale)
  PlaceRoot()
  CreateRing()
  ns.ApplyLock()

  local myGroup = MyGroup() or 1
  columns[1] = NewColumn("MyGroup", myGroup, "mine")
  AddMySmallColumn(myGroup)
  for index, group in ipairs(ns.CompactGroups(myGroup)) do
    AddOtherColumn(compactColumns, "Compact" .. index, group, "compact")
  end
  for index, group in ipairs(ns.CompactGroups(myGroup)) do
    AddOtherColumn(bigColumns, "Big" .. index, group, "big")
  end
  for index, group in ipairs(ns.CompactGroups(myGroup)) do
    AddOtherColumn(smallColumns, "Small" .. index, group, "compact")
  end
  PlaceOtherColumns()
  AddSecondRows()
  PlaceSecondRows()
  AddColumnAreas()
  local rowRoom
  rowRoom, rowWidth = ns.CreateConsumableRow(root)
  buttonRoom = ns.CreateBuffButton(root, rowRoom) or rowRoom
  ApplyMyGroup()   -- places my column and what sits above it, and fits the ring
  -- A header resizes after showing or hiding its bars, in combat too
  for _, column in ipairs(columns) do
    column.players:HookScript("OnSizeChanged", FitRing)
    column.pets:HookScript("OnSizeChanged", FitRing)
  end

  root:RegisterEvent("GROUP_ROSTER_UPDATE")
  root:RegisterEvent("PLAYER_ROLES_ASSIGNED")
  root:SetScript("OnEvent", OnEvent)
end

-- The display's left, right and top edges in screen pixels, nothing while unresolved
function ns.DisplayEdges()
  local left, right, top = DisplayBounds()
  if not left then return end
  local scale = root:GetEffectiveScale()
  return left * scale, right * scale, top * scale
end

-- The ring is a plain frame, so it shows and hides in combat too
function ns.ApplyLock()
  if not ring then return end
  ring:SetShown(not HealWallDB.locked)
  ShowRingWhilePointed()   -- unlocked under the pointer
end

-- Moves the raid groups to the other side of my column now, or when combat ends, and lines
-- up what sits above my column with it. My column stays where it is.
function ns.SetRaidSide(side)
  HealWallDB.raidSide = side
  ns.WhenOutOfCombat("raidSide", function()
    if not root then return end   -- not built yet: CreateDisplay reads the saved side
    PlaceOtherColumns()
    PlaceAboveMyColumn()
    ClampToScreen(IsInRaid())
    FitRing()
  end)
end

-- Saves the layout for small raids, "smallRaidLayout", or bigger ones, "bigRaidLayout",
-- and lays the raid out by it now, or when combat ends
function ns.SetRaidLayout(key, choice)
  HealWallDB[key] = choice
  ns.WhenOutOfCombat("myGroup", function()
    if root then ApplyMyGroup() end   -- not built yet: CreateDisplay reads the saved choices
  end)
end

-- Resizes the buff button now, or when combat ends, keeping the room above the display for
-- it on screen
function ns.SetBuffButtonSize(size)
  HealWallDB.buffButtonSize = size
  ns.WhenOutOfCombat("buffButtonSize", function()
    if not root then return end   -- not built yet: CreateBuffButton reads the saved size
    buttonRoom = ns.SizeBuffButton() or buttonRoom
    ClampToScreen(IsInRaid())
  end)
end

-- Changes the scale now, or when combat ends, keeping the top-left corner in place
function ns.SetScale(scale)
  ns.WhenOutOfCombat("scale", function()
    local oldScale = HealWallDB.scale
    HealWallDB.scale = scale
    HealWallDB.x = ns.RescaledOffset(HealWallDB.x, oldScale, scale)
    HealWallDB.y = ns.RescaledOffset(HealWallDB.y, oldScale, scale)
    if not root then return end   -- not built yet: CreateDisplay reads the saved values
    root:SetScale(scale)
    PlaceRoot()
  end)
end
