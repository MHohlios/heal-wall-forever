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

-- A 1-pixel line round region, drawn on frame, which is the region unless given
function UI.Border(frame, color, alpha, region)
  region = region or frame
  local edges = {
    { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
    { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" },
  }
  for index, corners in ipairs(edges) do
    local edge = UI.Fill(frame, "BORDER", color, alpha)
    edge:SetPoint(corners[1], region)
    edge:SetPoint(corners[2], region)
    if index <= 2 then edge:SetHeight(1) else edge:SetWidth(1) end
  end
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
-- every character's, or only this one's, in the accent
function UI.Card(parent, heading, forCharacter)
  local card = UI.Panel(parent, C.panel)
  UI.Heading(card, heading):SetPoint("TOPLEFT", UI.CARD_PADDING, -12)

  local chip = UI.Text(card, 10, forCharacter and C.accent or C.dim)
  chip:SetPoint("TOPRIGHT", -UI.CARD_PADDING - 7, -12)
  chip:SetText(forCharacter and ("Only " .. UnitName("player")) or "All characters")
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
