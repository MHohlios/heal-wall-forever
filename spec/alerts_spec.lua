-- The spells an alert can watch, and the sounds it can play
local ns = {}
assert(loadfile("Alerts.lua"))("HealWall", ns)

describe("the alert spells", function()
  it("each wait longer than the global cooldown, at every rank, one spell to a rank", function()
    local seen = {}
    for _, spell in ipairs(ns.ALERT_SPELLS) do
      assert.is_true(#spell.ranks > 0, spell.name)
      for _, spellID in ipairs(spell.ranks) do
        assert.is_true(spell.cooldowns[spellID] > 1.5, spell.name)
        assert.is_nil(seen[spellID], spell.name)
        seen[spellID] = true
        assert.equal(spell, ns.ALERT_SPELL_OF_RANK[spellID])
      end
      assert.equal(spell, ns.ALERT_SPELL_NAMED[spell.name])
    end
  end)

  it("knows Prayer of Mending's three ranks and 10 seconds, and Shadow Word: Death's longer later ranks", function()
    local mending = ns.ALERT_SPELL_NAMED["Prayer of Mending"]
    assert.same({ 401859, 1240826, 1240827 }, mending.ranks)
    assert.same({ [401859] = 10, [1240826] = 10, [1240827] = 10 }, mending.cooldowns)
    local death = ns.ALERT_SPELL_NAMED["Shadow Word: Death"]
    assert.equal(12, death.cooldowns[401955])
    assert.equal(18, death.cooldowns[1309636])
  end)

  it("lists the spells I know a rank of, and offers a new row the first not yet watched", function()
    local known = ns.KnownAlertSpells(function(spellID) return spellID == 10947 or spellID == 401859 end)
    assert.same({ "Mind Blast", "Prayer of Mending" }, { known[1].name, known[2].name })
    assert.equal("Prayer of Mending", ns.NextAlertSpell({ { spell = "Mind Blast" } }, known).name)
    assert.is_nil(ns.NextAlertSpell({ { spell = "Mind Blast" }, { spell = "Prayer of Mending" } }, known))
  end)

  it("plays one of a few game sounds, a new alert's being the chime", function()
    assert.same({ chime = 18019, raidWarning = 8959, readyCheck = 8960, alarm = 12889 }, ns.ALERT_SOUND_KITS)
    assert.equal("chime", ns.NEW_ALERT_SOUND)
  end)
end)
