-- HealWall: the priest spells an alert can watch, each with its cooldown, and the sounds an
-- alert can play. No WoW API here, so specs can check it.
--
-- Spell IDs and cooldowns are from the Forever client's own data, build 1.60.1.71427
-- (wago.tools DB2: SkillLineAbility for the Discipline, Holy and Shadow lines, SpellCooldowns'
-- CategoryRecoveryTime or RecoveryTime). Only spells whose cooldown is longer than the
-- global cooldown are listed. Sound kits are checked in SoundKit and SoundKitEntry.
local _, ns = ...

-- Adds ranks to a spell, each with its cooldown in seconds
local function AddRanks(spell, seconds, ...)
  for _, spellID in ipairs({ ... }) do
    spell.ranks[#spell.ranks + 1] = spellID
    spell.cooldowns[spellID] = seconds
  end
  return spell
end

-- A spell by name, with every rank's ID and cooldown
local function Spell(name, seconds, ...)
  return AddRanks({ name = name, ranks = {}, cooldowns = {} }, seconds, ...)
end

-- The first Shadow Word: Death waits 12 seconds, its later ranks 18
local SHADOW_WORD_DEATH = AddRanks(Spell("Shadow Word: Death", 12, 401955), 18, 1309595, 1309633, 1309635, 1309636)

-- In the order the pull-down lists them
ns.ALERT_SPELLS = {
  Spell("Chastise", 120, 1277331, 1277332, 1277333, 1277334, 1277335),
  Spell("Circle of Healing", 6, 401946),
  Spell("Confounding Flash", 120, 1277455),
  Spell("Contingency Plan", 600, 1277462, 1277634, 1277638, 1277639, 1277640),
  Spell("Dark Sacrifice", 600, 1277324, 1277325, 1277326, 1277327, 1277328),
  Spell("Desperate Prayer", 600, 13908, 19236, 19238, 19240, 19241, 19242, 19243),
  Spell("Devouring Plague", 24, 2944, 19276, 19277, 19278, 19279, 19280),
  Spell("Dispersion", 120, 425294),
  Spell("Divine Grace", 600, 1277370, 1277371, 1277372, 1277374, 1277376, 1277377, 1277378),
  Spell("Elune's Grace", 300, 2651),
  Spell("Eye of the Void", 180, 402789),
  Spell("Fade", 30, 586, 9578, 9579, 9592, 10941, 10942),
  Spell("Fear Ward", 180, 6346),
  Spell("Feedback", 180, 13896, 19271, 19273, 19274, 19275),
  Spell("Homunculi", 120, 402799),
  Spell("Inner Focus", 180, 14751),
  Spell("Lightwell", 600, 724, 27870, 27871),
  Spell("Mind Blast", 8, 8092, 8102, 8103, 8104, 8105, 8106, 10945, 10946, 10947),
  Spell("Pain Suppression", 180, 402004),
  Spell("Penance", 12, 402174, 1240720, 1240721, 1316995),
  Spell("Power Infusion", 180, 10060),
  Spell("Power Word: Barrier", 180, 425207),
  Spell("Power Word: Shield", 4, 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901),
  Spell("Prayer of Mending", 10, 401859, 1240826, 1240827),
  Spell("Psychic Scream", 30, 8122, 8124, 10888, 10890),
  SHADOW_WORD_DEATH,
  Spell("Shadowfiend", 300, 401977),
  Spell("Silence", 45, 15487),
  Spell("Starshards", 30, 10797, 19296, 19299, 19302, 19303, 19304, 19305),
  Spell("Vampiric Embrace", 30, 15286),
  Spell("Void Plague", 6, 425204),
}

-- Each spell by its name, and by the ID of any of its ranks
ns.ALERT_SPELL_NAMED, ns.ALERT_SPELL_OF_RANK = {}, {}
for _, spell in ipairs(ns.ALERT_SPELLS) do
  ns.ALERT_SPELL_NAMED[spell.name] = spell
  for _, spellID in ipairs(spell.ranks) do ns.ALERT_SPELL_OF_RANK[spellID] = spell end
end

-- The game's sound kits an alert can play, short and unlike each other. A row saves its
-- sound's key, or none for None.
ns.ALERT_SOUNDS = {
  { key = "chime", name = "Chime", kit = 18019 },             -- sound/interface/ui_bnettoast.ogg
  { key = "raidWarning", name = "Raid warning", kit = 8959 }, -- sound/interface/raidwarning.ogg
  { key = "readyCheck", name = "Ready check", kit = 8960 },   -- sound/interface/readycheck.ogg
  { key = "alarm", name = "Alarm", kit = 12889 },             -- sound/interface/alarmclockwarning3.ogg
}
ns.ALERT_SOUND_KITS = {}
for _, sound in ipairs(ns.ALERT_SOUNDS) do ns.ALERT_SOUND_KITS[sound.key] = sound.kit end

-- A new alert starts with a sound
ns.NEW_ALERT_SOUND = "chime"

-- The spells I know a rank of, in list order. isKnown(spellID) says whether I know one.
function ns.KnownAlertSpells(isKnown)
  local known = {}
  for _, spell in ipairs(ns.ALERT_SPELLS) do
    for _, spellID in ipairs(spell.ranks) do
      if isKnown(spellID) then
        known[#known + 1] = spell
        break
      end
    end
  end
  return known
end

-- A new row's spell: the first known one the rows don't watch yet, nil if none
function ns.NextAlertSpell(rows, known)
  for _, spell in ipairs(known) do
    local isWatched = false
    for _, row in ipairs(rows) do
      if row.spell == spell.name then isWatched = true end
    end
    if not isWatched then return spell end
  end
  return nil
end
