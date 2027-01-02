-- HealWall: the settings window's pages, and the short page under Esc > Options > AddOns >
-- HealWall that opens it. The pages are Frame, Clicks (BindingsScreen.lua), Buffs for a
-- class with buffs to keep up, Consumables, and Alerts for a Priest. Each card says whose
-- settings it changes: the frame's and the buff button's size are shared by every
-- character; the rest are only this character's.
local _, ns = ...
local UI = ns.UI
local C = UI.COLORS

local MIN_SCALE, MAX_SCALE, SCALE_STEP = 0.5, 2, 0.05
local ROW_HEIGHT = 30
local CONTROL_X = 162   -- where a row's control starts, after its label
local CHECK_WIDTH = 320
local TOOLTIP_PLACE_WIDTH = 110   -- each segment of the tooltip placement switch
local RAID_LAYOUT_WIDTH = 84      -- each segment of the raid layout switches
local DIMMED_ALPHA = 0.4

local function Percent(scale)
  return string.format("%d%%", math.floor(scale * 100 + 0.5))
end

local function RowY(index)
  return UI.CARD_CONTENT_TOP - (index - 0.5) * ROW_HEIGHT
end

local function CardHeight(rows)
  return -UI.CARD_CONTENT_TOP + rows * ROW_HEIGHT + 6
end

-- A row in card: a label, then the control, and a hint on the right
local function AddRow(card, index, text, control, hint)
  local y = RowY(index)
  local label = UI.Text(card, 12, C.dim)
  label:SetPoint("LEFT", card, "TOPLEFT", UI.CARD_PADDING, y)
  label:SetText(text)
  control:SetPoint("LEFT", card, "TOPLEFT", CONTROL_X, y)
  if hint then
    local hintText = UI.Text(card, 11, C.faint)
    hintText:SetPoint("RIGHT", card, "TOPRIGHT", -UI.CARD_PADDING, y)
    hintText:SetText(hint)
  end
end

local function AddCheckRow(card, index, text, onClick)
  local check = UI.Check(card, text, CHECK_WIDTH, onClick)
  check:SetPoint("LEFT", card, "TOPLEFT", UI.CARD_PADDING, RowY(index))
  return check
end

