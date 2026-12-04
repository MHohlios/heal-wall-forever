-- HealWall: the Esc > Options > AddOns > HealWall panel, also opened by /healwall.
-- A canvas panel, with the bindings screen below these controls.
local _, ns = ...

local MIN_SCALE, MAX_SCALE, SCALE_STEP = 0.5, 2, 0.05

local category

local function ScaleText(scale)
  return string.format("Scale: %d%%", math.floor(scale * 100 + 0.5))
end

local function CreateLockCheckbox(panel, anchor)
  local checkbox = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  checkbox:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", -4, -12)
  checkbox:SetScript("OnClick", function(self)
    HealWallDB.locked = self:GetChecked()
    ns.ApplyLock()
  end)

  local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  label:SetPoint("LEFT", checkbox, "RIGHT", 2, 0)
  label:SetText("Lock the frame in place")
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
  local scale = CreateScaleSlider(panel, lock)
  ns.CreateBindingsScreen(panel, scale)

  panel:SetScript("OnShow", function()
    lock:SetChecked(HealWallDB.locked)
    scale:SetValue(HealWallDB.scale)
    ns.RefreshBindingsScreen()
  end)

  category = Settings.RegisterCanvasLayoutCategory(panel, "HealWall")
  Settings.RegisterAddOnCategory(category)
end

SLASH_HEALWALL1 = "/healwall"
SlashCmdList.HEALWALL = function()
  Settings.OpenToCategory(category:GetID())
end
