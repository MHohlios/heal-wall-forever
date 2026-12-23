-- HealWall: its settings window, opened by /healwall and the minimap's HW button. A header
-- naming the character and spec, a list of pages on the left, and a footer saying whether
-- changes apply now or once combat ends. It drags by the header, closes with Escape, and
-- keeps its place for every character. Each page refreshes from the saved settings as it
-- shows; Settings.lua and BindingsScreen.lua build them.
local _, ns = ...
local UI = ns.UI
local C = UI.COLORS

local WIDTH, HEIGHT = 740, 610   -- tall enough for the Buffs page's cards
local HEADER_HEIGHT, FOOTER_HEIGHT, RAIL_WIDTH, RAIL_ITEM_HEIGHT = 54, 26, 168, 34
local NAME = "HealWallSettings"

local window, subtitle, combatDot, combatText
local pages = {}   -- in rail order, each { name, frame, railItem, Refresh }
local shown        -- the page showing

local function RefreshHeader()
  subtitle:SetText(UnitName("player") .. " · " .. ns.ActiveSpecName())
end

local function ShowCombat(inCombat)
  combatDot:SetVertexColor(unpack(inCombat and C.warn or C.accent))
  combatText:SetText(inCombat and "In combat · changes apply when combat ends" or "Out of combat · changes apply now")
end

local function ShowPage(page)
  shown = page
  for _, other in ipairs(pages) do
    local selected = other == page
    other.frame:SetShown(selected)
    other.railItem.tint:SetShown(selected)
    other.railItem.marker:SetShown(selected)
    other.railItem.label:SetTextColor(unpack(selected and C.text or C.dim))
  end
  page.Refresh()
end

-- Opens the window on its first page
function ns.ShowSettings()
  RefreshHeader()
  ShowCombat(InCombatLockdown())
  ShowPage(pages[1])
  window:Show()
end

-- Opens the window, or closes it if it's open
function ns.OpenSettings()
  if window:IsShown() then window:Hide() else ns.ShowSettings() end
end

-- /healwall opens the settings; /healwall perf prints what HealWall costs a frame
SLASH_HEALWALL1 = "/healwall"
SlashCmdList.HEALWALL = function(command)
  if command:lower():match("^%s*perf%s*$") then ns.PrintPerf() else ns.OpenSettings() end
end

-- Shows a new spec or spell while the window is open: in the header, and on the named page
-- if it's showing. Only that page, since refreshing the Frame page in combat would undo a
-- scale change waiting for combat to end.
function ns.RefreshSettings(pageName)
  if not (window and window:IsShown()) then return end
  RefreshHeader()
  if shown.name == pageName then shown.Refresh() end
end

local function Place()
  window:ClearAllPoints()
  if HealWallDB.settingsLeft then
    window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", HealWallDB.settingsLeft, HealWallDB.settingsTop)
  else
    window:SetPoint("CENTER")
  end
end

local function CreateLogo(header)
  local ring = UI.Dot(header, 36, { 0.043, 0.165, 0.078 })
  ring:SetPoint("LEFT", 12, 0)
  local face = UI.Dot(header, 34, { 0.173, 0.541, 0.271 })
  face:SetPoint("CENTER", ring)
  local shine = UI.Dot(header, 20, { 0.541, 0.941, 0.627, 0.5 })
  shine:SetPoint("CENTER", ring, -3, 3)
  local letters = UI.Text(header, 13, { 0.047, 0.141, 0.071 })
  letters:SetPoint("CENTER", ring)
  letters:SetText("HW")
  return ring
end

local function CreateHeader()
  local header = CreateFrame("Frame", nil, window)
  header:SetPoint("TOPLEFT")
  header:SetPoint("TOPRIGHT")
  header:SetHeight(HEADER_HEIGHT)
  local fill = UI.Fill(header, "BACKGROUND", { 1, 1, 1 })
  fill:SetAllPoints()
  UI.Gradient(fill, "VERTICAL", { 0.129, 0.122, 0.129 }, 1, { 0.063, 0.067, 0.078 }, 1)

  -- The glow along its bottom, brightest in the middle
  for _, side in ipairs({ "LEFT", "RIGHT" }) do
    local glow = UI.Fill(header, "ARTWORK", { 1, 1, 1 })
    glow:SetHeight(1)
    glow:SetWidth(WIDTH / 2)
    glow:SetPoint("BOTTOM" .. side)
    local outer, inner = 0, 0.75
    if side == "RIGHT" then outer, inner = inner, outer end
    UI.Gradient(glow, "HORIZONTAL", C.accent, outer, C.accent, inner)
  end

  local logo = CreateLogo(header)
  local title = UI.Text(header, 17)
  title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -1)
  title:SetText(string.format("Heal|cff%02x%02x%02xWall|r", C.accent[1] * 255, C.accent[2] * 255, C.accent[3] * 255))
  subtitle = UI.Text(header, 11, C.dim)
  subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)

  local close = CreateFrame("Button", nil, header)
  close:SetSize(22, 22)
  close:SetPoint("RIGHT", -12, 0)
  UI.Fill(close, "BACKGROUND", C.raised):SetAllPoints()
  UI.Border(close, C.border)
  local cross = UI.Text(close, 12, C.dim)
  cross:SetPoint("CENTER", 0, 1)
  cross:SetText("x")
  close:SetScript("OnClick", function() window:Hide() end)
  close:SetScript("OnEnter", function() cross:SetTextColor(unpack(C.text)) end)
  close:SetScript("OnLeave", function() cross:SetTextColor(unpack(C.dim)) end)

  header:EnableMouse(true)
  header:RegisterForDrag("LeftButton")
  header:SetScript("OnDragStart", function() window:StartMoving() end)
  header:SetScript("OnDragStop", function()
    window:StopMovingOrSizing()
    HealWallDB.settingsLeft, HealWallDB.settingsTop = window:GetLeft(), window:GetTop()
    Place()
  end)