local function CreateFramePage(page)
  local layout = UI.Card(page, "Layout", false)
  UI.Stack(layout)
  layout:SetHeight(CardHeight(5))
  local raidSide = UI.Segmented(layout, { { "left", "Left" }, { "right", "Right" } }, 60, ns.SetRaidSide)
  AddRow(layout, 1, "Other raid groups go", raidSide)
  local allSmall = { "small", "All small" }
  local smallRaids = UI.Segmented(layout, { { "mine", "My group big" }, { "both", "Both big" }, allSmall },
    RAID_LAYOUT_WIDTH, function(choice) ns.SetRaidLayout("smallRaidLayout", choice) end)
  AddRow(layout, 2, "Raids of 10 or fewer", smallRaids)
  local bigRaids = UI.Segmented(layout, { { "mine", "My group big" }, { "all", "All big" }, allSmall },
    RAID_LAYOUT_WIDTH, function(choice) ns.SetRaidLayout("bigRaidLayout", choice) end)
  AddRow(layout, 3, "Bigger raids", bigRaids)

  local debuffLook = UI.Segmented(layout, { { "edge", "Edge" }, { "bar", "Whole bar" } }, RAID_LAYOUT_WIDTH,
    ns.SetCurableDebuffLook)
  AddRow(layout, 4, "Show curable debuffs as", debuffLook)

  local scale = UI.Slider(layout, 170)
  AddRow(layout, 5, "Scale", scale)
  local percent = UI.Text(layout, 12)
  percent:SetPoint("LEFT", scale, "RIGHT", 10, 0)
  scale:SetMinMaxValues(MIN_SCALE, MAX_SCALE)
  scale:SetValueStep(SCALE_STEP)
  scale:SetScript("OnValueChanged", function(_, value)
    percent:SetText(Percent(value))
    ns.SetScale(value)   -- even an unchanged value, to replace a change waiting for combat to end
  end)

  local behaviour = UI.Card(page, "Behaviour", false)
  UI.Stack(behaviour, layout)
  behaviour:SetHeight(CardHeight(3))
  local lock = AddCheckRow(behaviour, 1, "Lock the frame in place", function(checked)
    HealWallDB.locked = checked
    ns.ApplyLock()
  end)
  local tooltipPlace = UI.Segmented(behaviour, { { "beside", "Beside the frame" }, { "default", "Where tooltips go" } },
    TOOLTIP_PLACE_WIDTH, function(place) HealWallDB.clickTooltipPlace = place end)
  AddRow(behaviour, 3, "Tooltip goes", tooltipPlace)
  -- Dimmed while there's no tooltip to place
  local function DimTooltipPlace()
    tooltipPlace:SetAlpha(HealWallDB.clickTooltip and 1 or DIMMED_ALPHA)
  end
  local clickTooltip = AddCheckRow(behaviour, 2, "Show click tooltip when hovering a bar", function(checked)
    HealWallDB.clickTooltip = checked
    DimTooltipPlace()
  end)

  UI.Note(page, behaviour):SetText("Moving, scaling, raid layouts and the debuff look wait until combat ends.")

  return function()
    raidSide.ShowChosen(HealWallDB.raidSide)
    smallRaids.ShowChosen(HealWallDB.smallRaidLayout)
    bigRaids.ShowChosen(HealWallDB.bigRaidLayout)
    debuffLook.ShowChosen(HealWallDB.curableDebuffLook)
    scale:SetValue(HealWallDB.scale)
    lock:SetChecked(HealWallDB.locked)
    clickTooltip:SetChecked(HealWallDB.clickTooltip)
    tooltipPlace.ShowChosen(HealWallDB.clickTooltipPlace)
    DimTooltipPlace()
  end
end

local BUFF_COLUMN_WIDTH, BUFF_COLUMN_GAP, BUFF_ROW_HEIGHT = 250, 12, 24

-- A buff's checkbox, a column wide, with who it's for on the right
local function CreateBuffCheck(card, buff, who, setChecked)
  local icon = C_Spell.GetSpellTexture(buff.ranks[1])
  local check = UI.Check(card, string.format("|T%s:16|t %s", icon, buff.name), BUFF_COLUMN_WIDTH, function(checked)
    setChecked(buff, checked)
  end)
  local whoText = UI.Text(check, 11, C.faint)
  whoText:SetPoint("RIGHT")
  whoText:SetText(who)
  return check
end

