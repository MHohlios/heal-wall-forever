-- HealWall: the settings window's look. Dark panels with 1-pixel borders, one green accent,
-- and the few controls its pages use, all drawn from plain white textures and the game's
-- standard font.
local _, ns = ...

local UI = {}
ns.UI = UI

local WHITE = "Interface\\Buttons\\WHITE8x8"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

UI.COLORS = {
  bg = { 0.047, 0.051, 0.063 },
  panel = { 0.082, 0.090, 0.110 },
  raised = { 0.141, 0.153, 0.188 },
  border = { 0.220, 0.235, 0.290 },
  line = { 1, 1, 1, 0.06 },
  accent = { 0.310, 0.722, 0.416 },
  onAccent = { 0.043, 0.114, 0.063 },   -- text on the accent
  text = { 0.929, 0.941, 0.961 },
  dim = { 0.620, 0.651, 0.722 },
  faint = { 0.400, 0.431, 0.502 },
  warn = { 0.980, 0.722, 0.302 },
}
local C = UI.COLORS

UI.CARD_PADDING = 12
UI.CARD_CONTENT_TOP = -34   -- where a card's content starts, under its heading

local function Paint(texture, color, alpha)
  texture:SetVertexColor(color[1], color[2], color[3], alpha or color[4] or 1)
end

local function TextColor(text, color)
  text:SetTextColor(color[1], color[2], color[3], color[4] or 1)
end

-- A texture filled with color, for the caller to place
function UI.Fill(frame, layer, color, alpha)
  local texture = frame:CreateTexture(nil, layer)
  texture:SetTexture(WHITE)
  Paint(texture, color, alpha)
  return texture
end

-- Shades a texture from one color to another: bottom to top when "VERTICAL", left to right
-- when "HORIZONTAL"
function UI.Gradient(texture, orientation, from, fromAlpha, to, toAlpha)
  texture:SetGradient(orientation, CreateColor(from[1], from[2], from[3], fromAlpha),
    CreateColor(to[1], to[2], to[3], toAlpha))
end

