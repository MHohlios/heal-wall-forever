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
    assert.same({ "Well Fed", "Missing in raids", "Click to use one (4 in bags)" }, _G.GameTooltip.lines)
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
    -- Eight icons 25 apart, the last's badge hanging 3 past it: 70 beyond my 130-wide column
    assert.equal(200, holder.width)
    assert.same({ 0, 70, 28, 0 }, _G.HealWallFrame.clampInsets)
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

  describe("the Consumables page", function()
    -- The page's checkboxes by consumable name, each a solo, group and raid box in turn, as
    -- opening the page shows them
    local function Boxes()
      local page = addon.OpenSettingsPage("Consumables")
      local names = {}
      for _, list in ipairs({ _G.HealWall.BUFF_CONSUMABLES, _G.HealWall.CARRIED_CONSUMABLES }) do
        for _, consumable in ipairs(list) do names[#names + 1] = consumable.name end
      end
      local boxes = {}
      for count, check in ipairs(addon.FramesOn(page, "CheckButton")) do
        local name = names[math.ceil(count / 3)]
        boxes[name] = boxes[name] or {}
        table.insert(boxes[name], check)
      end
      return boxes
    end

    -- Each consumable's ticks for solo, group and raid, such as "--x"
    local function Ticks()
      local ticks = {}
      for name, boxes in pairs(Boxes()) do
        ticks[name] = ""
        for _, box in ipairs(boxes) do ticks[name] = ticks[name] .. (box:GetChecked() and "x" or "-") end
      end
      return ticks
    end

    local function Click(name, context)
      local box = Boxes()[name][({ solo = 1, group = 2, raid = 3 })[context]]
      box:SetChecked(not box:GetChecked())   -- the game flips it before its OnClick
      box.scripts.OnClick(box)
    end

    it("starts from the defaults, even for a character saved before it existed", function()
      LogIn({ version = 1, ignoredBuffs = { ["Inner Fire"] = true } })
      assert.same({
        ["Well Fed"] = "xxx", ["Rumsey Rum Black Label"] = "--x", ["Elixir of Greater Intellect"] = "--x",
        ["Greater Mageblood Elixir"] = "--x",
        ["Flask of Distilled Wisdom"] = "---", ["Brilliant Mana Oil"] = "--x",
        ["Major Mana Potion"] = "-xx", ["Major Healing Potion"] = "---",
      }, Ticks())
    end)

    it("saves a change for this character and shows it at once", function()
      LogIn()
      addon.bags[INTELLECT_ELIXIR] = 2
      Click("Well Fed", "solo")
      Click("Elixir of Greater Intellect", "solo")
      NextFrame()
      assert.same({ ["Well Fed"] = { solo = false }, ["Elixir of Greater Intellect"] = { solo = true } },
        _G.HealWallCharDB.consumables)
      assert.equal("x-x", Ticks()["Elixir of Greater Intellect"])
      assert.same({ "item9179 red item:item:9179" }, Row())
    end)
  end)
end)
