-- HealWall: the Clicks page of the settings window. It edits the bindings the active talent
-- spec uses: one set for both specs, or the active spec's own once "Use different clicks for
-- each spec" is ticked. The other spec's can't be edited, since the spellbook lists only the
-- active spec's spells. A switch for each modifier lists the five buttons, each with an
-- action dropdown and a rank dropdown.
local _, ns = ...
local UI = ns.UI
local C = UI.COLORS

local LABEL_WIDTH = 80
local ACTION_WIDTH = 200
local RANK_WIDTH = 130
local ROW_HEIGHT = 28
local MODIFIER_WIDTH = 62   -- fits "Shift 5"
local RESET_WIDTH = 270     -- fits "Reset Discipline (spec 2) to starter set"
local MENU_MAX_HEIGHT = 400
local LATEST_RANK = 0   -- the rank menu's value for Latest rank, saved as no rank
local IN_USE = " · in use"
local MARKER_WIDTH = 130   -- fits "Discipline · in use" beside the per-spec box
local SPECS_HEIGHT = 88
local WARNING_TOP, TABLE_TOP = -38, -56   -- in the Mouse buttons card

local current = ns.MODIFIERS[1]
local rows = {}
local specs, mouseButtons, perSpec, markers, scopeLine, modifiers, warning, reset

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

-- The action menu's value for a binding: "none", "target", "focus", "menu" or a spell name
local function ChoiceOf(binding)
  if not binding then return "none" end
  if binding.action == "spell" then return binding.spell end
  return binding.action
end

local function BindingFor(choice)
  if choice == "none" then return nil end
  if choice == "target" or choice == "focus" or choice == "menu" then return { action = choice } end
  return { action = "spell", spell = choice }
end

-- The active spec's name, then the other's
local function SpecNames()
  local names = ns.SpecNames(TreeName(1), TreeName(2))
  local active = ns.ActiveSpecGroup()
  return names[active], names[3 - active]
end

-- The settings window's header names the spec in use
function ns.ActiveSpecName()
  return (SpecNames())
end

-- Says which specs these clicks are for. A character with one spec has no choice to make,
-- so the Specs card hides.
local function RefreshScope()
  local separate = HealWallCharDB.clicksPerSpec
  local hasTwoSpecs = GetNumSpecGroups() > 1
  specs:SetShown(hasTwoSpecs)
  UI.Stack(mouseButtons, hasTwoSpecs and specs or nil)
  perSpec:SetChecked(separate)
  markers:SetShown(separate)

  if separate then
    local active, other = SpecNames()
    local activeGroup = ns.ActiveSpecGroup()
    markers.SetLabel(activeGroup, active .. IN_USE)
    markers.SetLabel(3 - activeGroup, other)
    markers.ShowChosen(activeGroup)
    scopeLine:SetText("These clicks are only for " .. active .. ". Switch to " .. other .. " to change its clicks.")
    reset:SetText("Reset " .. active .. " to starter set")
  else
    scopeLine:SetText("These clicks work in both of your specs.")
    reset:SetText("Reset to starter set")
  end
end

local function Refresh()
  local bindings = ns.ActiveBindings()
  RefreshScope()

  local cures = ns.UncoveredCures(ns.Spellbook(), bindings)
  warning:SetText(ns.UncoveredCuresWarning(cures))

  for _, modifier in ipairs(ns.MODIFIERS) do
    local count = ns.CountBound(bindings, modifier.prefix)
    modifiers.SetLabel(modifier, modifier.label .. (count > 0 and (" " .. count) or ""))
  end
  modifiers.ShowChosen(current)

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
    root:CreateRadio("Focus", IsSelected, Select, "focus")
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

