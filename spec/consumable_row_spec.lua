-- The consumables row above the display, around the game's combat and secrecy rules
local addon = require("spec.helpers.addon")

describe("the consumables row", function()
  local fire
  local NIGHTFIN_SOUP, WELL_FED = 13931, 1249520
  local MANA_POTION, MANA_OIL, MANA_OIL_ENCHANT = 13444, 20748, 2629
  local INTELLECT_ELIXIR = 9179

  local function NextFrame()
    for _, frame in ipairs(addon.frames) do
      if frame.scripts.OnUpdate and frame:IsShown() then frame.scripts.OnUpdate(frame) end
    end
  end

  local function Wait(seconds)
    addon.now = addon.now + seconds
    for timer in pairs(addon.timers) do
      if timer.due <= addon.now then
        addon.timers[timer] = nil
        timer.callback()
      end
    end
    NextFrame()
  end

  -- Logs in with this character's saved settings, and lets the first check run
  local function LogIn(charDB)
    local _
    _, fire = addon.Load()
    addon.class = "MAGE"
    _G.HealWallCharDB = charDB
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")
    NextFrame()
  end

  local function Slots()
    local slots = {}
    for _, frame in ipairs(addon.frames) do
      if rawget(frame, "template") == "SecureActionButtonTemplate" and frame.parent.parent == _G.HealWallFrame
        and frame ~= _G.HealWallNextBuff then
        slots[#slots + 1] = frame
      end
    end
    return slots
  end

  local COLORS = { [0.23] = "red", [0.62] = "orange", [0.33] = "grey" }

  -- Each shown icon: its picture, color, any badge, and what a click does
  local function Row()
    local row = {}
    for _, slot in ipairs(Slots()) do
      if slot:IsShown() then
        local text = slot.Icon.texture .. " " .. COLORS[slot.Border.color[2]]
        if slot.Badge:IsShown() then text = text .. " " .. slot.Badge.text end
        local action = slot:GetAttribute("type")
        if action then
          text = text .. " " .. action .. ":" .. (slot:GetAttribute("item") or slot:GetAttribute("macrotext"))
        end
        row[#row + 1] = text
      end
    end
    return row
  end

  local function Changed(event)
    fire(event or "BAG_UPDATE_DELAYED")
    NextFrame()
  end

  it("reminds me alone of food, red and eaten with a click, grey with none to eat", function()
    LogIn()
    assert.same({ "item20452 grey 0" }, Row())
    addon.bags[NIGHTFIN_SOUP] = 3
    Changed()
    assert.same({ "item13931 red item:item:13931" }, Row())

    addon.auras.player = { [WELL_FED] = addon.now + 900 }
    Changed("UNIT_AURA")
    assert.same({}, Row())
  end)

  it("follows me into a party and a raid, with potions to carry and the oil for my weapon", function()
    LogIn()
    addon.auras.player = { [WELL_FED] = 0 }
    addon.bags = { [MANA_POTION] = 3, [MANA_OIL] = 1 }
    addon.inParty = true
    Changed("GROUP_ROSTER_UPDATE")
    assert.same({ "item13444 orange 3/5" }, Row())

    addon.raidGroup = 1
    Changed("GROUP_ROSTER_UPDATE")
    assert.same({
      "item21151 grey 0", "item9179 grey 0", "item250341 grey 0", "item20748 red macro:/use item:20748\n/use 16",
      "item13444 orange 3/10",
    }, Row())

    addon.mainHandEnchant = { MANA_OIL_ENCHANT, 1800 * 1000 }
    Changed("UNIT_INVENTORY_CHANGED")
    assert.same({ "item21151 grey 0", "item9179 grey 0", "item250341 grey 0", "item13444 orange 3/10" }, Row())
  end)

  it("names the item, where it's missing and how many I carry when hovered", function()
    LogIn()
    addon.raidGroup = 1
    addon.bags = { [NIGHTFIN_SOUP] = 4, [MANA_POTION] = 3 }
    Changed("GROUP_ROSTER_UPDATE")
    local slots = Slots()
    slots[1].scripts.OnEnter(slots[1])
    assert.same({ "Any buff food", "Missing in raids", "Click to use one (4 in bags)" }, _G.GameTooltip.lines)
    slots[2].scripts.OnEnter(slots[2])
    assert.same({ "Rumsey Rum Black Label", "Missing in raids", "None in your bags" }, _G.GameTooltip.lines)
    slots[6].scripts.OnEnter(slots[6])
    assert.same({ "Major Mana Potion", "Missing in raids", "You carry 3 of 10" }, _G.GameTooltip.lines)
  end)

  it("checks again as a buff drops under 2 minutes, and not before", function()
    LogIn()
    addon.auras.player = { [WELL_FED] = addon.now + 300 }
    Changed("UNIT_AURA")
    assert.same({}, Row())
    Wait(180)
    assert.same({}, Row())
    Wait(0.1)
    assert.same({ "item20452 grey 0" }, Row())
  end)

  it("hides in combat, changing nothing until combat ends", function()
    LogIn()
    local holder = Slots()[1].parent
    assert.equal("[combat] hide; show", addon.drivers[holder].visibility)

    addon.inCombat, addon.secretAuras = true, true
    fire("PLAYER_REGEN_DISABLED")
    addon.bags[NIGHTFIN_SOUP] = 2
    Changed()   -- an error here means a blocked action or a secret read
    Changed("UNIT_AURA")
    assert.same({ "item20452 grey 0" }, Row())

    addon.inCombat, addon.secretAuras = false, false
    fire("PLAYER_REGEN_ENABLED")
    assert.same({ "item13931 red item:item:13931" }, Row())
  end)

  it("never wakes in combat, checking once combat ends", function()
    LogIn()
    local updater
    for _, frame in ipairs(addon.frames) do
      if frame.events.PLAYER_LEVEL_UP then updater = frame end
    end
    addon.inCombat, addon.secretAuras = true, true
    fire("PLAYER_REGEN_DISABLED")
    addon.bags[NIGHTFIN_SOUP] = 2
    fire("BAG_UPDATE_DELAYED")
    fire("UNIT_AURA", "player")
    assert.is_false(updater:IsShown())

    addon.inCombat, addon.secretAuras = false, false
    fire("PLAYER_REGEN_ENABLED")
    NextFrame()
    assert.same({ "item13931 red item:item:13931" }, Row())
  end)

  it("hides and disarms out of combat too while auras are secret, reading none", function()
    LogIn()
    addon.bags[NIGHTFIN_SOUP] = 2
    addon.secretAuras = true
    Changed("ADDON_RESTRICTION_STATE_CHANGED")
    assert.same({}, Row())
    for _, slot in ipairs(Slots()) do assert.is_nil(slot:GetAttribute("type")) end

    addon.secretAuras = false
    Changed("ADDON_RESTRICTION_STATE_CHANGED")
    assert.same({ "item13931 red item:item:13931" }, Row())
  end)

  it("sits on the display, keeping room for itself on screen for a class without buffs", function()
    LogIn()
    local holder = Slots()[1].parent
    assert.same({ "BOTTOMLEFT", _G.HealWallFrame, "TOPLEFT", 0, 6 }, holder.anchor)
    -- Nine icons 25 apart, one a row, the last's badge hanging 3 past it on a back 1 wider:
    -- 96 beyond my 130-wide column
    assert.equal(226, holder.width)
    assert.same({ 0, 96, 28, 0 }, _G.HealWallFrame.clampInsets)
  end)

  it("fills from my column's right edge leftward on the left side, from its left edge on the right", function()
    LogIn()
    assert.same({ "item20452 grey 0" }, Row())   -- the first slot shows, the rest hide
    local slots = Slots()
    assert.same({ "BOTTOMLEFT", 0, 0 }, slots[1].anchor)
    assert.same({ "BOTTOMLEFT", 25, 0 }, slots[2].anchor)

    _G.HealWall.SetRaidSide("left")
    local holder = slots[1].parent
    assert.same({ "BOTTOMRIGHT", _G.HealWallFrame, "TOPLEFT", 130, 6 }, holder.anchor)
    -- The first slot against the right edge, its badge and the badge's back inside the row,
    -- the next 25 left
    assert.same({ "BOTTOMRIGHT", -4, 0 }, slots[1].anchor)
    assert.same({ "BOTTOMRIGHT", -29, 0 }, slots[2].anchor)
    assert.same({ -96, 0, 28, 0 }, _G.HealWallFrame.clampInsets)

    _G.HealWall.SetRaidSide("right")
    assert.same({ "BOTTOMLEFT", 0, 0 }, slots[1].anchor)
  end)

  -- Whether a mouse click acts, as the game's SecureActionButton_OnClick decides for an
  -- addon's button: on the press with "cast on key down" on, unless the button says otherwise
  local function ClickActs(slot, useKeyDownSetting)
    local useOnKeyDown = slot:GetAttribute("useOnKeyDown")
    if useOnKeyDown == nil then useOnKeyDown = useKeyDownSetting end
    for _, registered in ipairs(slot.clicks) do
      if (registered == "AnyDown") == useOnKeyDown then return true end
    end
    return false
  end

  it("uses a consumable with a click whatever the game's cast on key down setting", function()
    LogIn()
    local slot = Slots()[1]
    assert.is_true(ClickActs(slot, true))
    assert.is_true(ClickActs(slot, false))
  end)

  local function SwitchSpec(group)
    addon.specGroup = group
    fire("ACTIVE_TALENT_GROUP_CHANGED", group, 3 - group)
    NextFrame()
  end

  it("follows the spec in use, once combat ends if it changes in combat", function()
    LogIn()
    local shadow = _G.HealWallCharDB.consumablesBySpec[2]
    shadow[1].contexts.solo = false
    shadow[3].contexts.solo = true
    addon.bags[INTELLECT_ELIXIR] = 2
    SwitchSpec(2)
    assert.same({ "item9179 red item:item:9179" }, Row())

    addon.inCombat, addon.secretAuras = true, true
    fire("PLAYER_REGEN_DISABLED")
    SwitchSpec(1)
    assert.same({ "item9179 red item:item:9179" }, Row())
    addon.inCombat, addon.secretAuras = false, false
    fire("PLAYER_REGEN_ENABLED")
    assert.same({ "item20452 grey 0" }, Row())
  end)

  it("uses Forever's second copy of an item when it's the one I carry", function()
    LogIn()
    local rows = _G.HealWallCharDB.consumablesBySpec[1]
    rows[1].item = nil
    rows[2] = { type = "Alcohol", item = "Rumsey Rum Dark", contexts = { solo = true } }
    addon.bags[287972] = 2
    Changed()
    assert.same({ "item287972 red item:item:287972" }, Row())
  end)

  describe("the Consumables page", function()
    local TYPES = {
      "Food", "Alcohol", "Elixir", "Elixir", "Elixir", "Flask", "Weapon oil", "Mana potion", "Healing potion",
    }

    local function Page() return addon.OpenSettingsPage("Consumables") end

    -- Each row's solo, group and raid boxes, as opening the page shows them
    local function Boxes()
      local boxes = {}
      for count, check in ipairs(addon.FramesOn(Page(), "CheckButton")) do
        local index = math.ceil(count / 3)
        boxes[index] = boxes[index] or {}
        table.insert(boxes[index], check)
      end
      return boxes
    end

    -- Each row as the page shows it: its type, its pick and its ticks, such as
    -- "Flask: None ---"
    local function Rows()
      local rows = {}
      local picks = addon.DropdownsOn(Page())
      for index, boxes in ipairs(Boxes()) do
        local ticks = ""
        for _, box in ipairs(boxes) do ticks = ticks .. (box:GetChecked() and "x" or "-") end
        rows[index] = TYPES[index] .. ": " .. picks[index].label.text .. " " .. ticks
      end
      return rows
    end

    local function Tick(index, context)
      local box = Boxes()[index][({ solo = 1, group = 2, raid = 3 })[context]]
      box:SetChecked(not box:GetChecked())   -- the game flips it before its OnClick
      box.scripts.OnClick(box)
    end

    -- Opens a row's pull-down and picks the choice of that text
    local function Pick(index, text)
      local pick = addon.DropdownsOn(Page())[index]
      pick.scripts.OnClick(pick)
      for _, item in ipairs(_G.HealWallDropdownList.items) do
        if item:IsShown() and item.label.text == text then return item.scripts.OnClick(item) end
      end
      error("no choice " .. text)
    end

    local function Choose(group)
      local switch = addon.FramesOn(Page(), "Button")[group]
      switch.scripts.OnClick(switch)
    end

    local TODAY = {
      "Food: Any buff food xxx", "Alcohol: Rumsey Rum Black Label --x", "Elixir: Elixir of Greater Intellect --x",
      "Elixir: Greater Mageblood Elixir --x", "Elixir: None ---", "Flask: Flask of Distilled Wisdom ---",
      "Weapon oil: Brilliant Mana Oil --x", "Mana potion: Major Mana Potion · 5 / 10 -xx",
      "Healing potion: Major Healing Potion · 3 ---",
    }

    it("starts both specs from today's defaults, even for a character saved before it existed", function()
      LogIn({ version = 1, ignoredBuffs = { ["Inner Fire"] = true } })
      assert.same(TODAY, Rows())
      Choose(2)
      assert.same(TODAY, Rows())
    end)

    it("starts both specs from what I ticked and unticked before rows had pull-downs", function()
      LogIn({
        version = 1, consumables = { ["Well Fed"] = { solo = false }, ["Flask of Distilled Wisdom"] = { raid = true } },
      })
      local rows = Rows()
      assert.equal("Food: Any buff food -xx", rows[1])
      assert.equal("Flask: Flask of Distilled Wisdom --x", rows[6])
      assert.same(_G.HealWallCharDB.consumablesBySpec[1], _G.HealWallCharDB.consumablesBySpec[2])
    end)

    it("offers each row its type's items with their costs, and None", function()
      LogIn()
      local pick = addon.DropdownsOn(Page())[3]
      pick.scripts.OnClick(pick)
      assert.same({
        { "None", false, true }, { "Elixir of Wisdom", false, true }, { "Elixir of Greater Intellect", true, true },
        { "Mageblood Elixir", false, true }, { "Greater Mageblood Elixir", false, true },
        { "Arcane Elixir", false, true }, { "Greater Arcane Elixir", false, true },
        { "Elixir of Shadow Power", false, true }, { "Elixir of Fortitude", false, true },
      }, addon.ListShowing())
      local dots = {}
      for index, item in ipairs(_G.HealWallDropdownList.items) do
        local shown = 0
        for _, dot in ipairs(item.dots) do shown = shown + (dot:IsShown() and 1 or 0) end
        dots[index] = shown
      end
      assert.same({ 0, 1, 2, 1, 2, 2, 3, 2, 1 }, dots)
    end)

    it("saves a pick and ticks for this row and spec, and reminds me at once", function()
      LogIn()
      addon.bags[9264] = 2   -- Elixir of Shadow Power
      Tick(1, "solo")
      Pick(5, "Elixir of Shadow Power")
      Tick(5, "solo")
      NextFrame()
      local saved = _G.HealWallCharDB.consumablesBySpec[1]
      assert.same({
        type = "Elixir", item = "Elixir of Shadow Power", contexts = { solo = true, group = false, raid = false },
      }, saved[5])
      assert.is_false(saved[1].contexts.solo)
      assert.equal("Elixir: Elixir of Shadow Power x--", Rows()[5])
      assert.same({ "item9264 red item:item:9264" }, Row())

      Pick(5, "None")
      NextFrame()
      assert.is_nil(saved[5].item)
      assert.equal("Elixir: None x--", Rows()[5])
      assert.same({}, Row())
    end)

    it("edits the spec in use until switched, each spec keeping its own list", function()
      LogIn()
      addon.points = { { 0, 30, 0 }, { 0, 0, 30 } }
      local switch = addon.FramesOn(Page(), "Button")
      assert.equal("Holy · in use", switch[1].text)
      assert.equal("Shadow", switch[2].text)

      Choose(2)
      Pick(1, "Runn Tum Tuber Surprise")
      NextFrame()
      assert.equal("Food: Runn Tum Tuber Surprise xxx", Rows()[1])
      assert.equal("Any buff food", _G.HealWallCharDB.consumablesBySpec[1][1].item)
      assert.same({ "item20452 grey 0" }, Row())   -- the switch changes only what the page edits

      Choose(1)
      assert.equal("Food: Any buff food xxx", Rows()[1])
      SwitchSpec(2)
      assert.equal("Shadow · in use", addon.FramesOn(Page(), "Button")[2].text)
      assert.equal("Food: Runn Tum Tuber Surprise xxx", Rows()[1])
      assert.same({ "item18254 grey 0" }, Row())
    end)

    it("closes an open pull-down when the spec in use changes, so a pick can't land in the other list", function()
      LogIn()
      local pick = addon.DropdownsOn(Page())[1]
      pick.scripts.OnClick(pick)
      assert.is_table(addon.ListShowing())
      SwitchSpec(2)
      assert.is_nil(addon.ListShowing())
    end)
  end)
end)