-- Shows the checkboxes for these buffs in two columns, below rows above as tall as
-- rowsHeight, ticked as isChecked says, and fits the card to them
local function ShowBuffChecks(card, checks, buffs, isChecked, rowsHeight)
  local top = UI.CARD_CONTENT_TOP - rowsHeight
  for _, check in pairs(checks) do check:Hide() end
  for index, buff in ipairs(buffs) do
    local check = checks[buff]
    local column, row = (index - 1) % 2, math.floor((index - 1) / 2)
    check:SetPoint("TOPLEFT", card, "TOPLEFT", UI.CARD_PADDING + column * (BUFF_COLUMN_WIDTH + BUFF_COLUMN_GAP),
      top - row * BUFF_ROW_HEIGHT)
    check:SetChecked(isChecked(buff))
    check:Show()
  end
  card:SetHeight(-top + math.ceil(#buffs / 2) * BUFF_ROW_HEIGHT + 6)
end

local PRAYER_WHEN_TEXT = { never = "Never", two = "2+ need it", three = "3+", always = "Always" }

local function HasPrayers(buffs)
  for _, buff in ipairs(buffs) do
    if buff.prayerRanks then return true end
  end
  return false
end

-- When to cast a Prayer instead of single buffs, with the candles it takes, as card's top
-- two rows. Returns their height and a function that shows the saved choice, or nothing
-- for a class without Prayers.
local function AddPrayerRows(card, buffs)
  if not HasPrayers(buffs) then return end
  local options = {}
  for index, when in ipairs(ns.PRAYER_WHEN) do options[index] = { when, PRAYER_WHEN_TEXT[when] } end
  local prayerWhen = UI.Segmented(card, options, 74, ns.SetPrayerWhen)
  AddRow(card, 1, "Use a Prayer when", prayerWhen)
  local candles = UI.Text(card, 11, C.faint)
  candles:SetPoint("LEFT", card, "TOPLEFT", UI.CARD_PADDING, RowY(2))

  return 2 * ROW_HEIGHT, function()
    prayerWhen.ShowChosen(ns.PrayerWhen())
    local used = ns.PrayerCandles()
    local first, second = used[1], used[2]
    if second then
      candles:SetFormattedText("Prayers use %s and %s Candles. You have %d and %d.", first.kind, second.kind,
        C_Item.GetItemCount(first.itemID), C_Item.GetItemCount(second.itemID))
    else
      candles:SetFormattedText("Prayers use a %s. You have %d.", first.name, C_Item.GetItemCount(first.itemID))
    end
  end
end

-- The Buffs page: the button's size, shared by every character, then out of combat when to
-- cast Prayers and a checkbox for each buff the character knows, and again for each battle
-- buff, kept up in combat too
local function CreateBuffsPage(page, buffs)
  local button = UI.Card(page, "Button", false)
  UI.Stack(button)
  button:SetHeight(CardHeight(1))
  local size = UI.Segmented(button, { { "large", "Large" }, { "small", "Small" } }, 60, ns.SetBuffButtonSize)
  AddRow(button, 1, "Buff button size", size, "Small is an icon only")

  local outOfCombat = UI.Card(page, "Out of combat", true)
  UI.Stack(outOfCombat, button)
  local prayerRowsHeight, showPrayerRows = AddPrayerRows(outOfCombat, buffs)
  prayerRowsHeight = prayerRowsHeight or 0
  local inCombat = UI.Card(page, "In combat too", true)   -- hidden while the character knows no battle buff
  UI.Stack(inCombat, outOfCombat)

  local checks, battleChecks = {}, {}
  for _, buff in ipairs(buffs) do checks[buff] = CreateBuffCheck(outOfCombat, buff, buff.who, ns.SetBuffWatched) end
  for _, buff in ipairs(ns.BattleBuffs(buffs)) do
    battleChecks[buff] = CreateBuffCheck(inCombat, buff, "Buffs on you", ns.SetBattleBuffChosen)
  end

  local noteText = "Untick a buff to stop watching it. To use a key or the mouse wheel for the button, set "
    .. "\"Cast next missing buff\" in Options > Keybindings."
  local battleNoteText = " In combat the button and its key cast the buff ticked under In combat too."
  local note = UI.Note(page, inCombat)

  return function()
    size.ShowChosen(HealWallDB.buffButtonSize)
    if showPrayerRows then showPrayerRows() end
    local known = ns.KnownBuffs()
    ShowBuffChecks(outOfCombat, checks, known, ns.IsBuffWatched, prayerRowsHeight)
    local battleBuffs = ns.BattleBuffs(known)
    local hasBattleBuffs = #battleBuffs > 0
    inCombat:SetShown(hasBattleBuffs)
    if hasBattleBuffs then ShowBuffChecks(inCombat, battleChecks, battleBuffs, ns.IsBattleBuffChosen, 0) end
    UI.PlaceNote(note, hasBattleBuffs and inCombat or outOfCombat)
    note:SetText(noteText .. (hasBattleBuffs and battleNoteText or ""))
  end
end

-- The Remind me table's columns: where the pull-down and the cost's dots start, and the
-- centre of each context's
local PICK_X, PICK_WIDTH = 102, 206
local COST_X = 320
local CONTEXT_X = { solo = 395, group = 448, raid = 501 }
local CONSUMABLE_ROW_HEIGHT, CONSUMABLE_TOP = 26, -50
local SPEC_WIDTH = 120   -- fits "Discipline · in use"
local NONE = "none"      -- the pull-down's value for None, saved as no item
-- A consumable's cost, "$" to "$$$", as that many dots, the pricier the more golden
local COST_COLORS = { { 0.78, 0.78, 0.81 }, { 0.91, 0.76, 0.35 }, { 0.94, 0.82, 0.38 } }

-- How many of a potion a row wants, such as "5 / 10" for 5 and 10 in raids
local function WantedText(wanted)
  if wanted.raid == wanted.group then return tostring(wanted.group) end
  return wanted.group .. " / " .. wanted.raid
end

-- A row's pull-down choices: None, then its type's items with their costs
local function PickEntries(rowType)
  local entries = { { value = NONE, text = "None" } }
  for _, consumable in ipairs(rowType.choices) do
    local text = consumable.name
    if consumable.wanted then text = text .. " · " .. WantedText(consumable.wanted) end
    entries[#entries + 1] = {
      value = consumable.name, text = text, icon = C_Item.GetItemIconByID(ns.PictureItem(consumable)),
      dots = #consumable.cost, dotColor = COST_COLORS[#consumable.cost],
    }
  end
  return entries
end

-- Shows a cost as that many dots, none for None
local function ShowCostDots(dots, cost)
  for index, dot in ipairs(dots) do
    dot:SetShown(cost ~= nil and index <= #cost)
    if cost then dot:SetVertexColor(unpack(COST_COLORS[#cost])) end
  end
end

-- A row of the Remind me table: a line above it, its type, the pull-down of its items, the
-- pick's cost and a checkbox for each context. Group() is the spec group the page edits,
-- and Rows() its rows. Returns its Refresh.
local function AddConsumableRow(card, index, rowType, Rows, Group)
  local top = CONSUMABLE_TOP - (index - 1) * CONSUMABLE_ROW_HEIGHT
  local y = top - CONSUMABLE_ROW_HEIGHT / 2
  local line = UI.Fill(card, "ARTWORK", C.line)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", UI.CARD_PADDING, top)
  line:SetPoint("TOPRIGHT", -UI.CARD_PADDING, top)
  local label = UI.Text(card, 12, C.dim)
  label:SetPoint("LEFT", card, "TOPLEFT", UI.CARD_PADDING, y)
  label:SetText(rowType.name)

  local dots = {}
  for dot = 1, 3 do
    dots[dot] = UI.Dot(card, 7, COST_COLORS[1])
    dots[dot]:SetPoint("LEFT", card, "TOPLEFT", COST_X + (dot - 1) * 10, y)
  end
  local boxes = {}
  local function ShowCostAndTicks()
    local row = Rows()[index]
    local consumable = ns.CONSUMABLES[row.item]
    ShowCostDots(dots, consumable and consumable.cost)
    for where, box in pairs(boxes) do box:SetChecked(row.contexts[where]) end
  end

  local entries = PickEntries(rowType)
  local pick
  pick = UI.Dropdown(card, PICK_WIDTH, function() return entries, Rows()[index].item or NONE end,
    function(name)
      ns.SetConsumablePick(Group(), index, name ~= NONE and name or nil)
      pick.Refresh()
      ShowCostAndTicks()
    end)
  pick:SetPoint("LEFT", card, "TOPLEFT", PICK_X, y)

  for _, where in ipairs(ns.CONTEXTS) do
    local box = UI.Check(card, "", 14, function(checked) ns.SetConsumableWanted(Group(), index, where, checked) end)
    box:SetPoint("CENTER", card, "TOPLEFT", CONTEXT_X[where], y)
    boxes[where] = box
  end

  return function()
    pick.Refresh()
    ShowCostAndTicks()
  end
end

-- A Spec card at the top of a page whose lists are per spec group, labelled as label, with
-- a switch for which group's list the page edits, marking the one in use. It edits that
-- one's until switched, and again when the spec in use changes. Switching calls
-- onSwitch(). Returns Editing(), the group edited, and Refresh(card), which shows the
-- specs and stacks card, the page's next card, under it. A character with one spec has no
-- list to switch to, so the card hides; Refresh then returns nil, else the edited spec's
-- name.
local function AddSpecCard(page, label, onSwitch)
  local editing, activeShown   -- the spec group edited, and the one in use when last shown
  local spec = UI.Card(page, "Spec", true)
  UI.Stack(spec)
  spec:SetHeight(CardHeight(1))
  local specs = UI.Segmented(spec, { { 1, "" }, { 2, "" } }, SPEC_WIDTH, function(group)
    editing = group
    onSwitch()
  end)
  AddRow(spec, 1, label, specs, "each spec keeps its own")

  local function Editing() return editing end
  local function Refresh(card)
    local active = ns.ActiveSpecGroup()
    local hasTwoSpecs = GetNumSpecGroups() > 1
    if active ~= activeShown or not hasTwoSpecs then
      -- An open menu was for the list edited until now
      if editing ~= active then UI.CloseDropdown() end
      editing, activeShown = active, active
    end
    spec:SetShown(hasTwoSpecs)
    UI.Stack(card, hasTwoSpecs and spec or nil)

    local names = ns.SpecGroupNames()
    for group = 1, 2 do specs.SetLabel(group, names[group] .. (group == active and " · in use" or "")) end
    specs.ShowChosen(editing)
    return hasTwoSpecs and names[editing] or nil
  end
  return Editing, Refresh
end

-- Says on a card's chip that it holds this character's settings, for this spec if named
local function ShowCharacterChip(card, specName)
  card.chipText:SetText("Only " .. UnitName("player") .. (specName and (" · " .. specName) or ""))
end

-- The Consumables page: which spec's list it edits, then for each type of consumable the
-- one to be reminded of, and where: alone, in a party and in a raid. Each spec group keeps
-- its own list; the reminders follow the spec in use.
local function CreateConsumablesPage(page)
  local Refresh
  local Editing, RefreshSpecs = AddSpecCard(page, "Consumables for", function() Refresh() end)

  local card = UI.Card(page, "Remind me", true)
  UI.Heading(card, "Type"):SetPoint("TOPLEFT", UI.CARD_PADDING, UI.CARD_CONTENT_TOP)
  UI.Heading(card, "Use"):SetPoint("TOPLEFT", PICK_X, UI.CARD_CONTENT_TOP)
  UI.Heading(card, "Cost"):SetPoint("TOPLEFT", COST_X, UI.CARD_CONTENT_TOP)
  for where, x in pairs(CONTEXT_X) do
    UI.Heading(card, where):SetPoint("TOP", card, "TOPLEFT", x, UI.CARD_CONTENT_TOP)
  end

  local function Rows() return ns.ConsumableRowsFor(Editing()) end
  local rowRefreshes = {}
  for index, rowType in ipairs(ns.CONSUMABLE_ROWS) do
    rowRefreshes[index] = AddConsumableRow(card, index, rowType, Rows, Editing)
  end
  card:SetHeight(-CONSUMABLE_TOP + #ns.CONSUMABLE_ROWS * CONSUMABLE_ROW_HEIGHT + 6)

  UI.Note(page, card):SetText("Solo is when you are alone, Group in a party, Raid in a raid. Untick a box to stop "
    .. "the reminder there. Set a row to None to drop it. An elixir picked twice reminds you once.")

  function Refresh()
    ShowCharacterChip(card, RefreshSpecs(card))
    for _, RefreshRow in ipairs(rowRefreshes) do RefreshRow() end
  end
  return Refresh
end

-- The When a spell is ready table's columns: where each pull-down starts, the centre of the
-- In combat only box, and where the remove cross is
local SOUND_X, SPELL_WIDTH, SOUND_WIDTH = 236, 206, 120
local COMBAT_ONLY_X, REMOVE_X = 420, 490
local ALERT_ROW_HEIGHT, ALERT_TOP = 28, -50
-- As many rows as keep the Show card and its note inside the page, under the Spec card
local MAX_ALERT_ROWS = 7

-- A spell's pull-down choices: the spells I know with a cooldown, the row's own even if I
-- no longer know it, and none another row watches
local function AlertSpellEntries(rows, index)
  local own = rows[index].spell
  local taken = {}
  for other, row in ipairs(rows) do
    if other ~= index then taken[row.spell] = true end
  end
  local entries, isOwnListed = {}, false
  for _, spell in ipairs(ns.KnownAlertSpellsNow()) do
    if not taken[spell.name] then
      entries[#entries + 1] = { value = spell.name, text = spell.name, icon = C_Spell.GetSpellTexture(spell.ranks[1]) }
      isOwnListed = isOwnListed or spell.name == own
    end
  end
  if not isOwnListed then
    local spell = ns.ALERT_SPELL_NAMED[own]
    table.insert(entries, 1, { value = own, text = own, icon = C_Spell.GetSpellTexture(spell.ranks[1]) })
  end
  return entries, own
end

local SOUND_ENTRIES = { { value = NONE, text = "None" } }
for _, sound in ipairs(ns.ALERT_SOUNDS) do
  SOUND_ENTRIES[#SOUND_ENTRIES + 1] = { value = sound.key, text = sound.name }
end

-- A row of the When a spell is ready table, for the index'th row of Rows(), the list of the
-- spec group Group() the page edits: a line above it, its spell's and sound's pull-downs,
-- the In combat only box and a cross that removes it. Changed() shows the list again.
-- Returns its Show(shown).
local function AddAlertRow(card, index, Rows, Group, Changed)
  local top = ALERT_TOP - (index - 1) * ALERT_ROW_HEIGHT
  local y = top - ALERT_ROW_HEIGHT / 2
  local line = UI.Fill(card, "ARTWORK", C.line)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", UI.CARD_PADDING, top)
  line:SetPoint("TOPRIGHT", -UI.CARD_PADDING, top)

  local spell = UI.Dropdown(card, SPELL_WIDTH, function() return AlertSpellEntries(Rows(), index) end, function(name)
    ns.SetAlert(Group(), index, "spell", name)
    Changed()
  end)
  spell:SetPoint("LEFT", card, "TOPLEFT", UI.CARD_PADDING, y)
  local sound = UI.Dropdown(card, SOUND_WIDTH, function() return SOUND_ENTRIES, Rows()[index].sound or NONE end,
    function(key)
      ns.SetAlert(Group(), index, "sound", key ~= NONE and key or nil)
      Changed()
    end)
  sound:SetPoint("LEFT", card, "TOPLEFT", SOUND_X, y)
  local combatOnly = UI.Check(card, "", 14, function(checked) ns.SetAlert(Group(), index, "combatOnly", checked) end)
  combatOnly:SetPoint("CENTER", card, "TOPLEFT", COMBAT_ONLY_X, y)
  local remove = UI.Button(card, "x", 14, function()
    ns.RemoveAlert(Group(), index)
    Changed()
  end)
  remove:SetPoint("LEFT", card, "TOPLEFT", REMOVE_X, y)

  local parts = { line, spell, sound, combatOnly, remove }
  return function(shown)
    for _, part in ipairs(parts) do part:SetShown(shown) end
    if not shown then return end
    spell.Refresh()
    sound.Refresh()
    combatOnly:SetChecked(Rows()[index].combatOnly)
  end
end

-- The Alerts page: which spec's list it edits, then the spells to be told of as they come
-- off cooldown, each with a sound and whether only in combat, and a test alert. Each spec
-- group keeps its own list; the alerts follow the spec in use.
local function CreateAlertsPage(page)
  local Refresh
  local Editing, RefreshSpecs = AddSpecCard(page, "Alerts for", function() Refresh() end)

  local card = UI.Card(page, "When a spell is ready", true)
  UI.Heading(card, "Spell"):SetPoint("TOPLEFT", UI.CARD_PADDING, UI.CARD_CONTENT_TOP)
  UI.Heading(card, "Sound"):SetPoint("TOPLEFT", SOUND_X, UI.CARD_CONTENT_TOP)
  UI.Heading(card, "In combat only"):SetPoint("TOP", card, "TOPLEFT", COMBAT_ONLY_X, UI.CARD_CONTENT_TOP)

  local function Rows() return ns.AlertRowsFor(Editing()) end
  local function Changed() Refresh() end
  local add = UI.RaisedButton(card, "+ Add a spell", 100, function()
    ns.AddAlert(Editing())
    Refresh()
  end)
  local addHint = UI.Text(card, 11, C.faint)
  addHint:SetPoint("LEFT", add, "RIGHT", 10, 0)
  local rowShows = {}   -- made as the list first grows to them

  local show = UI.Card(page, "Show", false)
  UI.Stack(show, card)
  show:SetHeight(CardHeight(1))
  local test = UI.RaisedButton(show, "Show a test alert", 130, function() ns.ShowTestAlert(Editing()) end)
  AddRow(show, 1, "Test", test, "in the middle of the screen")
  UI.Note(page, show):SetText("An alert shows for 2 seconds as a spell you cast comes off cooldown, and once only: "
    .. "cast it again for the next. In combat the game hides cooldowns, so HealWall counts from your cast, and a "
    .. "cooldown reset early still alerts at the usual time.")

  function Refresh()
    ShowCharacterChip(card, RefreshSpecs(card))
    local rows = Rows()
    for index = #rowShows + 1, #rows do rowShows[index] = AddAlertRow(card, index, Rows, Editing, Changed) end
    for index, ShowRow in ipairs(rowShows) do ShowRow(index <= #rows) end

    local addY = ALERT_TOP - #rows * ALERT_ROW_HEIGHT - ALERT_ROW_HEIGHT / 2
    add:SetPoint("LEFT", card, "TOPLEFT", UI.CARD_PADDING, addY)
    local isFull = #rows >= MAX_ALERT_ROWS
    local canAdd = not isFull and ns.NextAlertSpell(rows, ns.KnownAlertSpellsNow()) ~= nil
    add:SetShown(canAdd)
    if isFull then
      addHint:SetFormattedText("Up to %d spells", MAX_ALERT_ROWS)
    else
      addHint:SetText(canAdd and "Lists your spells that have a cooldown"
        or "Every spell you know with a cooldown is here")
    end
    card:SetHeight(-ALERT_TOP + (#rows + 1) * ALERT_ROW_HEIGHT + 6)
  end
  return Refresh
end

-- Esc > Options > AddOns > HealWall: a pointer to the window, and a button that opens it
local function CreateOptionsPage()
  local panel = CreateFrame("Frame")
  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("HealWall")

  local text = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
  text:SetWidth(600)
  text:SetJustifyH("LEFT")
  text:SetText("HealWall's settings live in their own window. Open it from the HW minimap button, type /healwall, "
    .. "or click below.")

  local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  open:SetSize(200, 24)
  open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -16)
  open:SetText("Open HealWall settings")
  open:SetScript("OnClick", function()
    HideUIPanel(SettingsPanel)
    ns.ShowSettings()
  end)

  Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, "HealWall"))
end

function ns.CreateSettings()
  local pages = {
    { name = "Frame", color = { 0.227, 0.373, 0.541 }, Create = CreateFramePage },
    { name = "Clicks", color = { 0.541, 0.416, 0.165 }, Create = ns.CreateClicksPage },
  }
  local buffs = ns.ClassBuffs()
  if buffs then
    pages[#pages + 1] = {
      name = "Buffs", color = { 0.416, 0.290, 0.604 }, Create = function(page) return CreateBuffsPage(page, buffs) end,
    }
  end
  pages[#pages + 1] = { name = "Consumables", color = { 0.604, 0.290, 0.227 }, Create = CreateConsumablesPage }
  -- Every spell an alert can watch is a priest's
  if select(2, UnitClass("player")) == "PRIEST" then
    pages[#pages + 1] = { name = "Alerts", color = { 0.722, 0.525, 0.165 }, Create = CreateAlertsPage }
  end
  ns.CreateSettingsWindow(pages)
  CreateOptionsPage()
end
