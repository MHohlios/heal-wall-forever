-- HealWall: the Esc > Options > AddOns > HealWall panel, also opened by /healwall and the
-- minimap button.
-- A canvas panel in two sections, each headed with whose settings it changes: the frame's,
-- shared by every character, and this character's clicks, the bindings screen. A class with
-- buffs to keep up gets a second page under it, Buffs. Every class gets a Consumables page.
-- The game's Settings canvas is about 601 pixels tall and doesn't scroll; with every line
-- showing, the panel takes about 591.
local _, ns = ...

local MIN_SCALE, MAX_SCALE, SCALE_STEP = 0.5, 2, 0.05
local SECTION_WIDTH = 632
local CHECKBOX_SIZE = 26

local category

local function ScaleText(scale)
  return string.format("Scale: %d%%", math.floor(scale * 100 + 0.5))
end

-- A section's heading, gap pixels below anchor, with its scope on the right and a divider
-- line under both. Returns the divider, for the section's first control to sit below.
local function CreateSection(panel, anchor, gap, text, scopeText)
  local heading = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalMed2")
  heading:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -gap)
  heading:SetText(text)

  local divider = panel:CreateTexture(nil, "ARTWORK")
  divider:SetColorTexture(0.35, 0.29, 0.16)
  divider:SetSize(SECTION_WIDTH, 1)
  divider:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -4)

  local scope = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  scope:SetPoint("BOTTOMRIGHT", divider, "TOPRIGHT", 0, 4)
  scope:SetText(scopeText)
  return divider
end

-- A labelled checkbox that calls onClick with its new checked state, for the caller to place
function ns.CreateCheckbox(panel, text, onClick)
  local checkbox = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  checkbox:SetSize(CHECKBOX_SIZE, CHECKBOX_SIZE)
  checkbox:SetScript("OnClick", function(self) onClick(self:GetChecked()) end)

  local label = checkbox:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  label:SetPoint("LEFT", checkbox, "RIGHT", 2, 0)
  label:SetText(text)
  return checkbox
end

local function CreateLockCheckbox(panel, anchor)
  local checkbox = ns.CreateCheckbox(panel, "Lock the frame in place", function(checked)
    HealWallDB.locked = checked
    ns.ApplyLock()
  end)
  checkbox:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", -4, -4)
  return checkbox
end

local function CreateClickTooltipCheckbox(panel, anchor)
  local checkbox = ns.CreateCheckbox(panel, "Show click tooltip when hovering a bar", function(checked)
    HealWallDB.clickTooltip = checked
  end)
  checkbox:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT")
  return checkbox
end

-- A label and a radio button for each option, on one line, so the panel still fits. Each
-- option is a value and its text; choosing one calls choose with its value.
local function CreateRadioChoice(panel, anchor, text, options, choose)
  local choice = CreateFrame("Frame", nil, panel)
  choice:SetSize(SECTION_WIDTH, CHECKBOX_SIZE)
  choice:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT")

  local label = choice:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  label:SetPoint("LEFT", 4, 0)
  label:SetText(text)

  local radios = {}
  function choice.ShowChosen(value)
    for radioValue, radio in pairs(radios) do radio:SetChecked(radioValue == value) end
  end
  local after, gap = label, 10
  for _, option in ipairs(options) do
    local value = option[1]
    local radio = CreateFrame("CheckButton", nil, choice, "UIRadioButtonTemplate")
    radio:SetPoint("LEFT", after, "RIGHT", gap, 0)
    radio:SetScript("OnClick", function()
      choice.ShowChosen(value)
      choose(value)
    end)
    local radioLabel = radio:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    radioLabel:SetPoint("LEFT", radio, "RIGHT", 4, 0)
    radioLabel:SetText(option[2])
    radios[value] = radio
    after, gap = radioLabel, 16
  end
  return choice
end

local function CreateScaleSlider(panel, anchor)
  local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 4, -8)

  local slider = CreateFrame("Slider", nil, panel, "MinimalSliderTemplate")
  slider:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -6)
  slider:SetMinMaxValues(MIN_SCALE, MAX_SCALE)
  slider:SetValueStep(SCALE_STEP)
  slider:SetScript("OnValueChanged", function(_, value)
    label:SetText(ScaleText(value))
    ns.SetScale(value)   -- even an unchanged value, to replace a change waiting for combat to end
  end)

  local note = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  note:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -4)
  note:SetText("Moving and scaling wait until combat ends.")
  return slider
end

local function CreateBuffCheckbox(panel, buff, setChecked)
  local icon = C_Spell.GetSpellTexture(buff.ranks[1])
  local checkbox = ns.CreateCheckbox(panel, string.format("|T%s:18|t %s", icon, buff.name), function(checked)
    setChecked(buff, checked)
  end)
  local who = checkbox:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  who:SetPoint("RIGHT", checkbox, "LEFT", SECTION_WIDTH + 4, 0)
  who:SetText(buff.who)
  return checkbox
