-- HealWall: the bindings screen in the HealWall settings panel. It edits the bindings the
-- active talent spec uses: one set for both specs, or the active spec's own once "Use
-- different clicks for each spec" is ticked. The other spec's can't be edited, since the
-- spellbook lists only the active spec's spells. A tab for each modifier lists the five
-- buttons, each with an action dropdown and a rank dropdown.
local _, ns = ...

local LABEL_WIDTH = 80
local ACTION_WIDTH = 200
local RANK_WIDTH = 130
local ROW_HEIGHT = 30
local TAB_WIDTH = 90
local RESET_WIDTH = 270   -- fits "Reset Discipline (spec 2) to starter set"
local MENU_MAX_HEIGHT = 400
local LATEST_RANK = 0   -- the rank menu's value for Latest rank, saved as no rank
local COUNT_COLOR = "|cff77ffbb"
local IN_USE = "  |cff5fdc5fin use|r"
local MARKER_WIDTH, MARKER_HEIGHT = 190, 26
local ACTIVE_MARKER = { fill = { 0.2, 0.16, 0.06 }, line = { 1, 0.82, 0 }, text = { 1, 1, 1 } }
local OTHER_MARKER = { fill = { 0.06, 0.06, 0.05 }, line = { 0.2, 0.2, 0.2 }, text = { 0.36, 0.34, 0.31 } }

local current = ns.MODIFIERS[1]
local tabs, rows = {}, {}
local section, perSpec, markers, scopeLine, warning, reset

-- A spec group's talent tree with the most points, such as "Holy", or nil when there isn't
-- one. GetSpecializationInfo gives each tree's name and points spent, in the
-- same order as the deprecated GetTalentTabInfo.
local function TreeName(group)
  local specInfo = C_SpecializationInfo
  if not (specInfo and specInfo.GetSpecializationInfo and specInfo.GetNumSpecializationsForClassID) then
    return nil
  end
  local className, _, classID = UnitClass("player")
  local trees = {}
  for index = 1, specInfo.GetNumSpecializationsForClassID(classID) do
    local _, name, _, _, _, _, points = specInfo.GetSpecializationInfo(index, false, false, nil, nil, group)
    trees[index] = { name = name, points = points }
  end
  return ns.MainTreeName(trees, className)
end

-- The action menu's value for a binding: "none", "target", "menu" or a spell name
local function ChoiceOf(binding)
  if not binding then return "none" end
  if binding.action == "spell" then return binding.spell end
  return binding.action
end

local function BindingFor(choice)
  if choice == "none" then return nil end
  if choice == "target" or choice == "menu" then return { action = choice } end
  return { action = "spell", spell = choice }
end

-- The active spec's name, then the other's
local function SpecNames()
  local names = ns.SpecNames(TreeName(1), TreeName(2))
  local active = ns.ActiveSpecGroup()
  return names[active], names[3 - active]
end

local function RefreshMarker(marker, name, active)
  local look = active and ACTIVE_MARKER or OTHER_MARKER
  marker.fill:SetColorTexture(unpack(look.fill))
  marker.line:SetColorTexture(unpack(look.line))
  marker.label:SetTextColor(unpack(look.text))
  marker.label:SetText(name .. (active and IN_USE or ""))
end

-- Says which specs these clicks are for. A character with one spec has no choice to make,
-- so nothing about specs shows.
local function RefreshScope()
  local separate = HealWallCharDB.clicksPerSpec
  local hasTwoSpecs = GetNumSpecGroups() > 1
  perSpec:SetShown(hasTwoSpecs)
  perSpec:SetChecked(separate)
  for _, marker in ipairs(markers) do marker:SetShown(separate) end

  if separate then
    local active, other = SpecNames()
    local activeGroup = ns.ActiveSpecGroup()
    RefreshMarker(markers[activeGroup], active, true)
    RefreshMarker(markers[3 - activeGroup], other, false)
    scopeLine:SetPoint("TOPLEFT", markers[1], "BOTTOMLEFT", 0, -6)
    scopeLine:SetText("These clicks are only for " .. active .. ". Switch to " .. other .. " to change its clicks.")
    reset:SetText("Reset " .. active .. " to starter set")
  else
    if hasTwoSpecs then
      scopeLine:SetPoint("TOPLEFT", perSpec, "BOTTOMLEFT", 4, -4)
      scopeLine:SetText("These clicks work in both of your specs.")
    else
      scopeLine:SetPoint("TOPLEFT", section, "BOTTOMLEFT")
      scopeLine:SetText("")
    end
    reset:SetText("Reset to starter set")
  end
