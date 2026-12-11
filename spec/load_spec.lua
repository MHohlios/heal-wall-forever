local addon = require("spec.helpers.addon")

describe("loading the addon", function()
  it("lists only files that exist", function()
    local files = addon.TocFiles()
    assert.is_true(#files > 0)
    for _, file in ipairs(files) do
      local handle = io.open(file)
      assert.is_truthy(handle, file .. " is in the TOC but missing")
      handle:close()
    end
  end)

  it("creates both saved tables on its own ADDON_LOADED", function()
    local _, fire = addon.Load()
    fire("ADDON_LOADED", "SomeOtherAddon")
    assert.is_nil(_G.HealWallDB)

    fire("ADDON_LOADED", addon.ADDON)
    assert.same(
      { version = 1, locked = false, scale = 1, x = 40, y = 600, clickTooltip = true, minimapAngle = 225 },
      _G.HealWallDB)
    assert.same({ version = 1 }, _G.HealWallCharDB)
  end)

  it("keeps values already saved from an earlier session", function()
    local _, fire = addon.Load()
    -- Through _G, since busted gives each spec file its own globals
    _G.HealWallDB = { version = 2, locked = true }
    _G.HealWallCharDB = { bindings = { "Flash Heal" } }

    fire("ADDON_LOADED", addon.ADDON)
    assert.same(
      { version = 2, locked = true, scale = 1, x = 40, y = 600, clickTooltip = true, minimapAngle = 225 },
      _G.HealWallDB)
    assert.same({ version = 1, bindings = { "Flash Heal" } }, _G.HealWallCharDB)
  end)
end)

describe("logging in", function()
  local fire

  -- A first login: builds the display, settings panel and bindings screen
  local function LogIn(class)
    local _
    _, fire = addon.Load()
    addon.class = class or addon.class
    addon.spells = {
      { "Flash Heal", "Rank 1", 2061 }, { "Flash Heal", "Rank 2", 9472 }, { "Renew", "Rank 1", 139 },
      { "Cure Disease", "", 528 }, { "Dispel Magic", "Rank 1", 527 },
    }
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")
  end

  local function FirstBar()
    return _G.HealWallGroup1:GetAttribute("child1")
  end

  local function SortedKeys(map)
    local keys = {}
    for key in pairs(map) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
  end

  it("builds and enables every bar's aura container", function()
    LogIn()
    for group = 1, 8 do
      for index = 1, 5 do
        assert.is_true(_G["HealWallGroup" .. group]:GetAttribute("child" .. index).Auras.enabled)
      end
    end
    local auras = FirstBar().Auras
    assert.equal("HARMFUL|RAID", auras.groups.curableDebuffs.filter)
    assert.same({ "debuffName", "loudBossOrRole", "loudCrowdControl", "prayerOfMending", "renew", "weakenedSoul" },
      SortedKeys(auras.slots))
  end)

  local function FirstPetBar()
    return _G.HealWallPets1:GetAttribute("child1")
  end

  it("builds every pet bar under its group, with Prayer of Mending and one debuff icon", function()
    LogIn()
    for group = 1, 8 do
      local pets = _G["HealWallPets" .. group]
      assert.equal("SecureGroupPetHeaderTemplate", pets.template)
      assert.same({ "TOPLEFT", _G["HealWallGroup" .. group], "BOTTOMLEFT", 0, -2 }, pets.anchor)
      assert.equal(1, pets:GetAttribute("startingIndex"))
      for index = 1, 5 do
        local bar = pets:GetAttribute("child" .. index)
        assert.is_true(bar.isPet)
        assert.is_true(bar.Auras.enabled)
      end
    end
    local auras = FirstPetBar().Auras
    assert.equal("HARMFUL|RAID", auras.groups.curableDebuffs.filter)
    assert.equal(1, auras.groups.curableDebuffs.options.maxFrameCount)
    assert.same({ "prayerOfMending" }, SortedKeys(auras.slots))
    local formatter = auras.slots.prayerOfMending.button.applicationCountOptions.formatter
    assert.equal("1", formatter:FormatNumber(1))
  end)

  it("names a pet with its owner, in the owner's class color softened", function()
    LogIn()
    local units = {
      party2 = { name = "Huntard", class = "HUNTER" },
      partypet2 = { name = "Wolfie", class = "WARRIOR" },
    }
    _G.UnitName = function(unit) return units[unit] and units[unit].name end
    _G.UnitExists = function(unit) return units[unit] ~= nil end
    _G.UnitClass = function(unit) return "", units[unit] and units[unit].class end
    _G.RAID_CLASS_COLORS = { HUNTER = { r = 0.8, g = 0.5, b = 0.2 } }
    _G.UnitIsUnit = function() return false end
    _G.issecretvalue = function() return false end
    for _, name in ipairs({ "UnitHealth", "UnitHealthMax", "UnitIsDead", "UnitIsGhost", "UnitInRange" }) do
      _G[name] = function() return false end
    end
    _G.UnitIsConnected = function() return true end

    local bar = FirstPetBar()
    bar.scripts.OnAttributeChanged(bar, "unit", "partypet2")
    assert.equal("Wolfie", bar.Name.text)
    assert.equal("(Huntard)", bar.Owner.text)
    assert.near(0.7, bar.healthColor.r, 1e-9)
    assert.near(0.3, bar.healthColor.b, 1e-9)
    assert.is_false(bar.showsMana)

    -- The owner leaves while the headers are hidden, so the bar keeps the stale token
    units.party2 = nil
    _G.HealWall.RefreshBar(bar)
    assert.equal("", bar.Owner.text)
  end)

  -- A living, connected member in range, with 1000 maximum health
  local function StubMember()
    _G.UnitName = function() return "Tankname" end
    _G.UnitExists = function() return true end
    _G.RAID_CLASS_COLORS = {}
    _G.Enum.PowerType = { Mana = 0 }
    _G.UnitIsUnit = function() return false end
    _G.issecretvalue = function() return false end
    for _, name in ipairs({ "UnitHealth", "UnitPower", "UnitPowerMax", "UnitIsDead", "UnitIsGhost", "UnitInRange" }) do
      _G[name] = function() return false end
    end
    _G.UnitHealthMax = function() return 1000 end
    _G.UnitIsConnected = function() return true end
  end

  it("draws solid health and mana bars", function()
    LogIn()
    for _, bar in ipairs({ FirstBar(), FirstPetBar() }) do
      assert.equal("Interface\\Buttons\\WHITE8x8", bar.Health.texture)
      assert.equal("Interface\\Buttons\\WHITE8x8", bar.Mana.texture)
    end
  end)

  it("draws my incoming heals, then other healers', past the health, under the labels", function()
    LogIn()
    local calculator = addon.healPrediction
    assert.equal(_G.Enum.UnitIncomingHealClampMode.MissingHealth, calculator.settings.clampMode)
    assert.equal(1.05, calculator.settings.overflow)

    for _, bar in ipairs({ FirstBar(), FirstPetBar() }) do
      assert.same({ "BOTTOMLEFT", bar.Health:GetStatusBarTexture(), "BOTTOMRIGHT" }, bar.MyHeals.anchor)
      assert.same({ "BOTTOMLEFT", bar.MyHeals:GetStatusBarTexture(), "BOTTOMRIGHT" }, bar.OthersHeals.anchor)
      assert.same({ 0, 1, 0.47, 0.55 }, bar.MyHeals.color)
      assert.same({ 0, 0.67, 0.35, 0.45 }, bar.OthersHeals.color)
      assert.is_true(bar.MyHeals:GetFrameLevel() < bar.Health:GetFrameLevel())
      assert.is_true(bar.OthersHeals:GetFrameLevel() < bar.Health:GetFrameLevel())
    end

    StubMember()
    local bar = FirstBar()
    addon.incomingHeals.party1 = { 300, 120 }
    bar.scripts.OnAttributeChanged(bar, "unit", "party1")
    assert.is_true(bar.events.UNIT_HEAL_PREDICTION)
    assert.same({ 0, 1000 }, bar.MyHeals.range)
    assert.equal(300, bar.MyHeals.value)
    assert.same({ 0, 1000 }, bar.OthersHeals.range)
    assert.equal(120, bar.OthersHeals.value)

    addon.incomingHeals.party1 = { 0, 450 }
    bar.scripts.OnEvent(bar, "UNIT_HEAL_PREDICTION", "party1")
    assert.equal(0, bar.MyHeals.value)
    assert.equal(450, bar.OthersHeals.value)

    addon.incomingHeals.party1 = { 0, 50 }   -- the heal landed, so less now fits
    bar.scripts.OnEvent(bar, "UNIT_HEALTH", "party1")
    assert.equal(50, bar.OthersHeals.value)
  end)

  -- How much of the aggro corner the game fills, from the status bar's range and value
  local function CornerFill(bar)
    local min, max = bar.Aggro.range[1], bar.Aggro.range[2]
    return math.max(0, math.min(1, (bar.Aggro.value - min) / (max - min)))
  end

  it("fills the aggro corner only while a monster is attacking, on player and pet bars", function()
    LogIn()
    StubMember()
    for unit, bar in pairs({ party1 = FirstBar(), partypet1 = FirstPetBar() }) do
      bar.scripts.OnAttributeChanged(bar, "unit", unit)
      assert.is_true(bar.events.UNIT_THREAT_SITUATION_UPDATE)
      assert.equal(0, CornerFill(bar))

      for status, fill in pairs({ [0] = 0, [1] = 0, [2] = 1, [3] = 1 }) do
        addon.threat[unit] = status
        bar.scripts.OnEvent(bar, "UNIT_THREAT_SITUATION_UPDATE", unit)
        assert.equal(fill, CornerFill(bar), unit .. " at status " .. status)
      end

      addon.threat[unit] = nil
      bar.scripts.OnEvent(bar, "UNIT_THREAT_SITUATION_UPDATE", unit)
      assert.equal(0, CornerFill(bar))
    end
  end)

  it("shows the new unit's aggro when a bar changes hands", function()
    LogIn()
    StubMember()
    local bar = FirstBar()
    addon.threat.party1 = 3
    bar.scripts.OnAttributeChanged(bar, "unit", "party1")
    assert.equal(1, CornerFill(bar))

    bar.scripts.OnAttributeChanged(bar, "unit", "party2")
    assert.equal(0, CornerFill(bar))
  end)

  it("hands a secret threat status to the aggro corner untouched", function()
    LogIn()
    StubMember()
    local secret = {}   -- comparing or doing arithmetic on it is an error, as in the game
    _G.issecretvalue = function(value) return value == secret end
    addon.threat.party1 = secret

    local bar = FirstBar()
    bar.scripts.OnAttributeChanged(bar, "unit", "party1")
    assert.equal(secret, bar.Aggro.value)
  end)

  it("binds the same clicks and cure labels onto pet bars, following a spec change", function()
    LogIn()
    local bar = FirstPetBar()
    local icon = bar.Auras.groups.curableDebuffs.button
    assert.equal(9472, bar:GetAttribute("spell1"))
    assert.equal("target", bar:GetAttribute("ctrl-type1"))
    assert.equal("togglemenu", bar:GetAttribute("ctrl-type2"))
    assert.same({ Disease = "5", Magic = "S5" }, icon.dispelTextOptions.customDispelTextMap)

    addon.specGroup = 2
    fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Renew" })
    _G.HealWall.SetBinding("shift-5", nil)
    _G.HealWall.SetBinding("alt-4", { action = "spell", spell = "Dispel Magic" })
    assert.equal(139, bar:GetAttribute("spell1"))
    assert.equal("A4", icon.dispelTextOptions.customDispelTextMap.Magic)
  end)

  it("shows Prayer of Mending's charges down to the last one", function()
    LogIn()
    local formatter = FirstBar().Auras.slots.prayerOfMending.button.applicationCountOptions.formatter
    assert.equal("5", formatter:FormatNumber(5))
    assert.equal("1", formatter:FormatNumber(1))
    assert.equal("", formatter:FormatNumber(0))
  end)

  it("gives other classes no Priest auras", function()
    LogIn("MAGE")
    assert.same({ "debuffName", "loudBossOrRole", "loudCrowdControl" }, SortedKeys(FirstBar().Auras.slots))
  end)

  it("labels debuff icons with each cure's click, changing after combat like the bindings", function()
    LogIn()
    local icon = FirstBar().Auras.groups.curableDebuffs.button
    assert.same({ Disease = "5", Magic = "S5" }, icon.dispelTextOptions.customDispelTextMap)

    addon.inCombat = true
    _G.HealWall.SetBinding("shift-5", nil)
    _G.HealWall.SetBinding("alt-4", { action = "spell", spell = "Dispel Magic" })
    assert.equal("S5", icon.dispelTextOptions.customDispelTextMap.Magic)

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.equal("A4", icon.dispelTextOptions.customDispelTextMap.Magic)
  end)

  it("binds the starter set onto every bar", function()
    LogIn()
    assert.equal("spell", FirstBar():GetAttribute("type1"))
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
    assert.equal(2061, FirstBar():GetAttribute("shift-spell1"))
    assert.equal(139, FirstBar():GetAttribute("spell4"))
    assert.equal("target", _G.HealWallGroup8:GetAttribute("child5"):GetAttribute("ctrl-type1"))
    assert.equal("togglemenu", FirstBar():GetAttribute("ctrl-type2"))
    assert.is_nil(FirstBar():GetAttribute("alt-type3"))
  end)

  it("keeps a cure the game doesn't call helpful, and leaves out offensive spells", function()
    local _
    _, fire = addon.Load()
    addon.spells = { { "Renew", "Rank 1", 139 }, { "Dispel Magic", "Rank 1", 527 }, { "Smite", "Rank 1", 585 } }
    _G.C_Spell.IsSpellHelpful = function(spellID) return spellID == 139 end
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")

    local book = _G.HealWall.Spellbook()
    assert.same({ "Renew", "Dispel Magic" }, book.names)
    assert.same({ action = "spell", spell = "Dispel Magic" }, _G.HealWall.ActiveBindings()["shift-5"])
    assert.equal(527, FirstBar():GetAttribute("shift-spell5"))

    _G.HealWall.SetBinding("shift-5", nil)
    assert.same({ "Dispel Magic" }, _G.HealWall.UncoveredCures(book, _G.HealWall.ActiveBindings()))
  end)

  it("moves Latest rank up when a new rank is trained", function()
    LogIn()
    addon.spells[#addon.spells + 1] = { "Flash Heal", "Rank 3", 9473 }
    fire("SPELLS_CHANGED")
    assert.equal(9473, FirstBar():GetAttribute("spell1"))
  end)

  it("rereads rank text that loads after login", function()
    LogIn()
    addon.spells[1][2], addon.spells[2][2] = "", ""
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Flash Heal", rank = 2 })
    fire("SPELLS_CHANGED")
    assert.same({}, _G.HealWall.ChoosableRanks(_G.HealWall.Spellbook(), "Flash Heal"))

    addon.spells[1][2], addon.spells[2][2] = "Rank 1", "Rank 2"
    fire("SPELL_TEXT_UPDATE")
    assert.same({ 2, 1 }, _G.HealWall.ChoosableRanks(_G.HealWall.Spellbook(), "Flash Heal"))
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
  end)

  it("applies a change made in combat when combat ends, and says so once", function()
    LogIn()
    addon.inCombat = true
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Renew" })
    _G.HealWall.SetBinding("4", nil)
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
    assert.same({ "HealWall: binding changes apply when combat ends." }, addon.printed)

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.equal(139, FirstBar():GetAttribute("spell1"))
    assert.is_nil(FirstBar():GetAttribute("type4"))
  end)

  it("resets to the starter set once confirmed, applying it after combat", function()
    LogIn()
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Renew" })
    _G.HealWall.SetBinding("alt-3", { action = "target" })

    addon.inCombat = true
    _G.StaticPopupDialogs.HEALWALL_RESET_BINDINGS.OnAccept()
    assert.same(_G.HealWall.StarterBindings(_G.HealWall.Spellbook()), _G.HealWall.ActiveBindings())
    assert.equal(139, FirstBar():GetAttribute("spell1"))

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
    assert.is_nil(FirstBar():GetAttribute("alt-type3"))
  end)

  it("leaves the bindings alone when reset before the spellbook has been read", function()
    LogIn()
    _G.HealWallCharDB.bindingsBySpec[1] = { ["alt-3"] = { action = "target" } }
    addon.spells = {}
    fire("SPELLS_CHANGED")

    _G.StaticPopupDialogs.HEALWALL_RESET_BINDINGS.OnAccept()
    assert.same({ ["alt-3"] = { action = "target" } }, _G.HealWall.ActiveBindings())
  end)

  it("moves bindings saved before specs to the spec active at login", function()
    local _
    _, fire = addon.Load()
    addon.spells = { { "Renew", "Rank 1", 139 } }
    addon.specGroup = 2
    _G.HealWallCharDB = { bindings = { ["alt-3"] = { action = "spell", spell = "Renew" } } }
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")

    assert.is_nil(_G.HealWallCharDB.bindings)
    assert.same({ [2] = { ["alt-3"] = { action = "spell", spell = "Renew" } } }, _G.HealWallCharDB.bindingsBySpec)
    assert.equal(139, FirstBar():GetAttribute("alt-spell3"))
    assert.is_nil(FirstBar():GetAttribute("type1"))
  end)

  -- The other spec group, switched to with its own clicks: Dispel Magic on Alt + Button 4
  local function SwitchToOtherSpec()
    addon.specGroup = 2
    fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Renew" })
    _G.HealWall.SetBinding("shift-5", nil)
    _G.HealWall.SetBinding("alt-4", { action = "spell", spell = "Dispel Magic" })
  end

  it("switches to each spec's own clicks and cure labels when the spec changes", function()
    LogIn()
    local icon = FirstBar().Auras.groups.curableDebuffs.button
    SwitchToOtherSpec()
    assert.equal(139, FirstBar():GetAttribute("spell1"))
    assert.equal("A4", icon.dispelTextOptions.customDispelTextMap.Magic)

    addon.specGroup = 1
    fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
    assert.is_nil(FirstBar():GetAttribute("alt-type4"))
    assert.equal("S5", icon.dispelTextOptions.customDispelTextMap.Magic)

    addon.specGroup = 2
    fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
    assert.equal(139, FirstBar():GetAttribute("spell1"))
    assert.equal("A4", icon.dispelTextOptions.customDispelTextMap.Magic)
  end)

  it("names the spec the bindings screen edits, following a spec change", function()
    local function SpecLabelText()
      for _, frame in ipairs(addon.frames) do
        local text = rawget(frame, "text")
        if text and text:find("^Clicks for") then return text end
      end
    end
    LogIn()
    _G.HealWall.RefreshBindingsScreen()   -- as opening the settings panel does
    assert.equal("Clicks for spec 1", SpecLabelText())

    addon.specGroup, addon.tree = 2, 2
    fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
    assert.equal("Clicks for Holy (spec 2)", SpecLabelText())
  end)

  it("resets only the active spec", function()
    LogIn()
    _G.HealWall.SetBinding("alt-3", { action = "target" })
    SwitchToOtherSpec()

    _G.StaticPopupDialogs.HEALWALL_RESET_BINDINGS.OnAccept()
    assert.same(_G.HealWall.StarterBindings(_G.HealWall.Spellbook()), _G.HealWallCharDB.bindingsBySpec[2])
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
    assert.equal("target", _G.HealWallCharDB.bindingsBySpec[1]["alt-3"].action)
  end)

  -- Hovers the first bar, on Tankname, and returns the frames the tooltip built for it
  local function HoverFirstBar()
    StubMember()
    local bar = FirstBar()
    bar.unit = "party1"
    local built = #addon.frames
    bar.scripts.OnEnter(bar)
    return { unpack(addon.frames, built + 1) }
  end

  local function Texts(frames)
    local texts = {}
    for _, frame in ipairs(frames) do texts[#texts + 1] = rawget(frame, "text") end
    return texts
  end

  local function FindText(frames, text)
    for _, frame in ipairs(frames) do
      if rawget(frame, "text") == text then return frame end
    end
  end

  it("lists every click of the active spec beside the display when a bar is hovered", function()
    LogIn()
    _G.HealWallFrame.left, _G.HealWallFrame.right, _G.HealWallFrame.top = 40, 170, 600
    _G.HealWallGroup1.right = 170
    _G.UIParent.width = 1920
    local tooltip = _G.HealWallClickTooltip

    local built = HoverFirstBar()
    assert.is_true(tooltip:IsShown())
    assert.is_true(FindText(addon.frames, "Tankname") ~= nil)
    assert.same({ "TOPLEFT", _G.UIParent, "BOTTOMLEFT", 176, 600 }, tooltip.anchor)
    assert.same({
      "Plain",
      "Left", "Flash Heal", "Rank 2 (latest)",
      "Button 4", "Renew", "Rank 1 (latest)",
      "Button 5", "Cure Disease", "",
      "Shift",
      "Left", "Flash Heal", "Rank 1",
      "Button 5", "Dispel Magic", "Rank 1 (latest)",
      "Ctrl",
      "Left", "Target", "",
      "Right", "Menu", "",
    }, Texts(built))
    local icons = {}
    for _, frame in ipairs(built) do icons[#icons + 1] = rawget(frame, "texture") end
    assert.same({ "icon9472", "icon139", "icon528", "icon2061", "icon527" }, icons)

    FirstBar().scripts.OnLeave(FirstBar())
    assert.is_false(tooltip:IsShown())
  end)

  it("highlights the group of the modifier held, as it changes", function()
    LogIn()
    local built = HoverFirstBar()
    local held = { 0.5, 1, 0.69 }
    assert.same(held, FindText(built, "Plain").textColor)
    assert.are_not.same(held, FindText(built, "Shift").textColor)

    addon.keys.shift = true
    fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    assert.same(held, FindText(built, "Shift").textColor)
    assert.are_not.same(held, FindText(built, "Plain").textColor)
  end)

  it("moves aside while hovered as a new column fills", function()
    LogIn()
    _G.HealWallFrame.right = 170
    _G.HealWallGroup1.right = 170
    _G.UIParent.width = 1920
    HoverFirstBar()
    local tooltip = _G.HealWallClickTooltip
    assert.equal(176, tooltip.anchor[4])

    _G.HealWallGroup2.right = 304
    tooltip.scripts.OnUpdate(tooltip)
    assert.equal(310, tooltip.anchor[4])
  end)

  it("shows what clicks cast now, not changes waiting for combat to end", function()
    LogIn()
    addon.inCombat = true
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Renew" })
    local built = HoverFirstBar()
    assert.same({ "Plain", "Left", "Flash Heal", "Rank 2 (latest)" }, { unpack(Texts(built), 1, 4) })

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    HoverFirstBar()   -- reuses the rows built above
    assert.same({ "Plain", "Left", "Renew", "Rank 1 (latest)" }, { unpack(Texts(built), 1, 4) })
  end)

  it("shows nothing on hover with the setting off", function()
    LogIn()
    _G.HealWallDB.clickTooltip = false
    HoverFirstBar()
    assert.is_false(_G.HealWallClickTooltip:IsShown())
  end)

  it("puts the minimap button on the minimap's edge at the saved angle", function()
    local _
    _, fire = addon.Load()
    _G.HealWallDB = { minimapAngle = 90 }
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")

    local button = _G.HealWallMinimapButton
    assert.equal(_G.Minimap, button.parent)
    local point, relativeTo, relativePoint, x, y = unpack(button.anchor)
    assert.same({ "CENTER", _G.Minimap, "CENTER" }, { point, relativeTo, relativePoint })
    assert.near(0, x, 1e-9)
    assert.near(104, y, 1e-9)
  end)

  it("opens the settings from the minimap button's left click, as /healwall does", function()
    LogIn()
    local button = _G.HealWallMinimapButton
    button.scripts.OnClick(button, "RightButton")
    assert.is_nil(addon.openedCategory)
    button.scripts.OnClick(button, "LeftButton")
    assert.equal("HealWall", addon.openedCategory)

    addon.openedCategory = nil
    _G.SlashCmdList.HEALWALL("")
    assert.equal("HealWall", addon.openedCategory)
  end)

  it("saves the angle the minimap button is dragged to", function()
    LogIn()
    _G.Minimap.centerX, _G.Minimap.centerY = 500, 400
    _G.GetCursorPosition = function() return 500, 450 end
    local button = _G.HealWallMinimapButton
    button.scripts.OnDragStart(button)
    button.scripts.OnUpdate(button)
    button.scripts.OnDragStop(button)

    assert.near(90, _G.HealWallDB.minimapAngle, 1e-9)
    assert.near(104, button.anchor[5], 1e-9)
    assert.is_nil(button.scripts.OnUpdate)
  end)

  it("locks and unlocks the frame from the minimap button's right click", function()
    LogIn()
    local button = _G.HealWallMinimapButton
    button.scripts.OnEnter(button)
    assert.equal("Right-click: lock frame", _G.GameTooltip.lines[2])

    button.scripts.OnClick(button, "RightButton")
    assert.is_true(_G.HealWallDB.locked)
    assert.is_false(_G.HealWallDragRing:IsShown())
    assert.same({ "HealWall locked" }, addon.printed)
    assert.equal("Right-click: unlock frame", _G.GameTooltip.lines[2])

    button.scripts.OnClick(button, "RightButton")
    assert.is_false(_G.HealWallDB.locked)
    assert.is_true(_G.HealWallDragRing:IsShown())
    assert.same({ "HealWall locked", "HealWall unlocked" }, addon.printed)
    assert.equal("Right-click: lock frame", _G.GameTooltip.lines[2])
  end)

  -- Lays out the display's top-left at x 40, y 600, one column per entry with the bottom of
  -- its players and of its pets, if any. Every other column and pet row is empty. Then a
  -- header reports its new size, as the game's does after showing or hiding bars.
  local function LayOut(columns, resized)
    _G.HealWallFrame.left, _G.HealWallFrame.top = 40, 600
    _G.HealWallFrame.right, _G.HealWallFrame.bottom = 170, 560
    for group = 1, 8 do
      local players, pets = _G["HealWallGroup" .. group], _G["HealWallPets" .. group]
      local column = columns[group]
      players:GetAttribute("child1"):SetShown(column ~= nil)
      pets:GetAttribute("child1"):SetShown(column ~= nil and column.pets ~= nil)
      players.right = 40 + 134 * group - 4
      players.top = 600
      players.bottom = column and column.players
      pets.bottom = column and column.pets
    end
    resized = resized or _G.HealWallGroup1
    resized.scripts.OnSizeChanged(resized)
  end

  local function RingSize()
    return { _G.HealWallDragRing.width, _G.HealWallDragRing.height }
  end

  it("rings one column 4 pixels outside its bars", function()
    LogIn()
    LayOut({ { players = 476 } })   -- three players
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -4, 4 }, _G.HealWallDragRing.anchor)
    assert.same({ 138, 132 }, RingSize())
  end)

  it("rings every filled column, as tall as the tallest", function()
    LogIn()
    LayOut({ { players = 476 }, { players = 558 } })
    assert.same({ 272, 132 }, RingSize())

    LayOut({ { players = 476 } }, _G.HealWallGroup2)   -- the second group empties
    assert.same({ 138, 132 }, RingSize())
  end)

  it("grows down to a column's pets as they come out, in combat too", function()
    LogIn()
    addon.inCombat = true
    LayOut({ { players = 476, pets = 454 } }, _G.HealWallPets1)
    assert.same({ 138, 154 }, RingSize())
  end)

  it("takes the mouse only on its edges and behind filled columns, not the space under them", function()
    LogIn()
    LayOut({ { players = 476, pets = 454 }, { players = 558 } })
    local ring = _G.HealWallDragRing
    assert.is_nil(rawget(ring, "mouseEnabled"))
    for _, edge in ipairs(ring.Edges) do assert.is_true(edge.mouseEnabled) end

    local short, empty = ring.Columns[2], ring.Columns[3]
    assert.is_true(short.mouseEnabled)
    assert.same({ "TOPLEFT", _G.HealWallGroup2, "TOPLEFT" }, short.anchor)
    assert.same({ 134, 42 }, { short.width, short.height })   -- one bar, and the gap to its right
    assert.same({ 134, 146 }, { ring.Columns[1].width, ring.Columns[1].height })
    assert.is_false(empty:IsShown())
  end)

  it("shows the ring only while the pointer is over the display, lighter on the ring", function()
    LogIn()
    local ring = _G.HealWallDragRing
    local edge, column = ring.Edges[4], ring.Columns[1]
    assert.is_true(ring:IsShown())
    ring.scripts.OnUpdate(ring)
    assert.equal(0, ring.alpha)
    assert.same({ 0, 0, 0, 0.35 }, ring.Edges[1].Fill.color)

    column.mouseOver = true   -- over a bar, or a gap between bars
    ring.scripts.OnUpdate(ring)
    assert.equal(1, ring.alpha)
    column.mouseOver = false
    edge.mouseOver = true
    ring.scripts.OnUpdate(ring)
    assert.equal(1, ring.alpha)

    edge.scripts.OnEnter(edge)
    assert.same({ 1, 1, 1, 0.55 }, ring.Edges[1].Fill.color)
    assert.equal("UI_MOVE_CURSOR", addon.cursor)
    edge.scripts.OnLeave(edge)
    assert.same({ 0, 0, 0, 0.35 }, ring.Edges[1].Fill.color)
    assert.is_nil(addon.cursor)

    edge.mouseOver = false
    ring.scripts.OnUpdate(ring)
    assert.equal(0, ring.alpha)
  end)

  it("hides the ring while locked, so nothing can drag the display", function()
    LogIn()
    _G.HealWallDB.locked = true
    _G.HealWall.ApplyLock()
    assert.is_false(_G.HealWallDragRing:IsShown())

    _G.HealWallDB.locked = false
    _G.HealWall.ApplyLock()
    assert.is_true(_G.HealWallDragRing:IsShown())
  end)

  it("saves where the ring, or a gap between bars, drags the display to", function()
    LogIn()
    local root, ring = _G.HealWallFrame, _G.HealWallDragRing
    for _, area in ipairs({ ring.Edges[2], ring.Columns[1] }) do
      area.scripts.OnDragStart(area)
      assert.is_true(root.moving)
      root.left, root.top = 300, 700
      area.scripts.OnDragStop(area)
      assert.is_false(root.moving)
      assert.same({ 300, 700 }, { _G.HealWallDB.x, _G.HealWallDB.y })
      assert.same({ "TOPLEFT", _G.UIParent, "BOTTOMLEFT", 300, 700 }, root.anchor)
      root.left, root.top, _G.HealWallDB.x, _G.HealWallDB.y = 40, 600, 40, 600
    end
  end)

  it("doesn't move the display from the ring in combat", function()
    LogIn()
    local root, edge = _G.HealWallFrame, _G.HealWallDragRing.Edges[1]
    addon.inCombat = true
    edge.scripts.OnDragStart(edge)
    edge.scripts.OnDragStop(edge)
    assert.is_nil(rawget(root, "moving"))
    assert.same({ 40, 600 }, { _G.HealWallDB.x, _G.HealWallDB.y })
  end)
end)
