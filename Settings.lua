-- HealWall: the Esc > Options > AddOns > HealWall panel, also opened by /healwall and the
-- minimap button.
-- A canvas panel, with the bindings screen below these controls.
local _, ns = ...

local MIN_SCALE, MAX_SCALE, SCALE_STEP = 0.5, 2, 0.05

local category

local function ScaleText(scale)
  return string.format("Scale: %d%%", math.floor(scale * 100 + 0.5))
end

-- A labelled checkbox that calls onClick with its new checked state, for the caller to place
local function CreateCheckbox(panel, text, onClick)
  local checkbox = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  checkbox:SetScript("OnClick", function(self) onClick(self:GetChecked()) end)

  local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  label:SetPoint("LEFT", checkbox, "RIGHT", 2, 0)
  label:SetText(text)
  return checkbox
end

local function CreateLockCheckbox(panel, anchor)
  local checkbox = CreateCheckbox(panel, "Lock the frame in place", function(checked)
    HealWallDB.locked = checked
    ns.ApplyLock()
  end)
  checkbox:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", -4, -12)
  return checkbox
end

local function CreateClickTooltipCheckbox(panel, anchor)
  local checkbox = CreateCheckbox(panel, "Show click tooltip when hovering a bar", function(checked)
    HealWallDB.clickTooltip = checked
  end)
  checkbox:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
  return checkbox
end

local function CreateScaleSlider(panel, anchor)
  local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 4, -16)

  local slider = CreateFrame("Slider", nil, panel, "MinimalSliderTemplate")
  slider:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -8)
  slider:SetMinMaxValues(MIN_SCALE, MAX_SCALE)
  slider:SetValueStep(SCALE_STEP)
  slider:SetScript("OnValueChanged", function(_, value)
    label:SetText(ScaleText(value))
    ns.SetScale(value)   -- even an unchanged value, to replace a change waiting for combat to end
  end)

  local note = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  note:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -6)
  note:SetText("Moving and scaling wait until combat ends.")
  return slider
end

function ns.CreateSettingsPanel()
  local panel = CreateFrame("Frame")

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("HealWall")

  local lock = CreateLockCheckbox(panel, title)
  local clickTooltip = CreateClickTooltipCheckbox(panel, lock)
  local scale = CreateScaleSlider(panel, clickTooltip)
  ns.CreateBindingsScreen(panel, scale)

  panel:SetScript("OnShow", function()
    lock:SetChecked(HealWallDB.locked)
    clickTooltip:SetChecked(HealWallDB.clickTooltip)
    scale:SetValue(HealWallDB.scale)
    ns.RefreshBindingsScreen()
  end)

  category = Settings.RegisterCanvasLayoutCategory(panel, "HealWall")
  Settings.RegisterAddOnCategory(category)
end

function ns.OpenSettings()
  Settings.OpenToCategory(category:GetID())
end

SLASH_HEALWALL1 = "/healwall"
SlashCmdList.HEALWALL = ns.OpenSettings