end

local function Refresh()
  if not reset then return end
  local bindings = ns.ActiveBindings()
  RefreshScope()

  local cures = ns.UncoveredCures(ns.Spellbook(), bindings)
  warning:SetText(ns.UncoveredCuresWarning(cures))

  for _, tab in ipairs(tabs) do
    local count = ns.CountBound(bindings, tab.modifier.prefix)
    tab:SetText(tab.modifier.label .. (count > 0 and (" " .. COUNT_COLOR .. count .. "|r") or ""))
    if tab.modifier == current then tab:LockHighlight() else tab:UnlockHighlight() end
  end

  for _, row in ipairs(rows) do
    local binding = bindings[row.click()]
    row.action:SetDefaultText(binding and binding.spell or "None")
    row.action:GenerateMenu()
    local isSpell = binding ~= nil and binding.action == "spell"
    row.rank:SetShown(isSpell)
    if isSpell then
      row.rank:SetDefaultText(binding.rank and ("Rank " .. binding.rank) or "Latest rank")
      row.rank:GenerateMenu()
    end
  end
end
ns.RefreshBindingsScreen = Refresh

-- A popup acts on the clicks its text named, so it closes when the active spec changes
function ns.HideBindingsPopups()
  StaticPopup_Hide("HEALWALL_SHARE_CLICKS")
  StaticPopup_Hide("HEALWALL_RESET_BINDINGS")
end

-- Ticking separates the clicks at once. Unticking replaces the other spec's, so it asks
-- first, and Refresh keeps the box ticked until then.
local function OnPerSpecClicked(checked)
  if checked then
    StaticPopup_Hide("HEALWALL_RESET_BINDINGS")
    ns.SeparateClicks()
  else
    StaticPopup_Show("HEALWALL_SHARE_CLICKS", SpecNames())
  end
  Refresh()
end

local function OnResetClicked()
  local clicks = HealWallCharDB.clicksPerSpec and "your " .. SpecNames() .. " clicks" or "this character's clicks"
  StaticPopup_Show("HEALWALL_RESET_BINDINGS", clicks)
end

local function DefinePopup(name, text, onAccept)
  StaticPopupDialogs[name] = {
    text = text,
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      onAccept()
      Refresh()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
  }
end

DefinePopup("HEALWALL_SHARE_CLICKS", "Use your %s clicks in both specs?\nYour %s clicks will be replaced.", function()
  StaticPopup_Hide("HEALWALL_RESET_BINDINGS")
  ns.ShareClicks()
end)
DefinePopup("HEALWALL_RESET_BINDINGS", "Replace %s with the starter set?", function() ns.ResetBindings() end)

local function SetUpActionMenu(row)
  row.action:SetupMenu(function(_, root)
    root:SetScrollMode(MENU_MAX_HEIGHT)
    local function IsSelected(choice) return ChoiceOf(ns.ActiveBindings()[row.click()]) == choice end
    local function Select(choice)
      ns.SetBinding(row.click(), BindingFor(choice))
      Refresh()
    end
    root:CreateRadio("None", IsSelected, Select, "none")
    root:CreateRadio("Target", IsSelected, Select, "target")
    root:CreateRadio("Menu", IsSelected, Select, "menu")
    for _, spell in ipairs(ns.Spellbook().names) do
      root:CreateRadio(spell, IsSelected, Select, spell)
    end
  end)
end

local function SetUpRankMenu(row)
  row.rank:SetupMenu(function(_, root)
    local binding = ns.ActiveBindings()[row.click()]
    if not binding or binding.action ~= "spell" then return end
    local function IsSelected(rank) return (binding.rank or LATEST_RANK) == rank end
    local function Select(rank)
      local chosen = rank ~= LATEST_RANK and rank or nil
      ns.SetBinding(row.click(), { action = "spell", spell = binding.spell, rank = chosen })
      Refresh()
    end
    root:CreateRadio("Latest rank", IsSelected, Select, LATEST_RANK)
    for _, rank in ipairs(ns.ChoosableRanks(ns.Spellbook(), binding.spell)) do
      root:CreateRadio("Rank " .. rank, IsSelected, Select, rank)
    end
  end)
