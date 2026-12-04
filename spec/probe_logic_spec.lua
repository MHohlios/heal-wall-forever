-- HealWallProbe's pure rules: result recording, pending tests and the trait match
local function LoadLogic()
  local ns = {}
  assert(loadfile("HealWallProbe/Logic.lua"))("HealWallProbe", ns)
  return ns
end

describe("HealWallProbe", function()
  local ns, db
  before_each(function()
    ns = LoadLogic()
    db = ns.InitDB(nil)
  end)

  describe("recording a result", function()
    it("keeps the latest result and logs every one", function()
      ns.Record(db, "roles_assigned", "no", { roles = "NONE" }, 100)
      ns.Record(db, "roles_assigned", "yes", { roles = "TANK,NONE" }, 200)

      assert.same({ test = "roles_assigned", result = "yes", at = 200, evidence = { roles = "TANK,NONE" } },
        db.results.roles_assigned)
      assert.equal(2, #db.log)
    end)

    it("keeps a dispellable-filter 'no' when a later observation says 'yes'", function()
      ns.Record(db, "raid_only_dispellable", "no", { spellId = 1 }, 100)
      ns.Record(db, "raid_only_dispellable", "yes", { spellId = 2 }, 200)

      assert.equal(100, db.results.raid_only_dispellable.at)
      assert.equal(2, #db.log)
    end)

    it("keeps a container build failure when a later session builds cleanly", function()
      ns.Record(db, "containers_built", "no", { errors = { "pom: boom" } }, 100)
      local nextSession = ns.InitDB(db)
      ns.Record(nextSession, "containers_built", "yes", { errors = {} }, 200)

      assert.same({ "pom: boom" }, nextSession.results.containers_built.evidence.errors)
    end)

    it("keeps a roles 'yes' when a later group has no roles", function()
      ns.Record(db, "roles_assigned", "yes", { roles = "TANK,NONE" }, 100)
      ns.Record(db, "roles_assigned", "no", { roles = "NONE,NONE" }, 200)

      assert.equal("yes", db.results.roles_assigned.result)
    end)

    it("keeps a role-sort failure when a later group happens to show in order", function()
      ns.Record(db, "roles_sort", "no", { shownOrder = "HEALER,TANK" }, 100)
      ns.Record(db, "roles_sort", "yes", { shownOrder = "HEALER,DAMAGER" }, 200)

      assert.equal("no", db.results.roles_sort.result)
    end)

    it("drops the oldest log entries past the limit", function()
      ns.LOG_LIMIT = 3
      for at = 1, 5 do ns.Record(db, "campfire", "observed", {}, at) end
      assert.equal(3, #db.log)
      assert.equal(3, db.log[1].at)
    end)

    it("refuses an unknown test or result", function()
      assert.has_error(function() ns.Record(db, "nope", "yes", {}, 1) end)
      assert.has_error(function() ns.Record(db, "campfire", "maybe", {}, 1) end)
    end)
  end)

  it("keeps results saved from an earlier session and marks every other test pending", function()
    local saved = ns.InitDB({ results = { campfire = { result = "observed" } } })
    assert.equal("observed", saved.results.campfire.result)
    for _, test in ipairs(ns.TESTS) do
      if test.id ~= "campfire" then assert.equal("pending", saved.results[test.id].result) end
    end
  end)

  it("lists the tests still without a result", function()
    ns.Record(db, "campfire", "observed", {}, 1)
    local pending = ns.PendingTests(db)
    assert.equal(#ns.TESTS - 1, #pending)
    for _, test in ipairs(pending) do assert.not_equal("campfire", test.id) end
  end)

  describe("choosing checklist tests", function()
    it("asks only about what the fight touched", function()
      for _, test in ipairs(ns.VisualTestsFor({ renew = true })) do assert.equal("renew", test.signal) end
      assert.same({}, ns.VisualTestsFor({}))
    end)

    it("asks about every visual test when the fight's signals were unreadable", function()
      local visual = 0
      for _, test in ipairs(ns.TESTS) do
        if test.kind == "visual" then visual = visual + 1 end
      end
      assert.equal(visual, #ns.VisualTestsFor({ unknown = true }))
    end)
  end)

  describe("the Weakened Soul trait match", function()
    local function Aura(overrides)
      local aura = { duration = 15, isFromPlayerOrPlayerPet = true }
      for key, value in pairs(overrides or {}) do aura[key] = value end
      return aura
    end

    it("matches my own short debuff with no dispel type", function()
      assert.is_true(ns.MatchesWeakenedSoulTraits(Aura()))
    end)

    it("rejects every dispel type the trait container excludes, including Bleed and Enrage", function()
      for dispelType in pairs(ns.WEAKENED_SOUL_EXCLUDED_DISPEL_TYPES) do
        assert.is_false(ns.MatchesWeakenedSoulTraits(Aura({ dispelName = dispelType })), dispelType)
      end
      assert.is_true(ns.WEAKENED_SOUL_EXCLUDED_DISPEL_TYPES.Bleed)
    end)

    it("rejects a longer or permanent debuff", function()
      assert.is_false(ns.MatchesWeakenedSoulTraits(Aura({ duration = 16 })))
      assert.is_false(ns.MatchesWeakenedSoulTraits(Aura({ duration = 0 })))
    end)

    it("rejects another caster's debuff, such as another Priest's Weakened Soul", function()
      assert.is_false(ns.MatchesWeakenedSoulTraits(Aura({ isFromPlayerOrPlayerPet = false })))
    end)

    it("rejects boss and role debuffs", function()
      assert.is_false(ns.MatchesWeakenedSoulTraits(Aura({ isBossAura = true })))
      assert.is_false(ns.MatchesWeakenedSoulTraits(Aura({ isHealerRoleAura = true })))
    end)
  end)

  describe("role order", function()
    it("accepts tanks, then healers, then damage, then unset", function()
      assert.is_true(ns.RolesInOrder({ "TANK", "HEALER", "DAMAGER", "DAMAGER", "NONE" }))
    end)

    it("rejects a healer above a tank", function()
      assert.is_false(ns.RolesInOrder({ "HEALER", "TANK" }))
    end)

    it("tells whether anyone has a role", function()
      assert.is_false(ns.AnyRoleAssigned({ "NONE", "NONE" }))
      assert.is_true(ns.AnyRoleAssigned({ "NONE", "HEALER" }))
    end)
  end)

  it("names the signal a cast raises", function()
    assert.equal("pom", ns.SignalForCast(ns.SPELL.PRAYER_OF_MENDING_CAST))
    assert.equal("renew", ns.SignalForCast(25315))
    assert.equal("shield", ns.SignalForCast(10901))
    assert.is_nil(ns.SignalForCast(2061))
  end)

  it("names the signal an aura raises, whoever cast it", function()
    assert.equal("pom", ns.SignalForAura(ns.SPELL.PRAYER_OF_MENDING_BUFF))
    assert.equal("shield", ns.SignalForAura(ns.SPELL.WEAKENED_SOUL))
    assert.equal("renew", ns.SignalForAura(139))
    assert.is_nil(ns.SignalForAura(2061))
  end)

  it("journals each debuff once by spell ID and counts sightings", function()
    ns.NoteDebuff(db.debuffs, { spellId = 7, dispelType = "Disease" }, 10)
    ns.NoteDebuff(db.debuffs, { spellId = 7, dispelType = "Disease" }, 20)

    local entry = db.debuffs[7]
    assert.equal(2, entry.seen)
    assert.equal(10, entry.firstSeen)
    assert.equal(20, entry.lastSeen)
    assert.equal("Disease", entry.dispelType)
  end)

  it("names a secrecy level from the game's enum", function()
    assert.equal("NeverSecret", ns.SecrecyName(2, { Secret = 1, NeverSecret = 2 }))
    assert.equal("9", ns.SecrecyName(9, { Secret = 1 }))
  end)
end)
