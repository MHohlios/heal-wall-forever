-- HealWall: the settings window's pages, and the short page under Esc > Options > AddOns >
-- HealWall that opens it. The pages are Frame, Clicks (BindingsScreen.lua), Buffs for a
-- class with buffs to keep up, and Consumables. Each card says whose settings it changes:
-- the frame's and the buff button's size are shared by every character; the rest are only
-- this character's.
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
  layout:SetHeight(CardHeight(4))
  local raidSide = UI.Segmented(layout, { { "left", "Left" }, { "right", "Right" } }, 60, ns.SetRaidSide)
  AddRow(layout, 1, "Other raid groups go", raidSide)
  local allSmall = { "small", "All small" }
  local smallRaids = UI.Segmented(layout, { { "mine", "My group big" }, { "both", "Both big" }, allSmall },
    RAID_LAYOUT_WIDTH, function(choice) ns.SetRaidLayout("smallRaidLayout", choice) end)
  AddRow(layout, 2, "Raids of 10 or fewer", smallRaids)
  local bigRaids = UI.Segmented(layout, { { "mine", "My group big" }, { "all", "All big" }, allSmall },
    RAID_LAYOUT_WIDTH, function(choice) ns.SetRaidLayout("bigRaidLayout", choice) end)
  AddRow(layout, 3, "Bigger raids", bigRaids)

  local scale = UI.Slider(layout, 170)
  AddRow(layout, 4, "Scale", scale)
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

  UI.Note(page, behaviour):SetText("Moving, scaling and raid layouts wait until combat ends.")

  return function()
    raidSide.ShowChosen(HealWallDB.raidSide)
    smallRaids.ShowChosen(HealWallDB.smallRaidLayout)
    bigRaids.ShowChosen(HealWallDB.bigRaidLayout)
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

