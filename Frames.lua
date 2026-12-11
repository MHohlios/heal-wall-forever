-- HealWall: the group display. One secure group header per party group, one column
-- each, left to right by group number, with the group's pets under its players, all
-- inside a root frame that is dragged and scaled.
local _, ns = ...

local RING_WIDTH = 4
local RING_RESTING = { 0, 0, 0, 0.35 }
local RING_POINTED = { 1, 1, 1, 0.55 }

local root, ring
local headers = {}
local petHeaders = {}

local function PlaceRoot()
  root:ClearAllPoints()
  root:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", HealWallDB.x, HealWallDB.y)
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
local function ColumnBottom(group)
  local pets = petHeaders[group]
  return (IsFilled(pets) and pets or headers[group]):GetBottom()
end

-- The display's edges in its own units: the root's left and top, the right edge of the
-- last column with anyone in it and the bottom of the tallest column, pets included.
-- Empty columns and pet rows take no room. A header fits its height to its shown bars.
local function DisplayBounds()
  local right, bottom = root:GetRight(), root:GetBottom()
  for group, header in ipairs(headers) do
    if IsFilled(header) then
      right = math.max(right, header:GetRight())
      bottom = math.min(bottom, ColumnBottom(group))
    end
  end
  return root:GetLeft(), right, root:GetTop(), bottom
end

local function ColorRing(color)
  for _, edge in ipairs(ring.Edges) do edge.Fill:SetColorTexture(unpack(color)) end
end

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

-- An invisible drag area behind each column's bars, and the column gap to its right, so
-- the thin gaps between bars drag too. The bars sit above it and keep their clicks.
local function AddColumnAreas()
  ring.Columns = {}
  for group, header in ipairs(headers) do
    local area = NewDragArea()
    area:SetPoint("TOPLEFT", header, "TOPLEFT")
    ring.Columns[group] = area
  end
end

-- The ring sits RING_WIDTH outside the display on every side, and each filled column's
-- drag area reaches down to its last bar
local function FitRing()
  local left, right, top, bottom = DisplayBounds()
  ring:SetSize(right - left + 2 * RING_WIDTH, top - bottom + 2 * RING_WIDTH)
  for group, area in ipairs(ring.Columns) do
    local filled = IsFilled(headers[group])
    area:SetShown(filled)
    if filled then area:SetSize(ns.BAR_WIDTH + ns.COLUMN_GAP, headers[group]:GetTop() - ColumnBottom(group)) end
  end
end

local function IsPointerOverDisplay()
  for _, areas in ipairs({ ring.Edges, ring.Columns }) do
    for _, area in ipairs(areas) do
      if area:IsShown() and area:IsMouseOver() then return true end
    end
  end
  return false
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
  ColorRing(RING_RESTING)
  ring:SetAlpha(0)
  -- Each frame, so it shows while the pointer is over the ring or a column, bars included
  ring:SetScript("OnUpdate", function(self)
    self:SetAlpha(IsPointerOverDisplay() and 1 or 0)
  end)
end

-- Builds a header's five bars before combat, so no bar or aura container is ever created
-- in combat. A starting index of 1 - GROUP_SIZE makes the header lay out GROUP_SIZE
-- buttons whatever the group's size; the pet header lays out its buttons the same way.
local function CreateBars(header, isPet)
  header:SetAttribute("startingIndex", 1 - ns.GROUP_SIZE)
  for i = 1, ns.GROUP_SIZE do
    ns.SetUpBar(header:GetAttribute("child" .. i), isPet)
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

local function CreateHeader(group)
  local header = NewHeader("HealWallGroup" .. group, "SecureGroupHeaderTemplate", ns.HeaderAttributes(group))
  if group == 1 then
    header:SetPoint("TOPLEFT", root, "TOPLEFT")
  else
    header:SetPoint("TOPLEFT", headers[group - 1], "TOPRIGHT", ns.COLUMN_GAP, 0)
  end
  header:Show()
  CreateBars(header, false)
  return header
end

-- The group's pets, right under its players, so the column grows down as pets come out.
-- With no pets the header shrinks to nothing and the column looks as before.
local function CreatePetHeader(group)
  local header = NewHeader("HealWallPets" .. group, "SecureGroupPetHeaderTemplate", ns.PetHeaderAttributes(group))
  header:SetPoint("TOPLEFT", headers[group], "BOTTOMLEFT", 0, -ns.ROW_GAP)
  header:Show()
  CreateBars(header, true)
  return header
end

-- The header keeps a unit token on a bar when someone else takes that slot
local function RefreshAllBars()
  for group = 1, ns.PARTY_GROUPS do
    for _, header in ipairs({ headers[group], petHeaders[group] }) do
      for i = 1, ns.GROUP_SIZE do
        ns.RefreshBar(header:GetAttribute("child" .. i))
      end
    end
  end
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

  for group = 1, ns.PARTY_GROUPS do
    headers[group] = CreateHeader(group)
    petHeaders[group] = CreatePetHeader(group)
  end
  AddColumnAreas()
  -- A header resizes after showing or hiding its bars, in combat too
  for group = 1, ns.PARTY_GROUPS do
    headers[group]:HookScript("OnSizeChanged", FitRing)
    petHeaders[group]:HookScript("OnSizeChanged", FitRing)
  end
  FitRing()

  root:RegisterEvent("GROUP_ROSTER_UPDATE")
  root:SetScript("OnEvent", RefreshAllBars)
end

-- The display's left, right and top edges in screen pixels
function ns.DisplayEdges()
  local left, right, top = DisplayBounds()
  local scale = root:GetEffectiveScale()
  return left * scale, right * scale, top * scale
end

-- The ring is a plain frame, so it shows and hides in combat too
function ns.ApplyLock()
  if ring then ring:SetShown(not HealWallDB.locked) end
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
