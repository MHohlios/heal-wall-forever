-- HealWall: the bindings screen in the HealWall settings panel. It edits the active talent
-- spec's bindings. A tab for each modifier lists the five buttons, each with an action
-- dropdown and a rank dropdown.
local _, ns = ...

local LABEL_WIDTH = 80
local ACTION_WIDTH = 200
local RANK_WIDTH = 130
local ROW_HEIGHT = 30
local TAB_WIDTH = 90
local MENU_MAX_HEIGHT = 400
local LATEST_RANK = 0   -- the rank menu's value for Latest rank, saved as no rank
local COUNT_COLOR = "|cff77ffbb"

local current = ns.MODIFIERS[1]
local tabs, rows = {}, {}
local specLabel, warning

-- The active spec group's talent tree with the most points, such as "Holy", or nil when
-- there isn't one. GetSpecializationInfo gives each tree's name and points spent, in the
-- same order as the deprecated GetTalentTabInfo.
local function TreeName()
  local specInfo = C_SpecializationInfo
  if not (specInfo and specInfo.GetSpecializationInfo and specInfo.GetNumSpecializationsForClassID) then
    return nil
  end
  local className, _, classID = UnitClass("player")
  local group = ns.ActiveSpecGroup()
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

local function Refresh()
  if not warning then return end
  local bindings = ns.ActiveBindings()
  specLabel:SetText(ns.SpecLabel(ns.ActiveSpecGroup(), TreeName()))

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

-- Builds the screen below anchor, the last of the panel's other controls
function ns.CreateBindingsScreen(panel, anchor)
  local heading = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  heading:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -36)
  heading:SetText("Click bindings: hover a bar and click to cast on that player")

  specLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  specLabel:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -8)

  warning = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  warning:SetPoint("TOPLEFT", specLabel, "BOTTOMLEFT", 0, -8)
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

  StaticPopupDialogs.HEALWALL_RESET_BINDINGS = {
    text = "Replace this spec's click bindings with the starter set?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      ns.ResetBindings()
      Refresh()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
  }
  local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  reset:SetSize(160, 22)
  reset:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -12)
  reset:SetText("Reset to starter set")
  reset:SetScript("OnClick", function() StaticPopup_Show("HEALWALL_RESET_BINDINGS") end)
end