-- Shows the checkboxes for these buffs in two columns, ticked as isChecked says, and fits
-- the card to them
local function ShowBuffChecks(card, checks, buffs, isChecked)
  for _, check in pairs(checks) do check:Hide() end
  for index, buff in ipairs(buffs) do
    local check = checks[buff]
    local column, row = (index - 1) % 2, math.floor((index - 1) / 2)
    check:SetPoint("TOPLEFT", card, "TOPLEFT", UI.CARD_PADDING + column * (BUFF_COLUMN_WIDTH + BUFF_COLUMN_GAP),
      UI.CARD_CONTENT_TOP - row * BUFF_ROW_HEIGHT)
    check:SetChecked(isChecked(buff))
    check:Show()
  end
  card:SetHeight(-UI.CARD_CONTENT_TOP + math.ceil(#buffs / 2) * BUFF_ROW_HEIGHT + 6)
end

local PRAYER_WHEN_TEXT = { never = "Never", three = "3+ need it", four = "4+", everyone = "Everyone" }

local function HasPrayers(buffs)
  for _, buff in ipairs(buffs) do
    if buff.prayerRanks then return true end
  end
  return false
end

-- When to cast a Prayer instead of single buffs, with the candles it takes. Returns the card
-- and a function that shows its saved choice, or nothing for a class without Prayers.
local function CreateGroupBuffsCard(page, above, buffs)
  if not HasPrayers(buffs) then return end
  local card = UI.Card(page, "Group buffs", true)
  UI.Stack(card, above)
  card:SetHeight(CardHeight(2))
  local options = {}
  for index, when in ipairs(ns.PRAYER_WHEN) do options[index] = { when, PRAYER_WHEN_TEXT[when] } end
  local prayerWhen = UI.Segmented(card, options, 74, ns.SetPrayerWhen)
  AddRow(card, 1, "Use a Prayer when", prayerWhen)
  local candles = UI.Text(card, 11, C.faint)
  candles:SetPoint("LEFT", card, "TOPLEFT", UI.CARD_PADDING, RowY(2))

  return card, function()
    prayerWhen.ShowChosen(HealWallCharDB.prayerWhen)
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

local GROUP_TOGGLE_WIDTH, ALL_TOGGLE_WIDTH, TOGGLE_HEIGHT, TOGGLE_GAP = 26, 36, 20, 3

-- A bordered button lit in the accent while on
local function NewToggle(parent, text, width, onClick)
  local toggle = CreateFrame("Button", nil, parent)
  toggle:SetSize(width, TOGGLE_HEIGHT)
  UI.Fill(toggle, "BACKGROUND", C.bg):SetAllPoints()
  toggle.lit = UI.Fill(toggle, "ARTWORK", C.accent)
  toggle.lit:SetAllPoints()
  UI.Border(toggle, C.border)
  toggle.label = UI.Text(toggle, 11, C.dim)
  toggle:SetFontString(toggle.label)
  toggle.label:SetPoint("CENTER")
  toggle:SetText(text)
  toggle:SetScript("OnClick", onClick)
  function toggle.ShowOn(isOn)
    toggle.lit:SetShown(isOn)
    toggle.label:SetTextColor(unpack(isOn and C.onAccent or C.dim))
  end
  return toggle
end

-- Which raid groups this character buffs: a toggle for each group and one for All. My own
-- group is always on and can't be clicked. Returns the card and a function that shows the
-- saved choice.
local function CreateRaidGroupsCard(page, above)
  local card = UI.Card(page, "My raid groups", true)
  UI.Stack(card, above)
  card:SetHeight(CardHeight(2))
  local row = CreateFrame("Frame", nil, card)
  row:SetSize(ns.PARTY_GROUPS * (GROUP_TOGGLE_WIDTH + TOGGLE_GAP) + ALL_TOGGLE_WIDTH, TOGGLE_HEIGHT)
  AddRow(card, 1, "I buff", row)
  local show
  local toggles = {}
  for group = 1, ns.PARTY_GROUPS do
    toggles[group] = NewToggle(row, tostring(group), GROUP_TOGGLE_WIDTH, function()
      ns.SetRaidGroups(ns.ToggledRaidGroups(HealWallCharDB.raidGroups, group, ns.PARTY_GROUPS))
      show()
    end)
    toggles[group]:SetPoint("LEFT", (group - 1) * (GROUP_TOGGLE_WIDTH + TOGGLE_GAP), 0)
  end
  local all = NewToggle(row, "All", ALL_TOGGLE_WIDTH, function()
    ns.SetRaidGroups(nil)
    show()
  end)
  all:SetPoint("LEFT", ns.PARTY_GROUPS * (GROUP_TOGGLE_WIDTH + TOGGLE_GAP), 0)
  local hint = UI.Text(card, 11, C.faint)
  hint:SetPoint("LEFT", card, "TOPLEFT", UI.CARD_PADDING, RowY(2))
  hint:SetText("Your own group is always included. Click a number to add or remove a group.")

  function show()
    local chosen, myGroup = HealWallCharDB.raidGroups, ns.MyRaidGroup()
    for group, toggle in ipairs(toggles) do
      toggle.ShowOn(ns.IsRaidGroupChosen(chosen, group, myGroup))
      toggle:EnableMouse(group ~= myGroup)
    end
    all.ShowOn(chosen == nil)
  end
  return card, show
end

-- The Buffs page: the button's size, shared by every character, when to cast Prayers, the
-- raid groups to buff, then a checkbox for each buff the character knows, and again for
-- each battle buff, kept up in combat too
local function CreateBuffsPage(page, buffs)
  local button = UI.Card(page, "Button", false)
  UI.Stack(button)
  button:SetHeight(CardHeight(1))
  local size = UI.Segmented(button, { { "large", "Large" }, { "small", "Small" } }, 60, ns.SetBuffButtonSize)
  AddRow(button, 1, "Buff button size", size, "Small is an icon only")

  local groupBuffs, showGroupBuffs = CreateGroupBuffsCard(page, button, buffs)
  local raidGroups, showRaidGroups = CreateRaidGroupsCard(page, groupBuffs or button)
  local outOfCombat = UI.Card(page, "Out of combat", true)
  UI.Stack(outOfCombat, raidGroups)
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
    if showGroupBuffs then showGroupBuffs() end
    showRaidGroups()
    local known = ns.KnownBuffs()
    ShowBuffChecks(outOfCombat, checks, known, ns.IsBuffWatched)
    local battleBuffs = ns.BattleBuffs(known)
    local hasBattleBuffs = #battleBuffs > 0
    inCombat:SetShown(hasBattleBuffs)
    if hasBattleBuffs then ShowBuffChecks(inCombat, battleChecks, battleBuffs, ns.IsBattleBuffChosen) end
    UI.PlaceNote(note, hasBattleBuffs and inCombat or outOfCombat)
    note:SetText(noteText .. (hasBattleBuffs and battleNoteText or ""))
  end
end

-- The Remind me table's columns: where the cost's dots start, and the centre of each context's
local COST_X = 320
local CONTEXT_X = { solo = 395, group = 448, raid = 501 }
local CONSUMABLE_ROW_HEIGHT, CONSUMABLE_TOP = 26, -50
-- A consumable's cost, "$" to "$$$", as that many dots, the pricier the more golden
local COST_COLORS = { { 0.78, 0.78, 0.81 }, { 0.91, 0.76, 0.35 }, { 0.94, 0.82, 0.38 } }

local function AddCostDots(card, cost, y)
  for index = 1, #cost do
    local dot = UI.Dot(card, 7, COST_COLORS[#cost])
    dot:SetPoint("LEFT", card, "TOPLEFT", COST_X + (index - 1) * 10, y)
  end
end

-- A consumable's row: a line above it, its icon, name, note and cost, and a checkbox for
-- each context, added to boxes
local function AddConsumable(card, index, consumable, boxes)
  local top = CONSUMABLE_TOP - (index - 1) * CONSUMABLE_ROW_HEIGHT
  local y = top - CONSUMABLE_ROW_HEIGHT / 2
  local line = UI.Fill(card, "ARTWORK", C.line)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", UI.CARD_PADDING, top)
  line:SetPoint("TOPRIGHT", -UI.CARD_PADDING, top)

  local icon = card:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(C_Item.GetItemIconByID(ns.PictureItem(consumable)))
  icon:SetSize(18, 18)
  icon:SetPoint("LEFT", card, "TOPLEFT", UI.CARD_PADDING, y)
  local name = UI.Text(card, 12)
  name:SetPoint("LEFT", icon, "RIGHT", 6, 0)
  name:SetText(consumable.name)
  local note = UI.Text(card, 11, C.faint)
  note:SetPoint("LEFT", name, "RIGHT", 6, 0)
  note:SetText(consumable.note or "")
  AddCostDots(card, consumable.cost, y)

  for _, where in ipairs(ns.CONTEXTS) do
    local box = UI.Check(card, "", 14, function(checked) ns.SetConsumableWanted(consumable, where, checked) end)
    box:SetPoint("CENTER", card, "TOPLEFT", CONTEXT_X[where], y)
    boxes[#boxes + 1] = { check = box, consumable = consumable, where = where }
  end
end

-- The Consumables page: which consumables to be reminded of alone, in a party and in a raid
local function CreateConsumablesPage(page)
  local card = UI.Card(page, "Remind me", true)
  UI.Stack(card)
  UI.Heading(card, "Consumable"):SetPoint("TOPLEFT", UI.CARD_PADDING, UI.CARD_CONTENT_TOP)
  UI.Heading(card, "Cost"):SetPoint("TOPLEFT", COST_X, UI.CARD_CONTENT_TOP)
  for where, x in pairs(CONTEXT_X) do
    UI.Heading(card, where):SetPoint("TOP", card, "TOPLEFT", x, UI.CARD_CONTENT_TOP)
  end

  local boxes, count = {}, 0
  for _, list in ipairs({ ns.BUFF_CONSUMABLES, ns.CARRIED_CONSUMABLES }) do
    for _, consumable in ipairs(list) do
      count = count + 1
      AddConsumable(card, count, consumable, boxes)
    end
  end
  card:SetHeight(-CONSUMABLE_TOP + count * CONSUMABLE_ROW_HEIGHT + 6)

  UI.Note(page, card):SetText("Solo is when you are alone, Group in a party, Raid in a raid. Untick a box to stop "
    .. "the reminder there. Defaults keep the pricey ones to raids.")

  return function()
    for _, box in ipairs(boxes) do
      box.check:SetChecked(ns.IsConsumableWanted(box.consumable, box.where, HealWallCharDB.consumables))
    end
  end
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
  ns.CreateSettingsWindow(pages)
  CreateOptionsPage()
end