end

-- Shows a section's checkboxes for these buffs, ticked as isChecked says, and returns how
-- far below the section's divider they end
local function ShowBuffCheckboxes(checkboxes, section, buffs, isChecked)
  local y = -4
  for _, buff in ipairs(buffs) do
    local checkbox = checkboxes[buff]
    checkbox:SetPoint("TOPLEFT", section, "BOTTOMLEFT", -4, y)
    checkbox:SetChecked(isChecked(buff))
    checkbox:Show()
    y = y - CHECKBOX_SIZE
  end
  return y
end

-- The Buffs page: the buttons' size, shared by every character, then a checkbox for each buff
-- the character knows when it opens, and again for each battle buff, kept up in combat too
local function CreateBuffsPage(buffs)
  local panel = CreateFrame("Frame")
  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("HealWall: Buffs")
  local buttonSection = CreateSection(panel, title, 12, "Button", "Shared by all your characters")
  local size = CreateRadioChoice(panel, buttonSection, "Buff button size:",
    { { "large", "Large" }, { "small", "Small" } }, ns.SetBuffButtonSize)
  size:SetPoint("TOPLEFT", buttonSection, "BOTTOMLEFT", -4, -4)
  local section = CreateSection(panel, size, 12, "Out of combat", "Only for " .. UnitName("player"))
  -- Placed under the first section's checkboxes, however many show, and hidden while the
  -- character knows no battle buff. The anchor is sized, so one point places it fully.
  local battleAnchor = CreateFrame("Frame", nil, panel)
  battleAnchor:SetSize(SECTION_WIDTH, 1)
  local battleHeading = CreateFrame("Frame", nil, panel)
  battleHeading:SetAllPoints()
  local battleSection = CreateSection(battleHeading, battleAnchor, 12, "In combat too", "Buffs on you")

  local checkboxes, battleCheckboxes = {}, {}
  for _, buff in ipairs(buffs) do checkboxes[buff] = CreateBuffCheckbox(panel, buff, ns.SetBuffWatched) end
  for _, buff in ipairs(ns.BattleBuffs(buffs)) do
    battleCheckboxes[buff] = CreateBuffCheckbox(panel, buff, ns.SetBattleBuffChosen)
  end

  local note = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  note:SetWidth(SECTION_WIDTH)
  note:SetJustifyH("LEFT")
  local noteText = "Untick a buff to stop watching it. To use a key or the mouse wheel for the button, set "
    .. "\"Cast next missing buff\" in Options > Keybindings."
  local battleNoteText = " In combat the button and its key cast the buff ticked under In combat too."

  panel:SetScript("OnShow", function()
    size.ShowChosen(HealWallDB.buffButtonSize)
    for _, checkbox in pairs(checkboxes) do checkbox:Hide() end
    for _, checkbox in pairs(battleCheckboxes) do checkbox:Hide() end
    local known = ns.KnownBuffs()
    local y = ShowBuffCheckboxes(checkboxes, section, known, ns.IsBuffWatched)
    local battleBuffs = ns.BattleBuffs(known)
    local lastSection = section
    battleHeading:SetShown(#battleBuffs > 0)
    if #battleBuffs > 0 then
      battleAnchor:SetPoint("TOPLEFT", section, "BOTTOMLEFT", 0, y)
      lastSection = battleSection
      y = ShowBuffCheckboxes(battleCheckboxes, battleSection, battleBuffs, ns.IsBattleBuffChosen)
    end
    note:SetPoint("TOPLEFT", lastSection, "BOTTOMLEFT", 0, y - 8)
    note:SetText(noteText .. (#battleBuffs > 0 and battleNoteText or ""))
  end)

  panel:Hide()   -- or the game's first Show changes nothing, and OnShow doesn't run
  Settings.RegisterCanvasLayoutSubcategory(category, panel, "Buffs")
end

-- The Consumables page's columns, by the x of their centres in the section
local CONSUMABLE_COLUMNS = { cost = 390, solo = 460, group = 530, raid = 600 }
local CONSUMABLE_COLUMN_NAMES = { cost = "Cost", solo = "Solo", group = "Group", raid = "Raid" }

local function AddCentredText(panel, section, column, y, text, font)
  local label = panel:CreateFontString(nil, "ARTWORK", font)
  label:SetPoint("TOP", section, "BOTTOMLEFT", CONSUMABLE_COLUMNS[column], y)
  label:SetText(text)
end

-- A heading over a group of consumables, with a line under it
local function AddConsumableGroup(panel, section, y, text)
  local heading = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  heading:SetPoint("TOPLEFT", section, "BOTTOMLEFT", 0, y - 10)
  heading:SetText(text)
  local line = panel:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(0.2, 0.2, 0.2)
  line:SetSize(SECTION_WIDTH, 1)
  line:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -3)
  return y - 30
end

-- A consumable's icon, name, note and cost, and a checkbox for each context, added to boxes
local function AddConsumable(panel, section, y, consumable, boxes)
  local name = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  name:SetPoint("TOPLEFT", section, "BOTTOMLEFT", 0, y - 6)
  name:SetText(string.format("|T%s:18|t %s", C_Item.GetItemIconByID(ns.PictureItem(consumable)), consumable.name))
  local note = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  note:SetPoint("LEFT", name, "RIGHT", 8, 0)
  note:SetText(consumable.note or "")
  AddCentredText(panel, section, "cost", y - 6, consumable.cost, "GameFontNormal")
  for _, where in ipairs(ns.CONTEXTS) do
    local checkbox = ns.CreateCheckbox(panel, "", function(checked)
      ns.SetConsumableWanted(consumable, where, checked)
    end)
    checkbox:SetPoint("TOP", section, "BOTTOMLEFT", CONSUMABLE_COLUMNS[where], y)
    boxes[#boxes + 1] = { checkbox = checkbox, consumable = consumable, where = where }
  end
  return y - CHECKBOX_SIZE
end

-- The Consumables page: which consumables to be reminded of alone, in a party and in a raid
local function CreateConsumablesPage()
  local panel = CreateFrame("Frame")
  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("HealWall: Consumables")
  local section = CreateSection(panel, title, 12, "Remind me", "Only for " .. UnitName("player"))

  for column, text in pairs(CONSUMABLE_COLUMN_NAMES) do
    AddCentredText(panel, section, column, -8, text, "GameFontNormal")
  end
  local boxes = {}
  local y = AddConsumableGroup(panel, section, -16, "Buffs on you")
  for _, consumable in ipairs(ns.BUFF_CONSUMABLES) do y = AddConsumable(panel, section, y, consumable, boxes) end
  y = AddConsumableGroup(panel, section, y, "Carry in bags")
  for _, consumable in ipairs(ns.CARRIED_CONSUMABLES) do y = AddConsumable(panel, section, y, consumable, boxes) end

  local note = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  note:SetPoint("TOPLEFT", section, "BOTTOMLEFT", 0, y - 12)
  note:SetWidth(SECTION_WIDTH)
  note:SetJustifyH("LEFT")
  note:SetText("Solo is when you are alone, Group in a party, Raid in a raid. Untick a box to stop the reminder "
    .. "there. Defaults keep the pricey ones to raids.")

  panel:SetScript("OnShow", function()
    for _, box in ipairs(boxes) do
      box.checkbox:SetChecked(ns.IsConsumableWanted(box.consumable, box.where, HealWallCharDB.consumables))
    end
  end)

  panel:Hide()   -- or the game's first Show changes nothing, and OnShow doesn't run
  Settings.RegisterCanvasLayoutSubcategory(category, panel, "Consumables")
end

function ns.CreateSettingsPanel()
  local panel = CreateFrame("Frame")

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("HealWall")

  local frameSection = CreateSection(panel, title, 12, "Frame", "Shared by all your characters")
  local lock = CreateLockCheckbox(panel, frameSection)
  local clickTooltip = CreateClickTooltipCheckbox(panel, lock)
  local raidSide = CreateRadioChoice(panel, clickTooltip, "Raid groups:",
    { { "right", "Right of my group" }, { "left", "Left of my group" } }, ns.SetRaidSide)
  local scale = CreateScaleSlider(panel, raidSide)
  local clicksSection = CreateSection(panel, scale, 30, "Clicks", "Only for " .. UnitName("player"))
  ns.CreateBindingsScreen(panel, clicksSection)

  panel:SetScript("OnShow", function()
    lock:SetChecked(HealWallDB.locked)
    clickTooltip:SetChecked(HealWallDB.clickTooltip)
    raidSide.ShowChosen(HealWallDB.raidSide)
    scale:SetValue(HealWallDB.scale)
    ns.RefreshBindingsScreen()
  end)

  category = Settings.RegisterCanvasLayoutCategory(panel, "HealWall")
  Settings.RegisterAddOnCategory(category)
  local buffs = ns.ClassBuffs()
  if buffs then CreateBuffsPage(buffs) end
  CreateConsumablesPage()
end

function ns.OpenSettings()
  Settings.OpenToCategory(category:GetID())
end

SLASH_HEALWALL1 = "/healwall"
SlashCmdList.HEALWALL = ns.OpenSettings
