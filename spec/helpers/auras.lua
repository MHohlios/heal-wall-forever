-- The game's aura filtering, for the parts of Auras.lua's rules HealWall uses. Filter string
-- tokens follow AuraUtil.AuraFilters, and candidate filters follow
-- AuraContainerUtil.DoesAuraPassCandidateFilters (Blizzard_AuraContainerUtil.lua on the
-- forever branch of wow-ui-source, 1.60.1).
--
-- A fake aura has isHarmful, dispelName, duration (0 is permanent), applications, spellId,
-- isBossAura and isRoleAura, plus what only the game knows in combat: castByMe (PLAYER),
-- curable (RAID: the player can dispel it) and crowdControl (CROWD_CONTROL).
local M = {}

local TOKENS = {
  HARMFUL = function(aura) return aura.isHarmful end,
  HELPFUL = function(aura) return not aura.isHarmful end,
  PLAYER = function(aura) return aura.castByMe end,
  RAID = function(aura) return aura.curable end,
  CROWD_CONTROL = function(aura) return aura.crowdControl end,
}

local CANDIDATES = { includeSpellIDs = true, excludeDispelTypes = true, isBossOrRoleAura = true, maxDuration = true }

local function PassesFilterString(filter, aura)
  for token in filter:gmatch("[^|]+") do
    if not assert(TOKENS[token], "unmodelled filter " .. token)(aura) then return false end
  end
  return true
end

local function PassesCandidates(candidates, aura)
  for key in pairs(candidates) do assert(CANDIDATES[key], "unmodelled candidate filter " .. key) end
  -- Spell IDs can't be matched on a friend's debuff, so a spell ID rule rejects every one
  local spellIDs = candidates.includeSpellIDs
  if spellIDs and (aura.isHarmful or not spellIDs[aura.spellId]) then return false end
  if candidates.excludeDispelTypes and candidates.excludeDispelTypes[aura.dispelName] then return false end
  local bossOrRole = (aura.isBossAura or aura.isRoleAura) == true
  if candidates.isBossOrRoleAura ~= nil and bossOrRole ~= candidates.isBossOrRoleAura then return false end
  if candidates.maxDuration and (aura.duration > candidates.maxDuration or aura.duration == 0) then return false end
  return true
end

-- Whether a spot with this rule shows the aura
function M.Shows(rule, aura)
  return PassesFilterString(rule.filter, aura) and PassesCandidates(rule.candidates, aura)
end

return M