-- A 1-pixel line round region, drawn on frame, which is the region unless given. Returns
-- its four edges, for recoloring.
function UI.Border(frame, color, alpha, region)
  region = region or frame
  local corners = {
    { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
    { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" },
  }
  local edges = {}
  for index, ends in ipairs(corners) do
    local edge = UI.Fill(frame, "BORDER", color, alpha)
    edge:SetPoint(ends[1], region)
    edge:SetPoint(ends[2], region)
    if index <= 2 then edge:SetHeight(1) else edge:SetWidth(1) end
    edges[index] = edge
  end
  return edges
end

local function PaintBorder(edges, color, alpha)
  for _, edge in ipairs(edges) do Paint(edge, color, alpha) end
end

-- A frame filled with color and bordered
function UI.Panel(parent, color, borderColor)
  local panel = CreateFrame("Frame", nil, parent)
  UI.Fill(panel, "BACKGROUND", color):SetAllPoints()
  UI.Border(panel, borderColor or C.border)
  return panel
end

-- Black rings fading outward behind a frame
function UI.Shadow(frame)
  for index, ring in ipairs({ { 2, 0.35 }, { 6, 0.18 }, { 12, 0.08 } }) do
    local shadow = frame:CreateTexture(nil, "BACKGROUND", nil, -8 + index)
    shadow:SetTexture(WHITE)
    shadow:SetVertexColor(0, 0, 0, ring[2])
    shadow:SetPoint("TOPLEFT", -ring[1], ring[1])
    shadow:SetPoint("BOTTOMRIGHT", ring[1], -ring[1] - 2)
  end
end

function UI.Text(parent, size, color)
  local text = parent:CreateFontString(nil, "OVERLAY")
  text:SetFont(STANDARD_TEXT_FONT, size, "")
  text:SetShadowColor(0, 0, 0, 0.6)
  text:SetShadowOffset(1, -1)
  text:SetJustifyH("LEFT")
  TextColor(text, color or C.text)
  return text
end

-- Small upper-case text, for a card's heading or a table's column
function UI.Heading(parent, text)
  local heading = UI.Text(parent, 10, C.faint)
  heading:SetText(text:upper())
  return heading
end

function UI.Dot(parent, size, color)
  local dot = parent:CreateTexture(nil, "ARTWORK")
  dot:SetTexture(CIRCLE)
  dot:SetSize(size, size)
  Paint(dot, color)
  return dot
end

-- A panel headed with its name, and on the right a chip saying whose settings it holds:
-- every character's, or only this one's, in the accent. chipText is the chip's text, for a
-- page to say more, such as which spec.
function UI.Card(parent, heading, forCharacter)
  local card = UI.Panel(parent, C.panel)
  UI.Heading(card, heading):SetPoint("TOPLEFT", UI.CARD_PADDING, -12)

  local chip = UI.Text(card, 10, forCharacter and C.accent or C.dim)
  chip:SetPoint("TOPRIGHT", -UI.CARD_PADDING - 7, -12)
  chip:SetText(forCharacter and ("Only " .. UnitName("player")) or "All characters")
  card.chipText = chip
  local chipFill = UI.Fill(card, "BACKGROUND", C.bg)
  chipFill:SetDrawLayer("BACKGROUND", 1)   -- over the card's fill, under the borders
  chipFill:SetPoint("TOPLEFT", chip, -7, 3)
  chipFill:SetPoint("BOTTOMRIGHT", chip, 7, -3)
  if forCharacter then UI.Border(card, C.accent, 0.45, chipFill) else UI.Border(card, C.border, nil, chipFill) end
  card.chip = chipFill
  return card
end

-- Places a card as wide as its page: below the card above it, or at the page's top
function UI.Stack(card, above)
  card:ClearAllPoints()
  if above then
    card:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -10)
    card:SetPoint("TOPRIGHT", above, "BOTTOMRIGHT", 0, -10)
  else
    card:SetPoint("TOPLEFT")
    card:SetPoint("TOPRIGHT")
  end
end

-- Places a note under the card above it, wrapping at the card's width
function UI.PlaceNote(note, above)
  note:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -8)
  note:SetPoint("TOPRIGHT", above, "BOTTOMRIGHT", 0, -8)
end

-- A dim note for under a page's cards
function UI.Note(page, above)
  local note = UI.Text(page, 11, C.faint)
  UI.PlaceNote(note, above)
  return note
end

-- A button whose text is a font string of the given size and color
local function TextButton(parent, size, color)
  local button = CreateFrame("Button", nil, parent)
  local text = UI.Text(button, size, color)
  button:SetFontString(text)
  button.label = text
  return button
end