end

local function CreateFooter()
  local footer = CreateFrame("Frame", nil, window)
  footer:SetPoint("BOTTOMLEFT")
  footer:SetPoint("BOTTOMRIGHT")
  footer:SetHeight(FOOTER_HEIGHT)
  UI.Fill(footer, "BACKGROUND", C.panel):SetAllPoints()
  local line = UI.Fill(footer, "BORDER", C.line)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT")
  line:SetPoint("TOPRIGHT")

  combatDot = UI.Dot(footer, 7, C.accent)
  combatDot:SetPoint("LEFT", 12, 0)
  combatText = UI.Text(footer, 11, C.faint)
  combatText:SetPoint("LEFT", combatDot, "RIGHT", 8, 0)
  local command = UI.Text(footer, 11, C.faint)
  command:SetPoint("RIGHT", -12, 0)
  command:SetText("/healwall")
end

local function CreateRailItem(rail, page, index)
  local item = CreateFrame("Button", nil, rail)
  item:SetSize(RAIL_WIDTH, RAIL_ITEM_HEIGHT)
  item:SetPoint("TOPLEFT", 0, -30 - (index - 1) * RAIL_ITEM_HEIGHT)
  -- The selected page's tint, and its accent bar on the left
  item.tint = UI.Fill(item, "BACKGROUND", C.accent, 0.10)
  item.tint:SetAllPoints()
  item.marker = UI.Fill(item, "ARTWORK", C.accent)
  item.marker:SetWidth(2)
  item.marker:SetPoint("TOPLEFT", 0, -6)
  item.marker:SetPoint("BOTTOMLEFT", 0, 6)

  local icon = UI.Fill(item, "ARTWORK", page.color)
  icon:SetSize(18, 18)
  icon:SetPoint("LEFT", 14, 0)
  UI.Border(item, { 0, 0, 0 }, nil, icon)
  local letter = UI.Text(item, 10)
  letter:SetPoint("CENTER", icon)
  letter:SetText(page.name:sub(1, 1))

  item.label = UI.Text(item, 13, C.dim)
  item.label:SetPoint("LEFT", icon, "RIGHT", 9, 0)
  item:SetFontString(item.label)
  item:SetText(page.name)
  item:SetScript("OnClick", function() ShowPage(page) end)
  return item
end

-- Builds the window, hidden. Each page is { name, color, Create }: its name in the rail, its
-- icon's color, and Create(frame), which fills the page's frame and returns its Refresh.
function ns.CreateSettingsWindow(pageList)
  window = CreateFrame("Frame", NAME, UIParent)
  window:SetSize(WIDTH, HEIGHT)
  window:SetFrameStrata("DIALOG")
  window:SetToplevel(true)
  window:SetMovable(true)
  window:SetClampedToScreen(true)
  window:SetDontSavePosition(true)
  window:EnableMouse(true)
  UI.Fill(window, "BACKGROUND", C.bg):SetAllPoints()
  UI.Border(window, { 0, 0, 0 })
  UI.Shadow(window)
  Place()
  table.insert(UISpecialFrames, NAME)   -- Escape closes it

  CreateHeader()
  CreateFooter()

  local rail = CreateFrame("Frame", nil, window)
  rail:SetPoint("TOPLEFT", 0, -HEADER_HEIGHT)
  rail:SetPoint("BOTTOMLEFT", 0, FOOTER_HEIGHT)
  rail:SetWidth(RAIL_WIDTH)
  UI.Fill(rail, "BACKGROUND", C.panel):SetAllPoints()
  local railEdge = UI.Fill(rail, "BORDER", C.line)
  railEdge:SetWidth(1)
  railEdge:SetPoint("TOPRIGHT")
  railEdge:SetPoint("BOTTOMRIGHT")
  UI.Heading(rail, "Settings"):SetPoint("TOPLEFT", 14, -14)

  window.pages, window.rail = {}, {}
  for index, page in ipairs(pageList) do
    page.frame = CreateFrame("Frame", nil, window)
    page.frame:SetPoint("TOPLEFT", RAIL_WIDTH + 18, -HEADER_HEIGHT - 14)
    page.frame:SetPoint("BOTTOMRIGHT", -18, FOOTER_HEIGHT + 10)
    page.Refresh = page.Create(page.frame)
    page.railItem = CreateRailItem(rail, page, index)
    pages[index] = page
    window.pages[page.name], window.rail[page.name] = page.frame, page.railItem
  end

  window:RegisterEvent("PLAYER_REGEN_DISABLED")
  window:RegisterEvent("PLAYER_REGEN_ENABLED")
  window:SetScript("OnEvent", function(_, event) ShowCombat(event == "PLAYER_REGEN_DISABLED") end)
  window:Hide()
end
