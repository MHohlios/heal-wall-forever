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

  it("turns Target and Menu into their secure click types", function()
    local book = Book({})
    assert.equal("target", ns.ClickAction(book, { action = "target" }))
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
  it("fills in the starter set on a character's first load", function()
    local charDB = ns.ApplyDefaults(nil, ns.CHARACTER_DEFAULTS)
    local bindings = ns.EnsureBindings(charDB, 1, Book(LEVEL_20_PRIEST))
    assert.equal("Heal", bindings["3"].spell)
    assert.equal(bindings, charDB.bindingsBySpec[1])
  end)

  it("waits for the spellbook before filling in the starter set", function()
    local charDB = {}
    assert.is_nil(ns.EnsureBindings(charDB, 1, Book({})))
    assert.same({}, charDB.bindingsBySpec)
  end)

  it("never auto-binds later spells into saved bindings, even an empty set", function()
    local charDB = { bindingsBySpec = { [1] = {} } }
    assert.same({}, ns.EnsureBindings(charDB, 1, Book(LEVEL_20_PRIEST)))
  end)

  it("moves bindings saved before specs to the active spec, and only there", function()
    local saved = { ["1"] = { action = "spell", spell = "Renew", rank = 1 } }
    local charDB = { version = 1, bindings = saved }
    assert.equal(saved, ns.EnsureBindings(charDB, 2, Book(LEVEL_20_PRIEST)))
    assert.is_nil(charDB.bindings)
    assert.same({ [2] = saved }, charDB.bindingsBySpec)

    ns.EnsureBindings(charDB, 1, Book(LEVEL_20_PRIEST))
    assert.equal(saved, charDB.bindingsBySpec[2])
  end)

  it("gives a spec it hasn't seen the starter set, keeping the other spec's bindings", function()
    local book = Book(LEVEL_20_PRIEST)
    local holy = { ["1"] = { action = "target" } }
    local charDB = { bindingsBySpec = { [2] = holy } }
    assert.same(ns.StarterBindings(book), ns.EnsureBindings(charDB, 1, book))
    assert.equal(holy, ns.EnsureBindings(charDB, 2, book))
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

  it("labels the bindings screen with the spec's main tree when the game names one", function()
    assert.equal("Clicks for Holy (spec 2)", ns.SpecLabel(2, "Holy"))
    assert.equal("Clicks for spec 1", ns.SpecLabel(1, nil))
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

  it("names the rank each click casts, and the menu without one", function()
    local rows = ns.ClickTooltipGroups(Book(LEVEL_20_PRIEST), {
      ["shift-1"] = { action = "spell", spell = "Renew", rank = 1 },
      ["shift-2"] = { action = "menu" },
    })[1].rows
    assert.same({ button = "Left", text = "Renew", rank = "Rank 1", spellID = 139 }, rows[1])
    assert.same({ button = "Right", text = "Menu", rank = "" }, rows[2])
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
end)
