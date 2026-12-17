-- HealWall: which buffs a class keeps up, who misses them, and which to cast next. No WoW
-- API here, so specs can check it.
local _, ns = ...

-- A timed buff with less than this left counts as missing
ns.BUFF_RENEW_SECONDS = 120

-- Each class's buffs, in casting order. ranks are the spells to cast, lowest first, and
-- prayers the group versions. An aura is matched by these IDs, not its name: the Shadow
-- Protection Potions' auras are also called "Shadow Protection". inCombat marks a battle
-- buff, one on me that a button keeps up in combat too.
ns.BUFFS = {
  PRIEST = {
    {
      name = "Power Word: Fortitude", short = "Fortitude", who = "Everyone",
      ranks = { 1243, 1244, 1245, 2791, 10937, 10938 }, prayers = { 21562, 21564, 450086 },
    },
    {
      name = "Divine Spirit", short = "Spirit", who = "Everyone with mana", onlyMana = true,
      ranks = { 14752, 14818, 14819, 27841 }, prayers = { 27681 },
    },
    {
      name = "Shadow Protection", short = "Shadow Prot.", who = "Everyone",
      ranks = { 976, 10957, 10958 }, prayers = { 27683 },
    },
    {
      name = "Inner Fire", short = "Inner Fire", who = "Only you", onlyMe = true,
      ranks = { 588, 7128, 602, 1006, 10951, 10952 }, prayers = {}, inCombat = true,
    },
  },
}

-- The highest rank isKnown(spellID) accepts, or nil when the character has none
function ns.HighestKnownRank(buff, isKnown)
  for index = #buff.ranks, 1, -1 do
    if isKnown(buff.ranks[index]) then return buff.ranks[index] end
  end
  return nil
end

-- The battle buffs among these, in casting order
function ns.BattleBuffs(buffs)
  local battleBuffs = {}
  for _, buff in ipairs(buffs) do
    if buff.inCombat then battleBuffs[#battleBuffs + 1] = buff end
  end
  return battleBuffs
end

-- When the buff runs out: 0 for a permanent one, nil when the player lacks it or has too
-- little left. expirationOf(spellID) gives an aura's expiration time, nil without it.
local function ExpirationOf(buff, now, expirationOf)
  for _, spellIDs in ipairs({ buff.ranks, buff.prayers }) do
    for _, spellID in ipairs(spellIDs) do
      local expiration = expirationOf(spellID)
      if expiration and (expiration == 0 or expiration - now >= ns.BUFF_RENEW_SECONDS) then return expiration end
    end
  end
  return nil
end

-- The buffs a member misses, as a set, and when the next one they have starts to count as
-- missing, nil if never. A member is { isMe, usesMana, isCounted }; one who isn't counted,
-- being dead, offline or unseen by the client, misses nothing.
function ns.MissingBuffs(buffs, member, now, expirationOf)
  local missing, nextDue = {}, nil
  if not member.isCounted then return missing, nextDue end
  for _, buff in ipairs(buffs) do
    if (member.usesMana or not buff.onlyMana) and (member.isMe or not buff.onlyMe) then
      local expiration = ExpirationOf(buff, now, expirationOf)
      if not expiration then
        missing[buff] = true
      elseif expiration > 0 then
        nextDue = math.min(nextDue or math.huge, expiration - ns.BUFF_RENEW_SECONDS)
      end
    end
  end
  return missing, nextDue
end

-- How many members miss a buff, in range or not
function ns.CountMissing(buff, members)
  local count = 0
  for _, member in ipairs(members) do
    if member.missing[buff] then count = count + 1 end
  end
  return count
end

-- The next buff to cast, on whom, and whether they are in range: the first buff anyone in
-- range misses, on the first of them in the members' order. A member whose last cast failed
-- (hasFailed) waits until nobody else in range misses anything. With nobody in range, the
-- first member missing the first buff. Nil when nobody misses anything.
function ns.NextBuff(buffs, members, isInRange, hasFailed)
  local firstBuff, firstMember, failedBuff, failedMember
  for _, buff in ipairs(buffs) do
    for _, member in ipairs(members) do
      if member.missing[buff] then
        if not firstBuff then firstBuff, firstMember = buff, member end
        if isInRange(buff, member) then
          if not hasFailed(member) then return buff, member, true end
          if not failedBuff then failedBuff, failedMember = buff, member end
        end
      end
    end
  end
  if failedBuff then return failedBuff, failedMember, true end
  return firstBuff, firstMember, false
end
