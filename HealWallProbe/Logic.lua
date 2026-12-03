-- HealWallProbe: the test catalog and the pure rules behind it. No WoW API here,
-- so busted can load this file on its own.
local _, ns = ...

ns.SPELL = {
  WEAKENED_SOUL = 6788,
  PRAYER_OF_MENDING_BUFF = 41635,
  PRAYER_OF_MENDING_CAST = 33076,
}
ns.PRAYER_OF_MENDING_CHARGES = 5

ns.RENEW_IDS = {}
for _, id in ipairs({ 139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315 }) do
  ns.RENEW_IDS[id] = true
end

ns.SHIELD_IDS = {}
for _, id in ipairs({ 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 }) do
  ns.SHIELD_IDS[id] = true
end

-- The trait match decided for Weakened Soul when its spell ID can't be filtered
ns.WEAKENED_SOUL_MAX_DURATION = 15
-- Shared by the trait container and the logged match, so the two always agree
ns.WEAKENED_SOUL_EXCLUDED_DISPEL_TYPES = {
  Magic = true, Curse = true, Disease = true, Poison = true, Bleed = true, Enrage = true,
}

-- kind "auto": the probe records the answer itself. kind "visual": the human answers
-- in the after-combat checklist. signal: which fight activity makes a visual test
-- worth asking about. keeps: once this result is saved, later different results are
-- only logged, so one counterexample (or one success) stands across sessions.
ns.TESTS = {
  { id = "containers_built", kind = "auto", keeps = "no",
    question = "Every aura container was built without an error" },
  { id = "auras_secret_in_combat", kind = "auto", question = "Aura details are hidden from addons in combat" },

  { id = "pom_shown", kind = "visual", signal = "pom",
    question = "Prayer of Mending showed in the middle spot (spell ID filter)" },
  { id = "pom_charges", kind = "visual", signal = "pom", question = "The Prayer of Mending icon showed its charges" },
  { id = "pom_jump_pulse", kind = "visual", signal = "pom",
    question = "The Prayer of Mending icon flashed on the bar it jumped to" },
  { id = "pom_mine_icon", kind = "visual", signal = "pom",
    question = "The small 'mine' Prayer of Mending icon followed it after a jump" },
  { id = "pom_mine_after_jump", kind = "auto", question = "A jumped Prayer of Mending still counts as cast by me" },

  { id = "ws_never_secret", kind = "auto",
    question = "Weakened Soul is never secret, so it can be filtered by spell ID" },
  { id = "ws_exact_shown", kind = "visual", signal = "shield",
    question = "Weakened Soul showed in the 'ID' spot (spell ID filter) in combat" },
  { id = "ws_trait_shown", kind = "visual", signal = "shield",
    question = "Weakened Soul showed in the 'T' spot (trait match) in combat" },
  { id = "ws_trait_wrong", kind = "visual", signal = "debuff",
    question = "The 'T' spot showed something that was NOT Weakened Soul" },
  { id = "ws_trait_match", kind = "auto", question = "The trait match catches my own Weakened Soul" },
  { id = "ws_other_priest", kind = "auto", question = "The trait match catches another Priest's Weakened Soul" },
  { id = "ws_trait_false_match", kind = "auto",
    question = "The trait match caught a debuff that is not Weakened Soul" },

  { id = "tooltip_combat", kind = "visual", signal = "debuff",
    question = "Hovering a debuff icon in combat showed its tooltip" },
  { id = "click_through", kind = "visual", signal = "debuff",
    question = "Left-clicking a debuff icon targeted that player" },
  { id = "cure_label", kind = "visual", signal = "debuff",
    question = "The debuff icon showed its cure label (5 for disease, S5 for magic)" },
  { id = "spell_name", kind = "visual", signal = "debuff", question = "The first debuff's name showed on the bar" },
  { id = "raid_only_visual", kind = "visual", signal = "debuff",
    question = "The debuff icons on the right were only ones I could cure" },
  { id = "raid_only_dispellable", kind = "auto", keeps = "no",
    question = "HARMFUL|RAID passes exactly the debuffs I can cure" },

  { id = "cc_row", kind = "visual", signal = "debuff",
    question = "Every icon in the CC row was really crowd control (stun, fear, ...)" },
  { id = "boss_row", kind = "visual", signal = "debuff",
    question = "Every icon in the B row was really a boss or role debuff" },
  { id = "cc_boss_flags", kind = "auto", question = "Crowd-control and boss/role flags on curable debuffs (log)" },

  { id = "campfire", kind = "auto", question = "The campfire rest debuff's dispel type, duration and spell ID" },

  { id = "roles_assigned", kind = "auto", keeps = "yes",
    question = "UnitGroupRolesAssigned returns roles in a Forever group" },
  { id = "roles_sort", kind = "auto", keeps = "yes",
    question = "A header with groupBy=ASSIGNEDROLE puts tanks, then healers, first" },

  { id = "renew_mine", kind = "auto", question = "My Renew passes the HELPFUL|PLAYER filter with its time left" },
  { id = "renew_shown", kind = "visual", signal = "renew",
    question = "My Renew showed on the left with its time left in combat" },
}

