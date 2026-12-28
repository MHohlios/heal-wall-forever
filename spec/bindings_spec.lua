local addon = require("spec.helpers.addon")

local ns = addon.Load()

-- A spellbook from { name, subName, spellID } entries, in spellbook order
local function Book(spells)
  local book = ns.NewSpellbook()
  for _, spell in ipairs(spells) do ns.AddKnownSpell(book, spell[1], spell[2], spell[3]) end
  return book
end

local LEVEL_20_PRIEST = {
  { "Lesser Heal", "Rank 1", 2050 }, { "Lesser Heal", "Rank 2", 2052 }, { "Lesser Heal", "Rank 3", 2053 },
  { "Heal", "Rank 1", 2054 },
  { "Renew", "Rank 1", 139 }, { "Renew", "Rank 2", 6074 },
  { "Power Word: Shield", "Rank 1", 17 },
  { "Cure Disease", "", 528 },
  { "Dispel Magic", "Rank 1", 527 },
}

describe("rank resolution", function()
  it("lists ranks highest first, whatever order the spellbook gives", function()
    local book = Book({ { "Renew", "Rank 2", 6074 }, { "Renew", "Rank 1", 139 }, { "Renew", "Rank 3", 6075 } })
    assert.same({ 3, 2, 1 }, { book.ranks.Renew[1].rank, book.ranks.Renew[2].rank, book.ranks.Renew[3].rank })
  end)

  it("counts ranks in spellbook order when the rank text isn't loaded", function()
    local book = Book({ { "Renew", "", 139 }, { "Renew", "", 6074 } })
    assert.equal(6074, ns.ResolveSpellID(book, { action = "spell", spell = "Renew" }))
  end)

  it("offers only ranks the spellbook names, highest first", function()
    local book = Book({
      { "Renew", "Rank 1", 139 }, { "Renew", "Rank 2", 6074 },
      { "Cure Disease", "", 528 },
    })
    assert.same({ 2, 1 }, ns.ChoosableRanks(book, "Renew"))
    assert.same({}, ns.ChoosableRanks(book, "Cure Disease"))
    assert.same({}, ns.ChoosableRanks(book, "Flash Heal"))
  end)

  it("casts the highest known rank for Latest rank, and moves up after training", function()
    local latest = { action = "spell", spell = "Renew" }
    local book = Book(LEVEL_20_PRIEST)
    assert.equal(6074, ns.ResolveSpellID(book, latest))

    ns.AddKnownSpell(book, "Renew", "Rank 3", 6075)
    assert.equal(6075, ns.ResolveSpellID(book, latest))
  end)

  it("keeps a chosen rank after training a higher one", function()
    local fixed = { action = "spell", spell = "Renew", rank = 1 }
    local book = Book(LEVEL_20_PRIEST)
    ns.AddKnownSpell(book, "Renew", "Rank 3", 6075)
    assert.equal(139, ns.ResolveSpellID(book, fixed))
  end)

  it("casts nothing for a spell or rank the character doesn't know", function()
    local book = Book(LEVEL_20_PRIEST)
    assert.is_nil(ns.ResolveSpellID(book, { action = "spell", spell = "Flash Heal" }))
    assert.is_nil(ns.ResolveSpellID(book, { action = "spell", spell = "Renew", rank = 5 }))
    assert.is_nil(ns.ClickAction(book, { action = "spell", spell = "Flash Heal" }))
  end)

  it("turns Target, Focus and Menu into their secure click types", function()
    local book = Book({})
    assert.equal("target", ns.ClickAction(book, { action = "target" }))
    assert.equal("focus", ns.ClickAction(book, { action = "focus" }))
    assert.equal("togglemenu", ns.ClickAction(book, { action = "menu" }))
    assert.is_nil(ns.ClickAction(book, nil))
  end)
end)

