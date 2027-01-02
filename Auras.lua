-- HealWall: which auras each spot on a bar shows. Each rule is an aura filter string and
-- the aura container's candidate filters. The game applies them itself, so they work in
-- combat, when addons can't read aura details. No WoW API here, so specs can check them.
local _, ns = ...

-- Curable debuffs longer than 1 hour, or permanent, are never shown. World diseases such as
-- Maggot Slime last 30 minutes (PRD "Keeping out the campfire", rule 2)
ns.LONG_DEBUFF_SECONDS = 3600

local function Set(...)
  local set = {}
  for _, value in ipairs({ ... }) do set[value] = true end
  return set
end

local RENEW = Set(139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315)
local PRAYER_OF_MENDING = Set(401877, 1240848, 1240849)   -- the buff IDs on WoW: Forever (not the Burning Crusade ones)
-- Ranks 1 to 10, the ones priests learn (SkillLineAbility, build 1.60.1.71427). The other
-- spells of that name are monsters', items' and test versions.
local POWER_WORD_SHIELD = Set(17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901)

ns.AURA_RULES = {
  -- D1 to D3: debuffs I can cure now. RAID follows the cures the character knows (D2).
  curableDebuffs = {
    filter = "HARMFUL|RAID",
    candidates = { maxDuration = ns.LONG_DEBUFF_SECONDS },
  },
  -- D7, Loud: a curable debuff that is crowd control, or that the game flags as a boss
  -- or role debuff. Each has its own rule, so it is caught even past the third icon.
  loudCrowdControl = {
    filter = "HARMFUL|RAID|CROWD_CONTROL",
    candidates = { maxDuration = ns.LONG_DEBUFF_SECONDS },
  },
  loudBossOrRole = {
    filter = "HARMFUL|RAID",
    candidates = { maxDuration = ns.LONG_DEBUFF_SECONDS, isBossOrRoleAura = true },
  },
  -- D11: a curable debuff on the game's own priority list is Loud too
  loudPriority = {
    filter = "HARMFUL|RAID",
    candidates = { maxDuration = ns.LONG_DEBUFF_SECONDS, isPriorityAura = true },
  },
  -- D9 and D11, grey: crowd control or a priority debuff I can't cure, to heal through.
  -- "!RAID" and "!CROWD_CONTROL" are the game's own negation, so a curable one never
  -- matches, and a priority debuff that is crowd control shows once, as crowd control.
  uncurableCrowdControl = {
    filter = "HARMFUL|CROWD_CONTROL|!RAID",
    candidates = { maxDuration = ns.LONG_DEBUFF_SECONDS },
  },
  uncurablePriority = {
    filter = "HARMFUL|!RAID|!CROWD_CONTROL",
    candidates = { maxDuration = ns.LONG_DEBUFF_SECONDS, isPriorityAura = true },
  },

  -- A1: my own Renew
  renew = {
    filter = "HELPFUL|PLAYER",
    candidates = { includeSpellIDs = RENEW },
  },
  -- A2: the game won't filter a debuff on a friend by spell ID in combat, so Weakened Soul
  -- is matched by its traits (decision 10). PLAYER means cast by me; the aura's own
  -- isFromPlayerOrPlayerPet means cast by any player, which let a mage's Arcane Blast through.
  weakenedSoul = {
    filter = "HARMFUL|PLAYER",
    candidates = {
      excludeDispelTypes = Set("Magic", "Curse", "Disease", "Poison", "Bleed", "Enrage"),
      maxDuration = 15,
      isBossOrRoleAura = false,
    },
  },
  -- A3: anyone's Prayer of Mending, since one that has jumped may no longer count as mine
  -- (decision 11)
  prayerOfMending = {
    filter = "HELPFUL",
    candidates = { includeSpellIDs = PRAYER_OF_MENDING },
  },
  -- Anyone's Power Word: Shield: its absorb is worth knowing whoever cast it
  powerWordShield = {
    filter = "HELPFUL",
    candidates = { includeSpellIDs = POWER_WORD_SHIELD },
  },
}

-- A battle buff (Buffs.lua) of mine on me, any rank. The game filters a buff on the player
-- by spell ID in combat too, as it does Renew.
function ns.BattleBuffRule(buff)
  return { filter = "HELPFUL|PLAYER", candidates = { includeSpellIDs = Set(unpack(buff.ranks)) } }
end