ns.TEST_BY_ID = {}
for _, test in ipairs(ns.TESTS) do ns.TEST_BY_ID[test.id] = test end

local RESULTS = { yes = true, no = true, observed = true }
ns.LOG_LIMIT = 400

ns.PENDING = "pending"

-- The saved table, or a new one, with its result, log and debuff journal tables.
-- Every catalog test without a result gets a pending entry, so the saved file lists them all.
function ns.InitDB(saved)
  saved = saved or {}
  saved.version = saved.version or 1
  saved.results = saved.results or {}
  saved.log = saved.log or {}
  saved.debuffs = saved.debuffs or {}
  for _, test in ipairs(ns.TESTS) do
    saved.results[test.id] = saved.results[test.id] or { test = test.id, result = ns.PENDING, question = test.question }
  end
  return saved
end

-- Saves a test's latest result and appends it to the log, dropping the oldest
-- entries past LOG_LIMIT. A test's kept result is never replaced by a different one.
function ns.Record(db, testId, result, evidence, now, note)
  local test = ns.TEST_BY_ID[testId]
  assert(test, "unknown test " .. tostring(testId))
  assert(RESULTS[result], "unknown result " .. tostring(result))

  local entry = { test = testId, result = result, at = now, evidence = evidence, note = note }
  local log = db.log
  log[#log + 1] = entry
  while #log > ns.LOG_LIMIT do table.remove(log, 1) end

  local previous = db.results[testId]
  if test.keeps and previous.result == test.keeps and result ~= test.keeps then return end
  db.results[testId] = entry
end

-- Tests in catalog order that are still pending
function ns.PendingTests(db)
  local pending = {}
  for _, test in ipairs(ns.TESTS) do
    if db.results[test.id].result == ns.PENDING then pending[#pending + 1] = test end
  end
  return pending
end

-- Visual tests worth asking about after a fight: those whose signal fired, or all
-- of them when the fight's signals could not be read.
function ns.VisualTestsFor(signals)
  local tests = {}
  for _, test in ipairs(ns.TESTS) do
    if test.kind == "visual" and (signals.unknown or signals[test.signal]) then tests[#tests + 1] = test end
  end
  return tests
end

-- Which signal, if any, a spell the player cast raises
function ns.SignalForCast(spellId)
  if spellId == ns.SPELL.PRAYER_OF_MENDING_CAST then return "pom" end
  if ns.RENEW_IDS[spellId] then return "renew" end
  if ns.SHIELD_IDS[spellId] then return "shield" end
end

-- Which signal, if any, an aura seen in a fight raises, whoever cast it
function ns.SignalForAura(spellId)
  if spellId == ns.SPELL.PRAYER_OF_MENDING_BUFF then return "pom" end
  if ns.RENEW_IDS[spellId] then return "renew" end
  if spellId == ns.SPELL.WEAKENED_SOUL or ns.SHIELD_IDS[spellId] then return "shield" end
end

function ns.IsBossOrRoleAura(aura)
  return (aura.isBossAura or aura.isTankRoleAura or aura.isHealerRoleAura or aura.isDPSRoleAura) and true or false
end

-- HealBot-style Weakened Soul match: none of the excluded dispel types, a timed
-- duration of 15 seconds or less, cast by me, and not a boss or role debuff
function ns.MatchesWeakenedSoulTraits(aura)
  return not ns.WEAKENED_SOUL_EXCLUDED_DISPEL_TYPES[aura.dispelName or ""]
    and aura.duration ~= nil and aura.duration > 0 and aura.duration <= ns.WEAKENED_SOUL_MAX_DURATION
    and aura.isFromPlayerOrPlayerPet == true
    and not ns.IsBossOrRoleAura(aura)
end

local ROLE_RANK = { TANK = 1, HEALER = 2, DAMAGER = 3, NONE = 4 }

-- True when the roles, in display order, run tanks, healers, damage, then unset
function ns.RolesInOrder(roles)
  for i = 2, #roles do
    if (ROLE_RANK[roles[i - 1]] or 4) > (ROLE_RANK[roles[i]] or 4) then return false end
  end
  return true
end

function ns.AnyRoleAssigned(roles)
  for _, role in ipairs(roles) do
    if role ~= "NONE" then return true end
  end
  return false
end

-- Adds a sighting to the debuff journal, keyed by spell ID, keeping the first
-- details seen and counting later sightings
function ns.NoteDebuff(journal, evidence, now)
  local entry = journal[evidence.spellId]
  if entry then
    entry.seen = entry.seen + 1
    entry.lastSeen = now
    return entry
  end
  entry = { seen = 1, firstSeen = now, lastSeen = now }
  for key, value in pairs(evidence) do entry[key] = value end
  journal[evidence.spellId] = entry
  return entry
end

-- The name of a SecrecyLevel value, from the game's enum table
function ns.SecrecyName(level, secrecyEnum)
  for name, value in pairs(secrecyEnum or {}) do
    if value == level then return name end
  end
  return tostring(level)
end