describe("the starter set", function()
  local FLASH_HEAL_TO_RANK_7 = {
    { "Flash Heal", "Rank 1", 2061 }, { "Flash Heal", "Rank 2", 9472 }, { "Flash Heal", "Rank 3", 9473 },
    { "Flash Heal", "Rank 7", 10917 },
  }

  it("matches a Holy Priest's HealBot setup, with Flash Heal Rank 1 on Shift + Left", function()
    local spells = {
      { "Lesser Heal", "Rank 3", 2053 }, { "Heal", "Rank 4", 6064 }, { "Greater Heal", "Rank 5", 25314 },
      { "Renew", "Rank 10", 25315 }, { "Prayer of Mending", "Rank 1", 401859 },
      { "Prayer of Healing", "Rank 5", 25316 }, { "Contingency Plan", "Rank 2", 1277634 },
      { "Cure Disease", "", 528 }, { "Abolish Disease", "", 552 }, { "Dispel Magic", "Rank 2", 988 },
    }
    for _, spell in ipairs(FLASH_HEAL_TO_RANK_7) do spells[#spells + 1] = spell end
    assert.same({
      ["1"] = { action = "spell", spell = "Flash Heal" },
      ["2"] = { action = "spell", spell = "Prayer of Mending" },
      ["3"] = { action = "spell", spell = "Greater Heal" },
      ["4"] = { action = "spell", spell = "Renew" },
      ["5"] = { action = "spell", spell = "Abolish Disease" },
      ["shift-1"] = { action = "spell", spell = "Flash Heal", rank = 1 },
      ["shift-2"] = { action = "spell", spell = "Prayer of Healing" },
      ["shift-3"] = { action = "spell", spell = "Contingency Plan" },
      ["shift-5"] = { action = "spell", spell = "Dispel Magic" },
      ["ctrl-1"] = { action = "target" },
      ["ctrl-2"] = { action = "menu" },
    }, ns.StarterBindings(Book(spells)))
  end)

  it("casts Latest rank on Shift + Left when Flash Heal Rank 1 isn't known", function()
    local bindings = ns.StarterBindings(Book({ { "Flash Heal", "Rank 2", 9472 }, { "Flash Heal", "Rank 3", 9473 } }))
    assert.same({ action = "spell", spell = "Flash Heal" }, bindings["shift-1"])
  end)

  it("binds what a low-level Priest knows, falling back to Heal and Cure Disease", function()
    assert.same({
      ["3"] = { action = "spell", spell = "Heal" },
      ["4"] = { action = "spell", spell = "Renew" },
      ["5"] = { action = "spell", spell = "Cure Disease" },
      ["shift-5"] = { action = "spell", spell = "Dispel Magic" },
      ["ctrl-1"] = { action = "target" },
      ["ctrl-2"] = { action = "menu" },
    }, ns.StarterBindings(Book(LEVEL_20_PRIEST)))
  end)

  it("keeps only the actions when no starter spell is known", function()
    assert.same({
      ["ctrl-1"] = { action = "target" },
      ["ctrl-2"] = { action = "menu" },
    }, ns.StarterBindings(Book({ { "Mind Vision", "Rank 1", 2096 } })))
  end)
end)

describe("binding storage", function()
  local book = Book(LEVEL_20_PRIEST)

  local function Renew(rank) return { action = "spell", spell = "Renew", rank = rank } end

  -- A login: the clicks saved by an earlier version or session, then the spellbook read
  local function LogIn(charDB, group, loginBook)
    ns.MigrateBindings(charDB)
    ns.EnsureBindings(charDB, group or 1, loginBook or book)
    return charDB
  end

  it("shares the starter set on a character's first load", function()
    assert.same({ version = 1, prayerWhen = "three", clicksPerSpec = false, bindings = ns.StarterBindings(book) },
      LogIn(ns.ApplyDefaults(nil, ns.CHARACTER_DEFAULTS)))
  end)

  it("waits for the spellbook before filling in the starter set", function()
    local charDB = LogIn({}, 1, Book({}))
    assert.same({ clicksPerSpec = false }, charDB)
    assert.same({ clicksPerSpec = false, bindings = ns.StarterBindings(book) }, LogIn(charDB))
    assert.same({ clicksPerSpec = false, bindings = ns.StarterBindings(book) }, LogIn({ bindingsBySpec = {} }))
  end)

  -- Every migration keeps saved clicks, whether or not the spellbook has been read
  for name, loginBook in pairs({ ["the spellbook read"] = book, ["an unread spellbook"] = Book({}) }) do
    describe("migrating with " .. name, function()
      it("keeps sets that differ separate", function()
        for _, sets in ipairs({
          { { ["1"] = Renew() }, { ["1"] = Renew(1) } },
          { { ["1"] = Renew() }, { ["1"] = { action = "spell", spell = "Heal" } } },
          { { ["1"] = { action = "menu" } }, { ["1"] = { action = "target" } } },
          { { ["1"] = Renew() }, { ["1"] = Renew(), ["2"] = Renew() } },
          { { ["1"] = Renew(), ["2"] = Renew() }, { ["1"] = Renew() } },
          { {}, { ["1"] = Renew() } },
        }) do
          local charDB = LogIn({ bindingsBySpec = { sets[1], sets[2] } }, 1, loginBook)
          assert.same({ clicksPerSpec = true, bindingsBySpec = sets }, charDB)
        end
      end)

      it("shares sets that are equal", function()
        assert.same({ clicksPerSpec = false, bindings = { ["1"] = Renew(1), ["2"] = { action = "menu" } } }, LogIn({
          bindingsBySpec = {
            { ["1"] = Renew(1), ["2"] = { action = "menu" } }, { ["2"] = { action = "menu" }, ["1"] = Renew(1) },
          },
        }, 1, loginBook))
      end)

      it("shares the only set, whichever spec it was for and whichever is active", function()
        for _, saved in ipairs({ { ["1"] = Renew(1) }, {} }) do
          for group = 1, 2 do
            for active = 1, 2 do
              assert.same({ clicksPerSpec = false, bindings = saved },
                LogIn({ bindingsBySpec = { [group] = saved } }, active, loginBook))
            end
          end
        end
      end)

      it("shares the single set saved before specs, even an empty one", function()
        for _, saved in ipairs({ { ["ctrl-1"] = { action = "target" } }, {} }) do
          assert.same({ clicksPerSpec = false, bindings = saved }, LogIn({ bindings = saved }, 2, loginBook))
        end
      end)
    end)
  end

  it("keeps the clicks an older version, run since, moved back to a spec", function()
    assert.same({ clicksPerSpec = false, bindings = { ["1"] = Renew(1) } },
      LogIn({ clicksPerSpec = false, bindingsBySpec = { { ["1"] = Renew(1) } } }))
  end)

  it("gives each spec its own copy of the shared clicks, kept separate at the next login", function()
    local charDB = { clicksPerSpec = false, bindings = { ["1"] = Renew(1), ["2"] = { action = "target" } } }
    ns.SeparateBindings(charDB)
    local clicks = { ["1"] = Renew(1), ["2"] = { action = "target" } }
    assert.same({ clicksPerSpec = true, bindingsBySpec = { clicks, clicks } }, LogIn(charDB))

    local first, second = charDB.bindingsBySpec[1], charDB.bindingsBySpec[2]
    assert.are_not.equal(first, second)
    assert.are_not.equal(first["1"], second["1"])
  end)

  it("still fills in the starter set when separated before the spellbook was read", function()
    local charDB = LogIn({}, 1, Book({}))
    ns.SeparateBindings(charDB)
    LogIn(charDB, 1)
    LogIn(charDB, 2)
    assert.same({ ns.StarterBindings(book), ns.StarterBindings(book) }, charDB.bindingsBySpec)
  end)

  it("shares one spec's clicks, dropping the other's", function()
    local charDB = { clicksPerSpec = true, bindingsBySpec = { { ["1"] = Renew(1) }, { ["1"] = Renew(2) } } }
    ns.ShareBindings(charDB, 2)
    assert.same({ clicksPerSpec = false, bindings = { ["1"] = Renew(2) } }, charDB)
  end)
end)

describe("the active spec", function()
  it("is the game's active spec group", function()
    assert.equal(2, ns.ReadSpecGroup({ GetActiveSpecGroup = function() return 2 end }))
  end)

  it("is spec 1 when the game doesn't say", function()
    assert.equal(1, ns.ReadSpecGroup(nil))
    assert.equal(1, ns.ReadSpecGroup({}))
    assert.equal(1, ns.ReadSpecGroup({ GetActiveSpecGroup = function() return nil end }))
  end)

  describe("main talent tree", function()
    local function Trees(discipline, holy, shadow)
      return {
        { name = "Discipline", points = discipline },
        { name = "Holy", points = holy },
        { name = "Shadow", points = shadow },
      }
    end

    it("is the tree with the most points", function()
      assert.equal("Holy", ns.MainTreeName(Trees(5, 31, 20), "Priest"))
      assert.equal("Discipline", ns.MainTreeName(Trees(31, 20, 0), "Priest"))
    end)

    it("is none when no points are spent or the top trees tie", function()
      assert.is_nil(ns.MainTreeName(Trees(0, 0, 0), "Priest"))
      assert.is_nil(ns.MainTreeName(Trees(20, 31, 31), "Priest"))
      assert.is_nil(ns.MainTreeName({}, "Priest"))
    end)

    it("is never the class name", function()
      assert.is_nil(ns.MainTreeName({ { name = "Priest", points = 31 }, { name = "Holy", points = 5 } }, "Priest"))
    end)
  end)

  it("names each spec by its main tree, by number without one, and by both when they match", function()
    assert.same({ "Holy", "Discipline" }, ns.SpecNames("Holy", "Discipline"))
    assert.same({ "Spec 1", "Holy" }, ns.SpecNames(nil, "Holy"))
    assert.same({ "Holy", "Spec 2" }, ns.SpecNames("Holy", nil))
    assert.same({ "Spec 1", "Spec 2" }, ns.SpecNames(nil, nil))
    assert.same({ "Holy (spec 1)", "Holy (spec 2)" }, ns.SpecNames("Holy", "Holy"))
  end)
end)

describe("the cure warning", function()
  local book = Book({ { "Cure Disease", "", 528 }, { "Abolish Disease", "", 552 }, { "Dispel Magic", "Rank 1", 527 } })

  it("is quiet when every known cure has a click", function()
    local bindings = {
      ["5"] = { action = "spell", spell = "Abolish Disease" },
      ["alt-5"] = { action = "spell", spell = "Cure Disease" },
      ["shift-5"] = { action = "spell", spell = "Dispel Magic", rank = 1 },
    }
    assert.same({}, ns.UncoveredCures(book, bindings))
    assert.equal("", ns.UncoveredCuresWarning({}))
  end)

  it("names Cure Disease even when Abolish Disease has a click", function()
    local bindings = {
      ["5"] = { action = "spell", spell = "Abolish Disease" },
      ["shift-5"] = { action = "spell", spell = "Dispel Magic", rank = 1 },
    }
    assert.same({ "Cure Disease" }, ns.UncoveredCures(book, bindings))
  end)

  it("names each known cure with no click", function()
    local cures = ns.UncoveredCures(book, { ["1"] = { action = "target" } })
    assert.same({ "Abolish Disease", "Cure Disease", "Dispel Magic" }, cures)
    assert.equal("You know Dispel Magic but no click casts it.", ns.UncoveredCuresWarning({ "Dispel Magic" }))
  end)

  it("ignores cures the character doesn't know", function()
    assert.same({}, ns.UncoveredCures(Book(LEVEL_20_PRIEST), ns.StarterBindings(Book(LEVEL_20_PRIEST))))
  end)
end)

describe("cure labels", function()
  local book = Book(LEVEL_20_PRIEST)

  it("names the click that casts each type's cure", function()
    assert.same({ Disease = "5", Magic = "S5" }, ns.CureLabels(book, ns.StarterBindings(book)))
    assert.same({ Disease = "CL", Magic = "AR" }, ns.CureLabels(book, {
      ["ctrl-1"] = { action = "spell", spell = "Cure Disease" },
      ["alt-2"] = { action = "spell", spell = "Dispel Magic", rank = 1 },
    }))
  end)

  it("takes the first click in bindings-screen order when a cure has several", function()
    local labels = ns.CureLabels(book, {
      ["ctrl-1"] = { action = "spell", spell = "Dispel Magic" },
      ["shift-4"] = { action = "spell", spell = "Dispel Magic" },
    })
    assert.equal("S4", labels.Magic)
  end)

  it("shows no label for a type whose cure has no click, or one that can't cast", function()
    local labels = ns.CureLabels(book, {
      ["5"] = { action = "spell", spell = "Abolish Disease" },
      ["shift-5"] = { action = "spell", spell = "Dispel Magic", rank = 2 },
      ["1"] = { action = "target" },
    })
    assert.same({ Disease = "", Magic = "" }, labels)
  end)
end)

describe("tab counts", function()
  it("counts the clicks bound on one modifier's tab", function()
    local bindings = ns.StarterBindings(Book(LEVEL_20_PRIEST))
    assert.equal(3, ns.CountBound(bindings, ""))
    assert.equal(1, ns.CountBound(bindings, "shift-"))
    assert.equal(2, ns.CountBound(bindings, "ctrl-"))
    assert.equal(0, ns.CountBound(bindings, "alt-"))
  end)
end)

describe("the click tooltip", function()
  local function Labels(groups)
    local labels = {}
    for _, group in ipairs(groups) do labels[#labels + 1] = group.modifier.label end
    return labels
  end

  it("groups the bound clicks by modifier, in button order, leaving out empty groups", function()
    local groups = ns.ClickTooltipGroups(Book(LEVEL_20_PRIEST), {
      ["alt-1"] = { action = "spell", spell = "Renew" },
      ["4"] = { action = "spell", spell = "Renew" },
      ["2"] = { action = "target" },
      ["5"] = { action = "spell", spell = "Cure Disease" },
    })
    assert.same({ "Plain", "Alt" }, Labels(groups))
    assert.same({
      { button = "Right", text = "Target", rank = "" },
      { button = "Button 4", text = "Renew", rank = "Rank 2 (latest)", spellID = 6074 },
      { button = "Button 5", text = "Cure Disease", rank = "", spellID = 528 },
    }, groups[1].rows)
  end)

  it("names the rank each click casts, and Menu and Focus without one", function()
    local rows = ns.ClickTooltipGroups(Book(LEVEL_20_PRIEST), {
      ["shift-1"] = { action = "spell", spell = "Renew", rank = 1 },
      ["shift-2"] = { action = "menu" },
      ["shift-3"] = { action = "focus" },
    })[1].rows
    assert.same({ button = "Left", text = "Renew", rank = "Rank 1", spellID = 139 }, rows[1])
    assert.same({ button = "Right", text = "Menu", rank = "" }, rows[2])
    assert.same({ button = "Middle", text = "Focus", rank = "" }, rows[3])
  end)

  it("says a spell or rank the character doesn't know is not known, with no icon", function()
    local rows = ns.ClickTooltipGroups(Book(LEVEL_20_PRIEST), {
      ["1"] = { action = "spell", spell = "Flash Heal" },
      ["2"] = { action = "spell", spell = "Renew", rank = 5 },
    })[1].rows
    assert.same({ button = "Left", text = "Flash Heal", rank = "Not known" }, rows[1])
    assert.same({ button = "Right", text = "Renew", rank = "Not known" }, rows[2])
  end)

  it("shows nothing for no bindings", function()
    assert.same({}, ns.ClickTooltipGroups(Book(LEVEL_20_PRIEST), {}))
  end)

  it("highlights the group of the one modifier held, Plain with none, nothing with several", function()
    assert.equal("", ns.HeldModifierPrefix(false, false, false))
    assert.equal("shift-", ns.HeldModifierPrefix(true, false, false))
    assert.equal("ctrl-", ns.HeldModifierPrefix(false, true, false))
    assert.equal("alt-", ns.HeldModifierPrefix(false, false, true))
    assert.is_nil(ns.HeldModifierPrefix(true, true, false))
  end)

  it("sits right of the display when it fits, otherwise on the roomier side", function()
    assert.equal("right", ns.ClickTooltipSide(40, 600, 300, 1920))
    assert.equal("left", ns.ClickTooltipSide(1000, 1700, 300, 1920))
    assert.equal("right", ns.ClickTooltipSide(100, 1700, 300, 1920))
  end)

  it("says who it is under the name: level and class, then the zone when known", function()
    assert.same({ "Level 60 Warrior", "Molten Core" }, { ns.ClickTooltipInfo(60, "Warrior", "Molten Core") })
    assert.same({ "Level 60 Warrior" }, { ns.ClickTooltipInfo(60, "Warrior", nil) })
    assert.same({ "Level 60 Warrior" }, { ns.ClickTooltipInfo(60, "Warrior", "") })
  end)

  it("ends the class line with the role, and adds none without a line or a role", function()
    assert.same({ "Level 60 Warrior · Tank" }, { ns.ClickTooltipInfo(60, "Warrior", nil, "TANK") })
    assert.same({ "Level 60 Priest · Healer" }, { ns.ClickTooltipInfo(60, "Priest", nil, "HEALER") })
    assert.same({ "Level 60 Rogue · DPS" }, { ns.ClickTooltipInfo(60, "Rogue", nil, "DAMAGER") })
    assert.same({ "Level 60 Rogue" }, { ns.ClickTooltipInfo(60, "Rogue", nil, nil) })
    assert.same({ nil, "Molten Core" }, { ns.ClickTooltipInfo(-1, nil, "Molten Core", "TANK") })
  end)

  it("reads a role from the one assigned, the Main Tank mark counting as tank", function()
    assert.equal("TANK", ns.GroupRole("TANK", nil))
    assert.equal("HEALER", ns.GroupRole("HEALER", "MAINASSIST"))
    assert.equal("DAMAGER", ns.GroupRole("DAMAGER", nil))
    assert.equal("TANK", ns.GroupRole("DAMAGER", "MAINTANK"))
    assert.is_nil(ns.GroupRole("NONE", nil))
    assert.is_nil(ns.GroupRole(nil, nil))
    assert.same({ "T", "H" }, { ns.RoleTag("TANK"), ns.RoleTag("HEALER") })
    assert.is_nil(ns.RoleTag("DAMAGER"))
  end)

  it("shows ?? for a level the game hides, and only the level without a class", function()
    assert.same({ "Level ?? Warrior" }, { ns.ClickTooltipInfo(-1, "Warrior", nil) })
    assert.same({ "Level ?? Warrior" }, { ns.ClickTooltipInfo(nil, "Warrior", nil) })
    assert.same({ "Level 58", "Molten Core" }, { ns.ClickTooltipInfo(58, nil, "Molten Core") })
    assert.same({ nil, "Molten Core" }, { ns.ClickTooltipInfo(-1, nil, "Molten Core") })
  end)

  it("anchors at the default tooltip spot's corner, or the corner its offsets lean toward", function()
    assert.equal("BOTTOMRIGHT", ns.DefaultTooltipCorner("BOTTOMRIGHT", -9, 85))
    assert.equal("TOPLEFT", ns.DefaultTooltipCorner("TOP", -20, -40))
    assert.equal("BOTTOMRIGHT", ns.DefaultTooltipCorner("RIGHT", -20, -40))
    assert.equal("TOPRIGHT", ns.DefaultTooltipCorner("CENTER", 300, 200))
  end)
end)
