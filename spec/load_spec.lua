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
    assert.same({ version = 1, locked = false, scale = 1, x = 40, y = 600 }, _G.HealWallDB)
    assert.same({ version = 1 }, _G.HealWallCharDB)
  end)

  it("keeps values already saved from an earlier session", function()
    local _, fire = addon.Load()
    -- Through _G, since busted gives each spec file its own globals
    _G.HealWallDB = { version = 2, locked = true }
    _G.HealWallCharDB = { bindings = { "Flash Heal" } }

    fire("ADDON_LOADED", addon.ADDON)
    assert.same({ version = 2, locked = true, scale = 1, x = 40, y = 600 }, _G.HealWallDB)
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
    assert.same({ action = "spell", spell = "Dispel Magic" }, _G.HealWallCharDB.bindings["shift-5"])
    assert.equal(527, FirstBar():GetAttribute("shift-spell5"))

    _G.HealWall.SetBinding("shift-5", nil)
    assert.same({ "Dispel Magic" }, _G.HealWall.UncoveredCures(book, _G.HealWallCharDB.bindings))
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
    assert.same(_G.HealWall.StarterBindings(_G.HealWall.Spellbook()), _G.HealWallCharDB.bindings)
    assert.equal(139, FirstBar():GetAttribute("spell1"))

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
    assert.is_nil(FirstBar():GetAttribute("alt-type3"))
  end)

  it("leaves the bindings alone when reset before the spellbook has been read", function()
    LogIn()
    local saved = { ["alt-3"] = { action = "target" } }
    _G.HealWallCharDB.bindings = saved
    addon.spells = {}
    fire("SPELLS_CHANGED")

    _G.StaticPopupDialogs.HEALWALL_RESET_BINDINGS.OnAccept()
    assert.same({ ["alt-3"] = { action = "target" } }, _G.HealWallCharDB.bindings)
  end)
end)