-- A row of joined choices, each { value, text } and width wide, the chosen one filled with
-- the accent. Clicking one calls choose with its value; without choose, it only shows.
function UI.Segmented(parent, options, width, choose)
  local switch = UI.Panel(parent, C.bg)
  switch:SetSize(#options * (width + 2) + 4, 24)
  local segments = {}

  function switch.ShowChosen(value)
    for segmentValue, segment in pairs(segments) do
      local chosen = segmentValue == value
      segment.fill:SetShown(chosen)
      TextColor(segment.label, chosen and C.onAccent or C.dim)
    end
  end

  function switch.SetLabel(value, text) segments[value]:SetText(text) end

  for index, option in ipairs(options) do
    local value = option[1]
    local segment = TextButton(switch, 11, C.dim)
    segment:SetSize(width, 18)
    segment:SetPoint("LEFT", 3 + (index - 1) * (width + 2), 0)
    segment.fill = UI.Fill(segment, "BACKGROUND", C.accent)
    segment.fill:SetAllPoints()
    segment.label:SetPoint("CENTER")
    segment:SetText(option[2])
    if choose then
      segment:SetScript("OnClick", function()
        switch.ShowChosen(value)
        choose(value)
      end)
    else
      segment:EnableMouse(false)
    end
    segments[value] = segment
  end
  return switch
end

-- A box ticked in the accent, labelled with text, width wide so its whole row takes the
-- click. Like the game's checkbox it flips as clicked, then calls onClick with its state.
function UI.Check(parent, text, width, onClick)
  local check = CreateFrame("CheckButton", nil, parent)
  check:SetSize(width, 20)

  local box = UI.Fill(check, "BACKGROUND", C.bg)
  box:SetSize(14, 14)
  box:SetPoint("LEFT")
  UI.Border(check, C.border, nil, box)
  local tick = UI.Fill(check, "OVERLAY", C.accent)
  tick:SetPoint("TOPLEFT", box, 3, -3)
  tick:SetPoint("BOTTOMRIGHT", box, -3, 3)
  check:SetCheckedTexture(tick)

  check.label = UI.Text(check, 12, C.text)
  check.label:SetPoint("LEFT", box, "RIGHT", 7, 0)
  check.label:SetText(text)
  check:SetScript("OnClick", function(self) onClick(self:GetChecked()) end)
  return check
end

-- A button that is only its text, dim until pointed at
function UI.Button(parent, text, width, onClick)
  local button = TextButton(parent, 11, C.dim)
  button:SetSize(width, 22)
  button.label:SetPoint("LEFT")
  button:SetText(text)
  button:SetScript("OnClick", onClick)
  button:SetScript("OnEnter", function(self) TextColor(self.label, C.text) end)
  button:SetScript("OnLeave", function(self) TextColor(self.label, C.dim) end)
  return button
end

-- A thin horizontal slider, its track filled in the accent up to a pale thumb
function UI.Slider(parent, width)
  local slider = CreateFrame("Slider", nil, parent)
  slider:SetSize(width, 14)
  slider:SetOrientation("HORIZONTAL")
  slider:SetObeyStepOnDrag(true)
  slider:EnableMouse(true)

  local thumb = UI.Fill(slider, "OVERLAY", C.text)
  thumb:SetSize(9, 13)
  slider:SetThumbTexture(thumb)

  local track = UI.Fill(slider, "BACKGROUND", { 1, 1, 1 }, 0.08)
  track:SetHeight(3)
  track:SetPoint("LEFT")
  track:SetPoint("RIGHT")
  local fill = UI.Fill(slider, "ARTWORK", { 1, 1, 1 })
  fill:SetHeight(3)
  fill:SetPoint("LEFT")
  fill:SetPoint("RIGHT", thumb, "CENTER")
  UI.Gradient(fill, "HORIZONTAL", { 0.184, 0.541, 0.275 }, 1, C.accent, 1)
  return slider
end

local DROPDOWN_HEIGHT = 22
local ITEM_HEIGHT, HEADER_HEIGHT, SEPARATOR_HEIGHT = 20, 16, 7
local LIST_MAX_HEIGHT, LIST_PADDING = 400, 3
local MAX_DOTS = 3   -- on a choice's right, such as a cost
local ARROW = "Interface\\Buttons\\Arrow-Down-Up"

-- The open dropdown's list. There is one, so only one list is ever open.
local list

-- Its border: the accent while open, a softer accent while pointed at
local function ShowDropdownState(dropdown)
  if list.owner == dropdown then
    PaintBorder(dropdown.edges, C.accent)
  elseif dropdown.hovered then
    PaintBorder(dropdown.edges, C.accent, 0.8)
  else
    PaintBorder(dropdown.edges, C.border)
  end
end

local function CloseList()
  local owner = list and list.owner
  if not owner then return end
  list.owner = nil
  list:UnregisterEvent("GLOBAL_MOUSE_DOWN")
  list:Hide()
  ShowDropdownState(owner)
end

-- Closes the open dropdown's list, if one is open, such as when what it picks for changes
function UI.CloseDropdown()
  CloseList()
end

-- Scrolls the list's content to offset pixels down, with a thin thumb on the right while
-- it is longer than the list
local function ScrollList(offset)
  local visible = math.min(list.contentHeight, LIST_MAX_HEIGHT)
  local overflow = list.contentHeight - visible
  list.offset = math.min(overflow, math.max(0, offset))
  list.scroll:SetVerticalScroll(list.offset)
  list.thumb:SetShown(overflow > 0)
  if overflow <= 0 then return end
  local thumbHeight = visible * visible / list.contentHeight
  list.thumb:SetHeight(thumbHeight)
  list.thumb:SetPoint("TOPRIGHT", -2, -LIST_PADDING - list.offset / overflow * (visible - thumbHeight))
end

local function OnListWheel(_, delta)
  ScrollList(list.offset - delta * 3 * ITEM_HEIGHT)
end

-- One line of the list: a choice, a separator or a section header
local function CreateListItem()
  local item = CreateFrame("Button", nil, list.content)
  local highlight = UI.Fill(item, "HIGHLIGHT", { 1, 1, 1 }, 0.06)
  highlight:SetAllPoints()
  item.marker = UI.Fill(item, "ARTWORK", C.accent)
  item.marker:SetSize(3, 14)
  item.marker:SetPoint("LEFT", 2, 0)
  item.icon = item:CreateTexture(nil, "ARTWORK")
  item.icon:SetSize(14, 14)
  item.icon:SetPoint("LEFT", 9, 0)
  item.label = UI.Text(item, 11, C.dim)
  item.line = UI.Fill(item, "ARTWORK", C.line)
  item.line:SetHeight(1)
  item.line:SetPoint("LEFT", 6, 0)
  item.line:SetPoint("RIGHT", -6, 0)
  item.dots = {}
  for index = 1, MAX_DOTS do
    item.dots[index] = UI.Dot(item, 7, C.dim)
    item.dots[index]:SetPoint("RIGHT", -10 - (MAX_DOTS - index) * 10, 0)
  end
  item:SetScript("OnClick", function(self)
    local owner = list.owner
    CloseList()
    owner.onSelect(self.value)
  end)
  return item
end

-- Shows entry on item and returns the item's height
local function ShowListItem(item, entry, selected)
  local isChoice = not (entry.separator or entry.header)
  local height = entry.separator and SEPARATOR_HEIGHT or entry.header and HEADER_HEIGHT or ITEM_HEIGHT
  item.value = entry.value
  item:EnableMouse(isChoice)
  item:SetHeight(height)
  item.line:SetShown(entry.separator == true)
  item.marker:SetShown(isChoice and selected)
  item.icon:SetShown(entry.icon ~= nil)
  item.icon:SetTexture(entry.icon)
  local dots = entry.dots or 0
  for index, dot in ipairs(item.dots) do
    local shown = index > MAX_DOTS - dots   -- right-aligned
    dot:SetShown(shown)
    if shown then Paint(dot, entry.dotColor) end
  end

  item.label:ClearAllPoints()
  if entry.icon then item.label:SetPoint("LEFT", item.icon, "RIGHT", 7, 0) else item.label:SetPoint("LEFT", 9, 0) end
  item.label:SetFont(STANDARD_TEXT_FONT, entry.header and 9 or 11, "")
  item.label:SetText(entry.header and entry.header:upper() or entry.text or "")
  TextColor(item.label, entry.header and C.faint or selected and C.text or C.dim)
  return height
end

local function CreateList()
  list = CreateFrame("Frame", "HealWallDropdownList", UIParent)
  list:SetFrameStrata("FULLSCREEN_DIALOG")
  list:SetClampedToScreen(true)
  list:EnableMouse(true)
  list:EnableKeyboard(true)   -- so Escape closes the list and nothing behind it
  UI.Fill(list, "BACKGROUND", C.panel):SetAllPoints()
  UI.Border(list, C.accent)
  UI.Shadow(list)

  list.scroll = CreateFrame("ScrollFrame", nil, list)
  list.scroll:SetPoint("TOPLEFT", 0, -LIST_PADDING)
  list.scroll:SetPoint("BOTTOMRIGHT", 0, LIST_PADDING)
  list.scroll:EnableMouseWheel(true)
  list.scroll:SetScript("OnMouseWheel", OnListWheel)
  list.content = CreateFrame("Frame", nil, list.scroll)
  list.scroll:SetScrollChild(list.content)
  list.thumb = UI.Fill(list, "OVERLAY", C.border)
  list.thumb:SetWidth(3)
  list.items = {}

  list:SetScript("OnKeyDown", function(_, key)
    if key == "ESCAPE" then CloseList() end
  end)
  -- A click anywhere but the list and its button closes it; the button's own click toggles it
  list:SetScript("OnEvent", function()
    if not (list:IsMouseOver() or list.owner:IsMouseOver()) then CloseList() end
  end)
  list:Hide()
end

local function OpenList(dropdown)
  CloseList()
  local entries, selected = dropdown.Entries()
  local width = dropdown:GetWidth() + 20
  local height = 0
  for index, entry in ipairs(entries) do
    local item = list.items[index] or CreateListItem()
    list.items[index] = item
    item:ClearAllPoints()
    item:SetPoint("TOPLEFT", 0, -height)
    item:SetWidth(width)
    item:Show()
    height = height + ShowListItem(item, entry, entry.value ~= nil and entry.value == selected)
  end
  for index = #entries + 1, #list.items do list.items[index]:Hide() end

  list.contentHeight = height
  list.content:SetSize(width, height)
  list:SetSize(width, math.min(height, LIST_MAX_HEIGHT) + 2 * LIST_PADDING)
  list:ClearAllPoints()
  list:SetPoint("TOPLEFT", dropdown, "BOTTOMLEFT", 0, -2)
  ScrollList(0)
  list.owner = dropdown
  list:RegisterEvent("GLOBAL_MOUSE_DOWN")
  list:Show()
  ShowDropdownState(dropdown)
end

-- A flat button that opens a list of choices under it. Entries() returns the list, each
-- { value, text, icon, dots, dotColor } for a choice, with up to three dots on its right,
-- { separator = true } or { header = text }, and the
-- value chosen now, then the text to show when no entry has that value. Picking a choice
-- closes the list and calls onSelect with its value. Refresh shows the chosen entry's icon
-- and text on the button.
function UI.Dropdown(parent, width, Entries, onSelect)
  if not list then CreateList() end
  local dropdown = CreateFrame("Button", nil, parent)
  dropdown:SetSize(width, DROPDOWN_HEIGHT)
  dropdown.Entries, dropdown.onSelect = Entries, onSelect
  UI.Fill(dropdown, "BACKGROUND", C.raised):SetAllPoints()
  dropdown.edges = UI.Border(dropdown, C.border)

  dropdown.icon = dropdown:CreateTexture(nil, "ARTWORK")
  dropdown.icon:SetSize(14, 14)
  dropdown.icon:SetPoint("LEFT", 6, 0)
  local arrow = dropdown:CreateTexture(nil, "ARTWORK")
  arrow:SetTexture(ARROW)
  arrow:SetDesaturated(true)
  Paint(arrow, C.dim)
  arrow:SetSize(12, 12)
  arrow:SetPoint("RIGHT", -6, -2)
  dropdown.label = UI.Text(dropdown, 11)
  dropdown.label:SetPoint("RIGHT", arrow, "LEFT", -4, 0)
  dropdown.label:SetWordWrap(false)

  function dropdown.Refresh()
    local entries, selected, unlistedText = Entries()
    local chosen = { text = unlistedText }
    for _, entry in ipairs(entries) do
      if entry.value ~= nil and entry.value == selected then chosen = entry end
    end
    dropdown.icon:SetShown(chosen.icon ~= nil)
    dropdown.icon:SetTexture(chosen.icon)
    dropdown.label:SetPoint("LEFT", chosen.icon and 26 or 8, 0)
    dropdown.label:SetText(chosen.text or "")
  end

  dropdown:SetScript("OnClick", function(self)
    if list.owner == self then CloseList() else OpenList(self) end
  end)
  local function ShowHovered(hovered)
    dropdown.hovered = hovered
    ShowDropdownState(dropdown)
  end
  dropdown:SetScript("OnEnter", function() ShowHovered(true) end)
  dropdown:SetScript("OnLeave", function() ShowHovered(false) end)
  -- Its list closes with it, such as when the settings window hides
  dropdown:SetScript("OnHide", function(self)
    if list.owner == self then CloseList() end
  end)
  return dropdown
end

-- A boxed button in the raised fill, or in the accent for the primary one
function UI.RaisedButton(parent, text, width, onClick, primary)
  local button = TextButton(parent, 11, primary and C.onAccent or C.text)
  button:SetSize(width, 22)
  UI.Fill(button, "BACKGROUND", primary and C.accent or C.raised):SetAllPoints()
  UI.Border(button, primary and { 0.247, 0.627, 0.353 } or C.border)
  UI.Fill(button, "HIGHLIGHT", { 1, 1, 1 }, 0.08):SetAllPoints()
  button.label:SetPoint("CENTER")
  button:SetText(text)
  button:SetScript("OnClick", onClick)
  return button
end

-- A dialog button: No in the raised fill, Yes in the accent
local function DialogButton(parent, text, primary, onClick)
  return UI.RaisedButton(parent, text, 64, onClick, primary)
end

-- A yes-or-no question over frame, which it dims and keeps clicks from. Ask(title,
-- description, onYes) shows it, the description optional; Yes or Enter closes it and calls
-- onYes, No or Escape only closes it.
function UI.Confirm(frame)
  local dialog = CreateFrame("Frame", nil, frame)
  dialog:SetAllPoints(frame)
  dialog:SetFrameStrata("FULLSCREEN_DIALOG")
  dialog:EnableMouse(true)
  dialog:EnableMouseWheel(true)
  dialog:EnableKeyboard(true)   -- so Escape answers No and closes nothing behind it
  UI.Fill(dialog, "BACKGROUND", { 0, 0, 0 }, 0.45):SetAllPoints()

  local panel = UI.Panel(dialog, C.panel)
  panel:SetWidth(340)
  panel:SetPoint("CENTER")
  UI.Shadow(panel)
  dialog.title = UI.Text(panel, 13)
  dialog.title:SetPoint("TOPLEFT", 14, -14)
  dialog.title:SetPoint("TOPRIGHT", -14, -14)
  dialog.description = UI.Text(panel, 11, C.dim)
  dialog.description:SetPoint("TOPLEFT", dialog.title, "BOTTOMLEFT", 0, -6)
  dialog.description:SetPoint("TOPRIGHT", dialog.title, "BOTTOMRIGHT", 0, -6)

  local onYes
  function dialog.Answer(yes)
    dialog:Hide()
    if yes then onYes() end
  end
  dialog.yes = DialogButton(panel, "Yes", true, function() dialog.Answer(true) end)
  dialog.yes:SetPoint("BOTTOMRIGHT", -14, 14)
  dialog.no = DialogButton(panel, "No", false, function() dialog.Answer(false) end)
  dialog.no:SetPoint("RIGHT", dialog.yes, "LEFT", -8, 0)

  dialog:SetScript("OnKeyDown", function(_, key)
    if key == "ENTER" then dialog.Answer(true) elseif key == "ESCAPE" then dialog.Answer(false) end
  end)
  -- Hidden with its frame, it stays hidden when the frame shows again
  dialog:SetScript("OnHide", dialog.Hide)

  function dialog.Ask(title, description, action)
    CloseList()
    onYes = action
    dialog.title:SetText(title)
    dialog.description:SetText(description or "")
    dialog.description:SetShown(description ~= nil)
    local text = dialog.title:GetStringHeight() + (description and 6 + dialog.description:GetStringHeight() or 0)
    panel:SetHeight(14 + text + 16 + 22 + 14)
    dialog:Show()
  end

  dialog:Hide()
  return dialog
end
