-- The aura rules, checked against debuffs and buffs the probe saw in game
local game = require("spec.helpers.auras")

local ns = {}
assert(loadfile("Auras.lua"))("HealWall", ns)
local rules = ns.AURA_RULES

local function Debuff(fields)
  local aura = { isHarmful = true, duration = 10, applications = 0, isBossAura = false, isRoleAura = false }
  for key, value in pairs(fields) do aura[key] = value end
  return aura
end

local HEX = Debuff({ dispelName = "Magic", duration = 10, curable = true, crowdControl = true })
local PLAGUE_CLOUD = Debuff({ dispelName = "Disease", duration = 240, curable = true })
local CURSE = Debuff({ dispelName = "Curse", duration = 30 })
local EARTHGRAB = Debuff({ duration = 5, crowdControl = true })
-- The campfire's debuff: no dispel type, an hour long, and the game called it a player's
local BOOSTED_REST = Debuff({ duration = 3600, castByMe = true })
local MY_WEAKENED_SOUL = Debuff({ spellId = 6788, duration = 15, castByMe = true })
-- The probe's false match: on a mage, cast by that mage, typeless and short
local ARCANE_BLAST = Debuff({ spellId = 400573, duration = 6.05, applications = 3 })

describe("curable debuffs (D1, D6)", function()
  local function Shown(aura) return game.Shows(rules.curableDebuffs, aura) end

  it("shows Magic and Disease debuffs I can cure", function()
    assert.is_true(Shown(HEX))
    assert.is_true(Shown(PLAGUE_CLOUD))
  end)

  it("never shows what I can't cure, including the campfire's debuff", function()
    assert.is_false(Shown(CURSE))
    assert.is_false(Shown(EARTHGRAB))
    assert.is_false(Shown(BOOSTED_REST))
  end)

  it("hides curable debuffs longer than 1 hour, and permanent ones", function()
    assert.is_true(Shown(Debuff({ dispelName = "Magic", duration = 3600, curable = true })))
    assert.is_false(Shown(Debuff({ dispelName = "Magic", duration = 3601, curable = true })))
    assert.is_false(Shown(Debuff({ dispelName = "Magic", duration = 0, curable = true })))
  end)
end)

describe("Loud debuffs (D7)", function()
  local function Loud(aura)
    return game.Shows(rules.loudCrowdControl, aura) or game.Shows(rules.loudBossOrRole, aura)
      or game.Shows(rules.loudPriority, aura)
  end

  it("is loud for curable crowd control", function()
    assert.is_true(Loud(HEX))
  end)

  it("is loud for curable boss and role debuffs", function()
    assert.is_true(Loud(Debuff({ dispelName = "Disease", curable = true, isBossAura = true })))
    assert.is_true(Loud(Debuff({ dispelName = "Magic", curable = true, isRoleAura = true })))
  end)

  it("stays quiet for other curable debuffs", function()
    assert.is_false(Loud(PLAGUE_CLOUD))
  end)

  it("is never loud for what I can't cure, or for long and permanent debuffs", function()
    assert.is_false(Loud(EARTHGRAB))
    assert.is_false(Loud(Debuff({ dispelName = "Curse", isBossAura = true })))
    assert.is_false(Loud(Debuff({ dispelName = "Magic", curable = true, crowdControl = true, duration = 0 })))
    assert.is_false(Loud(Debuff({ dispelName = "Magic", curable = true, isBossAura = true, duration = 3601 })))
  end)
end)

-- Fears a priest can't cure, and the game's own priority debuffs
local PSYCHIC_SCREAM = Debuff({ duration = 8, crowdControl = true })
local CURSED_SLEEP = Debuff({ dispelName = "Curse", duration = 10, crowdControl = true })
local PRIORITY_DISEASE = Debuff({ dispelName = "Disease", duration = 20, curable = true, isPriority = true })
local PRIORITY_CURSE = Debuff({ dispelName = "Curse", duration = 20, isPriority = true })

describe("priority debuffs (D11)", function()
  it("are Loud when I can cure them, and only then", function()
    assert.is_true(game.Shows(rules.loudPriority, PRIORITY_DISEASE))
    assert.is_false(game.Shows(rules.loudPriority, PRIORITY_CURSE))
    assert.is_false(game.Shows(rules.loudPriority, PLAGUE_CLOUD))
    assert.is_false(game.Shows(rules.loudPriority, Debuff({ dispelName = "Magic", curable = true, isPriority = true,
      duration = 0 })))
  end)

  it("are grey when I can't cure them, and never when I can", function()
    assert.is_true(game.Shows(rules.uncurablePriority, PRIORITY_CURSE))
    assert.is_false(game.Shows(rules.uncurablePriority, PRIORITY_DISEASE))
    assert.is_false(game.Shows(rules.uncurablePriority, CURSE))
    assert.is_false(game.Shows(rules.uncurablePriority, Debuff({ isPriority = true, duration = 3601 })))
  end)

  it("show once, as crowd control, when they are both", function()
    local feared = Debuff({ isPriority = true, crowdControl = true, duration = 8 })
    assert.is_true(game.Shows(rules.uncurableCrowdControl, feared))
    assert.is_false(game.Shows(rules.uncurablePriority, feared))
    assert.equal("HARMFUL|!RAID|!CROWD_CONTROL", rules.uncurablePriority.filter)
  end)
end)

