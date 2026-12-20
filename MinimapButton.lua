-- HealWall: the "HW" button on the minimap's edge. Click it to open the settings,
-- right-click it to lock or unlock the frame, or drag it around the edge. A plain frame,
-- drawn like the game's own round buttons.
local _, ns = ...

local SIZE = 32
local EDGE_OFFSET = 5   -- how far past the minimap's radius the button's centre sits

-- x and y from the minimap's centre. Angles are in degrees, anticlockwise from the right.
function ns.MinimapOffset(angle, radius)
  local radians = math.rad(angle)
  return radius * math.cos(radians), radius * math.sin(radians)
end

-- The cursor's angle around the minimap's centre. The game reports the cursor in screen
-- pixels and the centre in the minimap's own scaled units.
function ns.CursorAngle(cursorX, cursorY, scale, centerX, centerY)
  return math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)) % 360
end

local function Place(button)
  local x, y = ns.MinimapOffset(HealWallDB.minimapAngle, Minimap:GetWidth() / 2 + EDGE_OFFSET)
  button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function FollowCursor(button)
  local cursorX, cursorY = GetCursorPosition()
  HealWallDB.minimapAngle =
    ns.CursorAngle(cursorX, cursorY, Minimap:GetEffectiveScale(), Minimap:GetCenter())
  Place(button)
end

-- A dark face inside a gold ring, with the sizes and offsets the game uses for these textures
local function Draw(button)
  local face = button:CreateTexture(nil, "BACKGROUND")
  face:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  face:SetSize(25, 25)
  face:SetPoint("TOPLEFT", 3, -4)

  local label = button:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  label:SetPoint("CENTER", face)
  label:SetText("HW")

  local ring = button:CreateTexture(nil, "OVERLAY")
  ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  ring:SetSize(54, 54)
  ring:SetPoint("TOPLEFT")

  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
end

local function ShowTooltip(button)
  GameTooltip:SetOwner(button, "ANCHOR_LEFT")
  GameTooltip:SetText("HealWall", 1, 1, 1)
  GameTooltip:AddLine("Click: open settings")
  GameTooltip:AddLine(HealWallDB.locked and "Right-click: unlock frame" or "Right-click: lock frame")
  GameTooltip:AddLine("Drag: move around the minimap", 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

-- The settings checkbox reads the saved value each time the Frame page shows
local function ToggleLock()
  HealWallDB.locked = not HealWallDB.locked
  ns.ApplyLock()
  print(HealWallDB.locked and "HealWall locked" or "HealWall unlocked")
end

function ns.CreateMinimapButton()
  local button = CreateFrame("Button", "HealWallMinimapButton", Minimap)
  button:SetSize(SIZE, SIZE)
  button:SetFrameStrata("MEDIUM")   -- above the minimap's own art
  button:SetFrameLevel(8)
  Draw(button)

  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", function(self, mouseButton)
    if mouseButton == "LeftButton" then
      ns.OpenSettings()
    else
      ToggleLock()
      ShowTooltip(self)   -- the pointer is still on the button, so its lock line updates
    end
  end)

  button:RegisterForDrag("LeftButton")
  button:SetScript("OnDragStart", function(self)
    GameTooltip:Hide()
    self:SetScript("OnUpdate", FollowCursor)
  end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

  button:SetScript("OnEnter", ShowTooltip)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  Place(button)
end
