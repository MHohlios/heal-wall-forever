-- HealWall: the group display. One secure group header per party group, one column
-- each, left to right by group number, all inside a root frame that is dragged and scaled.
local _, ns = ...

local HANDLE_HEIGHT = 16

local root, handle
local headers = {}

local function PlaceRoot()
  root:ClearAllPoints()
  root:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", HealWallDB.x, HealWallDB.y)
end

local function SavePosition()
  root:StopMovingOrSizing()
  HealWallDB.x, HealWallDB.y = root:GetLeft(), root:GetTop()
  PlaceRoot()
end

-- The handle above the bars is the only place to drag from, and only while unlocked.
-- The root holds protected frames, so it can't move in combat.
local function CreateHandle()
  handle = CreateFrame("Frame", nil, root)
  handle:SetHeight(HANDLE_HEIGHT)
  handle:SetPoint("BOTTOMLEFT", root, "TOPLEFT")
  handle:SetWidth(ns.BAR_WIDTH)
  handle:EnableMouse(true)
  handle:RegisterForDrag("LeftButton")
  handle:SetScript("OnDragStart", function()
    if not InCombatLockdown() then root:StartMoving() end
  end)
  handle:SetScript("OnDragStop", function()
    if not InCombatLockdown() then SavePosition() end
  end)

  local background = handle:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0.1, 0.3, 0.6, 0.8)

  local label = handle:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetPoint("CENTER")
  label:SetText("HealWall: drag to move")
end

-- Builds a header's five bars before combat, so no bar is ever created in combat and
-- Milestone 3 can build each bar's aura containers ahead of time. A starting index of
-- 1 - GROUP_SIZE makes the header lay out GROUP_SIZE buttons whatever the group's size.
local function CreateBars(header)
  header:SetAttribute("startingIndex", 1 - ns.GROUP_SIZE)
  for i = 1, ns.GROUP_SIZE do
    ns.SetUpBar(header:GetAttribute("child" .. i))
  end
  header:SetAttribute("startingIndex", 1)
end

local function CreateHeader(group)
  local header = CreateFrame("Frame", "HealWallGroup" .. group, root, "SecureGroupHeaderTemplate")
  for name, value in pairs(ns.HeaderAttributes(group)) do
    header:SetAttribute(name, value)
  end
  if group == 1 then
    header:SetPoint("TOPLEFT", root, "TOPLEFT")
  else
    header:SetPoint("TOPLEFT", headers[group - 1], "TOPRIGHT", ns.COLUMN_GAP, 0)
  end
  header:Show()
  CreateBars(header)
  return header
end

-- The header keeps a unit token on a bar when someone else takes that slot
local function RefreshAllBars()
  for _, header in ipairs(headers) do
    for i = 1, ns.GROUP_SIZE do
      ns.RefreshBar(header:GetAttribute("child" .. i))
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
  CreateHandle()
  ns.ApplyLock()

  for group = 1, ns.PARTY_GROUPS do
    headers[group] = CreateHeader(group)
  end

  root:RegisterEvent("GROUP_ROSTER_UPDATE")
  root:SetScript("OnEvent", RefreshAllBars)
end

-- The handle is a plain frame, so it shows and hides in combat too
function ns.ApplyLock()
  if handle then handle:SetShown(not HealWallDB.locked) end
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