-- A row of the Mouse buttons table: a button's name, its action and its rank
local function CreateRow(card, index, button)
  local row = {}
  function row.click() return current.prefix .. button.suffix end

  local y = TABLE_TOP - 14 - (index - 0.5) * ROW_HEIGHT
  local line = UI.Fill(card, "ARTWORK", C.line)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", UI.CARD_PADDING, y + ROW_HEIGHT / 2)
  line:SetPoint("TOPRIGHT", -UI.CARD_PADDING, y + ROW_HEIGHT / 2)
  local label = UI.Text(card, 12)
  label:SetPoint("LEFT", card, "TOPLEFT", UI.CARD_PADDING, y)
  label:SetText(button.label)

  row.action = CreateFrame("DropdownButton", nil, card, "WowStyle1DropdownTemplate")
  row.action:SetWidth(ACTION_WIDTH)
  row.action:SetPoint("LEFT", card, "TOPLEFT", UI.CARD_PADDING + LABEL_WIDTH, y)
  SetUpActionMenu(row)

  row.rank = CreateFrame("DropdownButton", nil, card, "WowStyle1DropdownTemplate")
  row.rank:SetWidth(RANK_WIDTH)
  row.rank:SetPoint("LEFT", row.action, "RIGHT", 8, 0)
  SetUpRankMenu(row)
  return row
end

local function ChooseModifier(modifier)
  current = modifier
  Refresh()
end

-- The Specs card: the per-spec box, and once it's ticked both specs, the one in use marked.
-- The marks take no clicks: you switch spec in the game.
local function CreateSpecsCard(page)
  specs = UI.Card(page, "Specs", true)
  UI.Stack(specs)
  specs:SetHeight(SPECS_HEIGHT)
  local y = UI.CARD_CONTENT_TOP - 14
  perSpec = UI.Check(specs, "Use different clicks for each spec", 240, OnPerSpecClicked)
  perSpec:SetPoint("LEFT", specs, "TOPLEFT", UI.CARD_PADDING, y)
  markers = UI.Segmented(specs, { { 1, "" }, { 2, "" } }, MARKER_WIDTH)
  markers:SetPoint("RIGHT", specs, "TOPRIGHT", -UI.CARD_PADDING, y)
  scopeLine = UI.Text(specs, 11, C.faint)
  scopeLine:SetPoint("TOPLEFT", UI.CARD_PADDING, y - 20)
end

-- The Mouse buttons card: a switch for each modifier, with how many of its clicks are
-- bound, any cure no click casts, and the table of the five buttons
local function CreateMouseButtonsCard(page)
  mouseButtons = UI.Card(page, "Mouse buttons", true)
  mouseButtons:SetHeight(-TABLE_TOP + 14 + #ns.BUTTONS * ROW_HEIGHT + 6)
  local options = {}
  for index, modifier in ipairs(ns.MODIFIERS) do options[index] = { modifier, modifier.label } end
  modifiers = UI.Segmented(mouseButtons, options, MODIFIER_WIDTH, ChooseModifier)
  modifiers:SetPoint("RIGHT", mouseButtons.chip, "LEFT", -10, 0)

  warning = UI.Text(mouseButtons, 11, C.warn)
  warning:SetPoint("TOPLEFT", UI.CARD_PADDING, WARNING_TOP)

  local x = UI.CARD_PADDING
  for _, column in ipairs({ { "Button", LABEL_WIDTH }, { "Spell", ACTION_WIDTH + 8 }, { "Rank", 0 } }) do
    UI.Heading(mouseButtons, column[1]):SetPoint("TOPLEFT", x, TABLE_TOP)
    x = x + column[2]
  end
  for index, button in ipairs(ns.BUTTONS) do rows[index] = CreateRow(mouseButtons, index, button) end
end

-- Builds the Clicks page and returns its Refresh
function ns.CreateClicksPage(page)
  CreateSpecsCard(page)
  CreateMouseButtonsCard(page)

  reset = UI.Button(page, "", RESET_WIDTH, OnResetClicked)
  reset:SetPoint("TOPLEFT", mouseButtons, "BOTTOMLEFT", 0, -8)
  local note = UI.Text(page, 11, C.faint)
  note:SetPoint("RIGHT", mouseButtons, "BOTTOMRIGHT", 0, -19)
  note:SetText("Changes made in combat apply when combat ends.")
  return Refresh
end