describe("crowd control I can't cure (D9)", function()
  local function Grey(aura) return game.Shows(rules.uncurableCrowdControl, aura) end

  it("is grey for fears and other crowd control, with or without a dispel type", function()
    assert.is_true(Grey(PSYCHIC_SCREAM))
    assert.is_true(Grey(EARTHGRAB))
    assert.is_true(Grey(CURSED_SLEEP))
  end)

  it("leaves curable crowd control to its Loud edge, by the game's own !RAID", function()
    assert.is_false(Grey(HEX))
    assert.equal("HARMFUL|CROWD_CONTROL|!RAID", rules.uncurableCrowdControl.filter)
  end)

  it("is never grey for other debuffs, or long and permanent ones", function()
    assert.is_false(Grey(CURSE))
    assert.is_false(Grey(BOOSTED_REST))
    assert.is_false(Grey(Debuff({ crowdControl = true, duration = 0 })))
    assert.is_false(Grey(Debuff({ crowdControl = true, duration = 3601 })))
  end)
end)

describe("every debuff rule", function()
  it("asks the game by flags alone, never by spell ID, which a friend's debuff refuses", function()
    for key, rule in pairs(rules) do
      if rule.filter:find("HARMFUL") then
        assert.is_nil(rule.candidates.includeSpellIDs, key)
        assert.is_nil(rule.candidates.excludeSpellIDs, key)
      end
    end
  end)
end)

describe("Weakened Soul (A2)", function()
  local function Matches(aura) return game.Shows(rules.weakenedSoul, aura) end

  it("matches my own Weakened Soul", function()
    assert.is_true(Matches(MY_WEAKENED_SOUL))
  end)

  it("doesn't match a mage's own Arcane Blast", function()
    assert.is_false(Matches(ARCANE_BLAST))
  end)

  it("misses another Priest's Weakened Soul, the gap decision 10 accepts", function()
    assert.is_false(Matches(Debuff({ spellId = 6788, duration = 15 })))
  end)

  it("doesn't match my debuffs with a dispel type, long ones or boss debuffs", function()
    assert.is_false(Matches(Debuff({ dispelName = "Magic", duration = 8, castByMe = true })))
    assert.is_false(Matches(Debuff({ duration = 16, castByMe = true })))
    assert.is_false(Matches(BOOSTED_REST))
    assert.is_false(Matches(Debuff({ duration = 10, castByMe = true, isBossAura = true })))
  end)
end)

describe("Renew and Prayer of Mending (A1, A3)", function()
  local function Buff(spellId, castByMe) return { isHarmful = false, spellId = spellId, castByMe = castByMe } end

  it("shows only my Renew, but anyone's Prayer of Mending", function()
    assert.is_true(game.Shows(rules.renew, Buff(6077, true)))
    assert.is_false(game.Shows(rules.renew, Buff(6077, false)))
    for _, spellId in ipairs({ 401877, 1240848, 1240849 }) do
      assert.is_true(game.Shows(rules.prayerOfMending, Buff(spellId, false)))
    end
    assert.is_false(game.Shows(rules.prayerOfMending, Buff(41635, false)))
    assert.is_false(game.Shows(rules.prayerOfMending, Buff(6077, true)))
  end)

  it("shows anyone's Power Word: Shield at every rank a priest learns, and no other shield", function()
    for _, spellId in ipairs({ 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 }) do
      assert.is_true(game.Shows(rules.powerWordShield, Buff(spellId, false)))
      assert.is_true(game.Shows(rules.powerWordShield, Buff(spellId, true)))
    end
    -- A monster's shield and the unlearnable Rank 10 copies share the name
    for _, spellId in ipairs({ 11647, 27607, 1236154 }) do
      assert.is_false(game.Shows(rules.powerWordShield, Buff(spellId, false)))
    end
  end)

  it("shows my own battle buff at any rank, and nothing else", function()
    assert(loadfile("Buffs.lua"))("HealWall", ns)
    local innerFire = ns.BUFFS.PRIEST[4]
    local rule = ns.BattleBuffRule(innerFire)
    for _, spellId in ipairs({ 588, 7128, 602, 1006, 10951, 10952 }) do
      assert.is_true(game.Shows(rule, Buff(spellId, true)))
    end
    assert.is_false(game.Shows(rule, Buff(10952, false)))
    assert.is_false(game.Shows(rule, Buff(6077, true)))
  end)
end)