end

local function CreateRow(panel, anchor, button)
  local row = {}
  function row.click() return current.prefix .. button.suffix end

  local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT")
  label:SetSize(LABEL_WIDTH, ROW_HEIGHT)
  label:SetJustifyH("LEFT")
  label:SetText(button.label)

  row.action = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
  row.action:SetWidth(ACTION_WIDTH)
  row.action:SetPoint("LEFT", label, "RIGHT", 8, 0)
  SetUpActionMenu(row)

  row.rank = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
  row.rank:SetWidth(RANK_WIDTH)
  row.rank:SetPoint("LEFT", row.action, "RIGHT", 8, 0)
  SetUpRankMenu(row)

  row.label = label
  return row
end

local function CreateTab(panel, modifier, previous, anchor)
  local tab = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  tab:SetSize(TAB_WIDTH, 22)
  if previous then
    tab:SetPoint("LEFT", previous, "RIGHT", 4, 0)
  else
    tab:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
  end
  tab.modifier = modifier
  tab:SetScript("OnClick", function()
    current = modifier
    Refresh()
  end)
  return tab
end

-- A spec's name on a tab-like plate. It takes no clicks: you switch spec in the game.
local function CreateMarker(panel)
  local marker = CreateFrame("Frame", nil, panel)
  marker:SetSize(MARKER_WIDTH, MARKER_HEIGHT)
  marker.fill = marker:CreateTexture(nil, "BACKGROUND")
  marker.fill:SetAllPoints(marker)
  marker.line = marker:CreateTexture(nil, "ARTWORK")
  marker.line:SetSize(MARKER_WIDTH, 2)
  marker.line:SetPoint("BOTTOMLEFT")
  marker.label = marker:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  marker.label:SetPoint("CENTER")
  return marker
end

-- Builds the screen below anchor, the divider under the section's heading
function ns.CreateBindingsScreen(panel, anchor)
  section = anchor
  perSpec = ns.CreateCheckbox(panel, "Use different clicks for each spec", OnPerSpecClicked)
  perSpec:SetPoint("TOPLEFT", section, "BOTTOMLEFT", -4, -4)

  markers = { CreateMarker(panel), CreateMarker(panel) }
  markers[1]:SetPoint("TOPLEFT", perSpec, "BOTTOMLEFT", 4, -4)
  markers[2]:SetPoint("LEFT", markers[1], "RIGHT", 4, 0)

  scopeLine = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")

  warning = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  warning:SetPoint("TOPLEFT", scopeLine, "BOTTOMLEFT", 0, -6)
  warning:SetHeight(12)
  warning:SetTextColor(1, 0.6, 0.1)

  local previous
  for _, modifier in ipairs(ns.MODIFIERS) do
    previous = CreateTab(panel, modifier, previous, warning)
    tabs[#tabs + 1] = previous
  end

  local columns = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  columns:SetPoint("TOPLEFT", tabs[1], "BOTTOMLEFT", 0, -10)
  columns:SetText("Button")
  local spellColumn = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  spellColumn:SetPoint("LEFT", columns, "LEFT", LABEL_WIDTH + 8, 0)
  spellColumn:SetText("Spell")
  local rankColumn = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  rankColumn:SetPoint("LEFT", spellColumn, "LEFT", ACTION_WIDTH + 8, 0)
  rankColumn:SetText("Rank")

  local rowAnchor = columns
  for _, button in ipairs(ns.BUTTONS) do
    local row = CreateRow(panel, rowAnchor, button)
    rows[#rows + 1] = row
    rowAnchor = row.label
  end

  local note = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  note:SetPoint("TOPLEFT", rowAnchor, "BOTTOMLEFT", 0, -12)
  note:SetText("Changes made in combat apply when combat ends.")

  reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  reset:SetSize(RESET_WIDTH, 22)
  reset:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -12)
  reset:SetScript("OnClick", OnResetClicked)
end
