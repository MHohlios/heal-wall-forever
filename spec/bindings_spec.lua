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
  it("binds each click's first known spell, all on Latest rank", function()
    assert.same({
      ["1"] = { action = "spell", spell = "Heal" },
      ["2"] = { action = "spell", spell = "Renew" },
      ["shift-1"] = { action = "spell", spell = "Power Word: Shield" },
      ["5"] = { action = "spell", spell = "Cure Disease" },
      ["shift-5"] = { action = "spell", spell = "Dispel Magic" },
      ["ctrl-1"] = { action = "target" },
      ["ctrl-2"] = { action = "menu" },
    }, ns.StarterBindings(Book(LEVEL_20_PRIEST)))
  end)

  it("prefers Flash Heal and Abolish Disease once known", function()
    local bindings = ns.StarterBindings(Book({
      { "Lesser Heal", "Rank 3", 2053 }, { "Flash Heal", "Rank 1", 2061 },
      { "Cure Disease", "", 528 }, { "Abolish Disease", "", 552 },
    }))
    assert.equal("Flash Heal", bindings["1"].spell)
    assert.equal("Abolish Disease", bindings["5"].spell)
  end)

  it("skips spells not yet known", function()
    local bindings = ns.StarterBindings(Book({ { "Lesser Heal", "Rank 1", 2050 } }))
    assert.same({
      ["1"] = { action = "spell", spell = "Lesser Heal" },
      ["ctrl-1"] = { action = "target" },
      ["ctrl-2"] = { action = "menu" },
    }, bindings)
  end)
end)

describe("binding storage", function()
  it("fills in the starter set on a character's first load", function()
    local charDB = ns.ApplyDefaults(nil, ns.CHARACTER_DEFAULTS)
    assert.is_nil(charDB.bindings)
    ns.EnsureBindings(charDB, Book(LEVEL_20_PRIEST))
    assert.equal("Heal", charDB.bindings["1"].spell)
  end)

  it("waits for the spellbook before filling in the starter set", function()
    local charDB = {}
    ns.EnsureBindings(charDB, Book({}))
    assert.is_nil(charDB.bindings)
  end)

  it("never auto-binds later spells into saved bindings, even an empty set", function()
    local charDB = { bindings = {} }
    ns.EnsureBindings(charDB, Book(LEVEL_20_PRIEST))
    assert.same({}, charDB.bindings)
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
    assert.equal(2, ns.CountBound(bindings, "shift-"))
    assert.equal(2, ns.CountBound(bindings, "ctrl-"))
    assert.equal(0, ns.CountBound(bindings, "alt-"))
  end)
end)
