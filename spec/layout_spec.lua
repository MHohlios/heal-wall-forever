local addon = require("spec.helpers.addon")

describe("group display layout", function()
  local ns
  before_each(function() ns = addon.Load() end)

  describe("mana bar", function()
    it("is shown for mana users, including Druids in every form", function()
      assert.is_true(ns.ShowsManaBar("PRIEST"))
      assert.is_true(ns.ShowsManaBar("DRUID"))
    end)

    it("is left out for Warriors and Rogues", function()
      assert.is_false(ns.ShowsManaBar("WARRIOR"))
      assert.is_false(ns.ShowsManaBar("ROGUE"))
    end)

    it("splits the bar 90/10 by height, or gives health all of it", function()
      assert.same({ 36, 4 }, { ns.BarHeights(40, true) })
      assert.same({ 40, 0 }, { ns.BarHeights(40, false) })
    end)
  end)

  describe("unit status", function()
    it("marks offline first, then ghost, then dead", function()
      assert.equal("Offline", ns.UnitStatus(false, true, true))
      assert.equal("Ghost", ns.UnitStatus(true, true, true))
      assert.equal("Dead", ns.UnitStatus(true, true, false))
    end)

    it("has no label for a living, connected player", function()
      assert.is_nil(ns.UnitStatus(true, false, false))
    end)
  end)

  describe("group headers", function()
    it("sort each column tanks, healers, then everyone else", function()
      local attributes = ns.HeaderAttributes(3)
      assert.equal("3", attributes.groupFilter)
      assert.equal("ASSIGNEDROLE", attributes.groupBy)
      assert.equal("TANK,HEALER,DAMAGER,NONE", attributes.groupingOrder)
      assert.equal(5, attributes.unitsPerColumn)
    end)

    it("show the party and the player alone in group 1 only", function()
      local first, second = ns.HeaderAttributes(1), ns.HeaderAttributes(2)
      assert.is_true(first.showParty and first.showSolo and first.showPlayer and first.showRaid)
      assert.is_false(second.showParty or second.showSolo or second.showPlayer)
      assert.is_true(second.showRaid)
    end)
  end)

  it("keeps the frame's corner in place when the scale changes", function()
    assert.equal(50, ns.RescaledOffset(100, 1, 2))
    assert.equal(150, ns.RescaledOffset(100, 1.5, 1))
  end)
end)

describe("changes in combat", function()
  local ns, fire
  before_each(function() ns, fire = addon.Load() end)

  it("run at once out of combat", function()
    local ran = false
    ns.WhenOutOfCombat("scale", function() ran = true end)
    assert.is_true(ran)
  end)

  it("wait for combat to end, keeping only the latest change of each kind", function()
    local applied = {}
    addon.inCombat = true
    ns.WhenOutOfCombat("scale", function() applied[#applied + 1] = "scale 1.2" end)
    ns.WhenOutOfCombat("scale", function() applied[#applied + 1] = "scale 1.5" end)
    assert.same({}, applied)

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.same({ "scale 1.5" }, applied)

    fire("PLAYER_REGEN_ENABLED")
    assert.same({ "scale 1.5" }, applied)
  end)
end)
