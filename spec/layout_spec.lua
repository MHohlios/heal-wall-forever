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
      assert.same({ 18, 2 }, { ns.BarHeights(20, true) })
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
    it("sort each column tanks, healers, then everyone else, big or compact", function()
      for _, kind in ipairs({ "mine", "big", "compact" }) do
        local attributes = ns.HeaderAttributes(3, kind)
        assert.equal("3", attributes.groupFilter)
        assert.equal("ASSIGNEDROLE", attributes.groupBy)
        assert.equal("TANK,HEALER,DAMAGER,NONE", attributes.groupingOrder)
        assert.equal(5, attributes.unitsPerColumn)
      end
    end)

    it("make player and pet bars secure action buttons, whose clicks Click Casting can't drop", function()
      assert.equal("SecureActionButtonTemplate", ns.HeaderAttributes(3, "mine").template)
      assert.equal("SecureActionButtonTemplate", ns.PetHeaderAttributes(3, "mine").template)
    end)

    it("make my group's and big bars 130 by 40 and compact bars 66 by 20", function()
      assert.equal("self:SetWidth(130) self:SetHeight(40)", ns.HeaderAttributes(3, "mine").initialConfigFunction)
      assert.equal("self:SetWidth(130) self:SetHeight(40)", ns.HeaderAttributes(3, "big").initialConfigFunction)
      assert.equal("self:SetWidth(66) self:SetHeight(20)", ns.HeaderAttributes(3, "compact").initialConfigFunction)
    end)

    it("show the party and the player alone only in my group's column", function()
      local mine = ns.HeaderAttributes(1, "mine")
      assert.is_true(mine.showParty and mine.showSolo and mine.showPlayer and mine.showRaid)
      for _, kind in ipairs({ "big", "compact" }) do
        local other = ns.HeaderAttributes(2, kind)
        assert.is_false(other.showParty or other.showSolo or other.showPlayer)
        assert.is_true(other.showRaid)
      end
    end)
  end)

  describe("pet headers", function()
    it("show the same group's pets, in roster order, on half-height bars", function()
      local attributes = ns.PetHeaderAttributes(3, "mine")
      assert.equal("3", attributes.groupFilter)
      assert.is_nil(attributes.groupBy)
      assert.is_nil(attributes.groupingOrder)
      assert.equal(5, attributes.unitsPerColumn)
      assert.equal("self:SetWidth(130) self:SetHeight(20)", attributes.initialConfigFunction)
      assert.equal("self:SetWidth(130) self:SetHeight(20)", ns.PetHeaderAttributes(3, "big").initialConfigFunction)
      assert.equal("self:SetWidth(66) self:SetHeight(10)", ns.PetHeaderAttributes(3, "compact").initialConfigFunction)
    end)

    it("show the party's and the player's own pets only in my group's column", function()
      local mine = ns.PetHeaderAttributes(1, "mine")
      assert.is_true(mine.showParty and mine.showSolo and mine.showPlayer and mine.showRaid)
      for _, kind in ipairs({ "big", "compact" }) do
        local other = ns.PetHeaderAttributes(2, kind)
        assert.is_false(other.showParty or other.showSolo or other.showPlayer)
      end
    end)
  end)

  describe("compact columns", function()
    it("show the other seven groups in group-number order", function()
      assert.same({ 1, 2, 4, 5, 6, 7, 8 }, ns.CompactGroups(3))
      assert.same({ 2, 3, 4, 5, 6, 7, 8 }, ns.CompactGroups(1))
    end)

    it("sit four across, then the rest in a second row", function()
      assert.same({ 0, 0 }, { ns.CompactSlot(1) })
      assert.same({ 0, 3 }, { ns.CompactSlot(4) })
      assert.same({ 1, 0 }, { ns.CompactSlot(5) })
      assert.same({ 1, 2 }, { ns.CompactSlot(7) })
    end)

    it("start right of my 130-pixel column, 8 pixels out, then every 66 plus 3", function()
      assert.equal(138, ns.CompactColumnX(0, "right"))
      assert.equal(345, ns.CompactColumnX(3, "right"))
    end)

    it("mirror to the left of my column, the first place nearest it", function()
      assert.equal(-74, ns.CompactColumnX(0, "left"))
      assert.equal(-281, ns.CompactColumnX(3, "left"))
    end)
  end)

  describe("big columns", function()
    it("sit four to a row after my column, every 130 plus 8, the fourth starting the second row", function()
      assert.same({ 0, 138 }, { ns.BigSlot(1, "right") })
      assert.same({ 0, 414 }, { ns.BigSlot(3, "right") })
      assert.same({ 1, 0 }, { ns.BigSlot(4, "right") })
      assert.same({ 1, 414 }, { ns.BigSlot(7, "right") })
    end)

    it("mirror to the left of my column, the first nearest it", function()
      assert.same({ 0, -138 }, { ns.BigSlot(1, "left") })
      assert.same({ 0, -414 }, { ns.BigSlot(3, "left") })
      assert.same({ 1, 0 }, { ns.BigSlot(4, "left") })
      assert.same({ 1, -276 }, { ns.BigSlot(6, "left") })
    end)
  end)

  describe("small columns", function()
    it("sit four to a row after my compact column, every 66 plus 3, the fourth starting the second row", function()
      assert.same({ 0, 69 }, { ns.SmallSlot(1, "right") })
      assert.same({ 0, 207 }, { ns.SmallSlot(3, "right") })
      assert.same({ 1, 0 }, { ns.SmallSlot(4, "right") })
      assert.same({ 1, 207 }, { ns.SmallSlot(7, "right") })
    end)

    it("mirror to the left of my compact column, the first nearest it", function()
      assert.same({ 0, -69 }, { ns.SmallSlot(1, "left") })
      assert.same({ 0, -207 }, { ns.SmallSlot(3, "left") })
      assert.same({ 1, 0 }, { ns.SmallSlot(4, "left") })
      assert.same({ 1, -138 }, { ns.SmallSlot(6, "left") })
    end)
  end)

  describe("raid layout", function()
    it("keeps my group big and the others compact outside a raid, whatever the choices", function()
      assert.equal("mine", ns.RaidLayout(false, 5, "both", "all"))
      assert.equal("mine", ns.RaidLayout(false, 0, "both", "all"))
    end)

    it("takes the small raids' choice in a raid of up to 10 players", function()
      assert.equal("big", ns.RaidLayout(true, 10, "both", "mine"))
      assert.equal("big", ns.RaidLayout(true, 2, "both", "mine"))
      assert.equal("mine", ns.RaidLayout(true, 10, "mine", "all"))
    end)

    it("takes the bigger raids' choice past 10 players", function()
      assert.equal("big", ns.RaidLayout(true, 11, "mine", "all"))
      assert.equal("big", ns.RaidLayout(true, 40, "mine", "all"))
      assert.equal("mine", ns.RaidLayout(true, 11, "both", "mine"))
    end)

    it("makes every group small in a raid of either size that chooses it, but not outside a raid", function()
      assert.equal("small", ns.RaidLayout(true, 10, "small", "mine"))
      assert.equal("small", ns.RaidLayout(true, 40, "both", "small"))
      assert.equal("mine", ns.RaidLayout(true, 11, "small", "mine"))
      assert.equal("big", ns.RaidLayout(true, 10, "both", "small"))
      assert.equal("mine", ns.RaidLayout(false, 5, "small", "small"))
    end)
  end)

  it("labels my group with its number only in a raid", function()
    assert.equal("Group 3 (you)", ns.MyGroupLabel(3, true))
    assert.equal("", ns.MyGroupLabel(1, false))
  end)

  it("labels my compact group short, as the others, and as mine", function()
    assert.equal("G6 (you)", ns.MyCompactGroupLabel(6))
  end)

  describe("bar parts", function()
    local DEBUFF_MARKS = {
      "curableEdge", "debuffName", "loudCrowdControl", "loudBossOrRole", "loudPriority",
      "uncurableCrowdControl", "uncurablePriority", "uncurableCrowdControlName", "uncurablePriorityName",
    }
    local COMPACT_DEBUFF_MARKS = {
      "compactCurableEdge", "compactLoudCrowdControl", "compactLoudBossOrRole", "compactLoudPriority",
      "compactUncurableCrowdControl", "compactUncurablePriority",
    }
    local function With(spots, more)
      local all = { unpack(spots) }
      for _, spot in ipairs(more) do all[#all + 1] = spot end
      return all
    end

    it("give a Priest's player bar three debuffs and every aura spot", function()
      local parts = ns.BarParts(false, false, "PRIEST")
      assert.same({ 130, 40 }, { parts.width, parts.height })
      assert.equal(3, parts.maxDebuffs)
      assert.equal(14, parts.debuffIcon)
      assert.equal(10, parts.aggroSize)
      assert.same(With(DEBUFF_MARKS, { "renew", "weakenedSoul", "prayerOfMending" }), parts.spots)
    end)

    it("give a pet bar half the height, one debuff and only Prayer of Mending", function()
      local parts = ns.BarParts(true, false, "PRIEST")
      assert.same({ 130, 20 }, { parts.width, parts.height })
      assert.equal(1, parts.maxDebuffs)
      assert.same({ "prayerOfMending" }, parts.spots)
    end)

    it("give a compact bar one small debuff, a small aggro corner, thin edges and a priest's marks", function()
      local parts = ns.BarParts(false, true, "PRIEST")
      assert.same({ 66, 20 }, { parts.width, parts.height })
      assert.equal(1, parts.maxDebuffs)
      assert.equal(8, parts.debuffIcon)
      assert.equal(6, parts.aggroSize)
      assert.same(With(COMPACT_DEBUFF_MARKS, { "renewMark", "prayerOfMendingMark", "shieldMark", "weakenedSoulMark" }),
        parts.spots)

      local pet = ns.BarParts(true, true, "PRIEST")
      assert.same({ 66, 10 }, { pet.width, pet.height })
      assert.same({ "prayerOfMendingMark" }, pet.spots)
    end)

    it("leave out the Priest auras for other classes", function()
      assert.same(DEBUFF_MARKS, ns.BarParts(false, false, "MAGE").spots)
      assert.same({}, ns.BarParts(true, false, "MAGE").spots)
      assert.same(COMPACT_DEBUFF_MARKS, ns.BarParts(false, true, "MAGE").spots)
    end)
  end)

  it("finds a pet's owner from its unit", function()
    assert.equal("player", ns.PetOwnerUnit("pet"))
    assert.equal("party3", ns.PetOwnerUnit("partypet3"))
    assert.equal("raid12", ns.PetOwnerUnit("raidpet12"))
  end)

  it("mutes a class color 35% of the way to dark grey", function()
    local color = ns.MutedColor({ r = 0.78, g = 0.61, b = 0.43 })
    assert.near(0.5595, color.r, 1e-9)
    assert.near(0.449, color.g, 1e-9)
    assert.near(0.332, color.b, 1e-9)
  end)

  it("softens a pet's color a third of the way to grey", function()
    local color = ns.SofterColor({ r = 0.75, g = 0.5, b = 0 })
    assert.near(2 / 3, color.r, 1e-9)
    assert.near(0.5, color.g, 1e-9)
    assert.near(1 / 6, color.b, 1e-9)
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
