-- HealWall: which buffs a class keeps up, who misses them, and which to cast next. No WoW
-- API here, so specs can check it.
local _, ns = ...

-- A timed buff with less than this left counts as missing
ns.BUFF_RENEW_SECONDS = 120

-- The reagents Prayers use
ns.HOLY_CANDLE = { itemID = 17028, name = "Holy Candle", kind = "Holy" }
ns.SACRED_CANDLE = { itemID = 17029, name = "Sacred Candle", kind = "Sacred" }

-- Each class's buffs, in casting order. ranks are the spells to cast, lowest first, and
-- prayers the group versions' auras. An aura is matched by these IDs, not its name: the
-- Shadow Protection Potions' auras are also called "Shadow Protection". prayerRanks are the
-- Prayers to cast, lowest first, each with its candle; 450086 is a Prayer of Fortitude no
-- priest can cast. inCombat marks a battle buff, one on me that a button keeps up in combat too.
ns.BUFFS = {
  PRIEST = {
    {
      name = "Power Word: Fortitude", short = "Fortitude", who = "Everyone",
      ranks = { 1243, 1244, 1245, 2791, 10937, 10938 }, prayers = { 21562, 21564, 450086 },
      prayerName = "Prayer of Fortitude",
      prayerRanks = { { spellID = 21562, candle = ns.HOLY_CANDLE }, { spellID = 21564, candle = ns.SACRED_CANDLE } },
    },
    {
      name = "Divine Spirit", short = "Spirit", who = "Everyone with mana", onlyMana = true,
      ranks = { 14752, 14818, 14819, 27841 }, prayers = { 27681 },
      prayerName = "Prayer of Spirit", prayerRanks = { { spellID = 27681, candle = ns.SACRED_CANDLE } },
    },
    {
      name = "Shadow Protection", short = "Shadow Prot.", who = "Everyone",
      ranks = { 976, 10957, 10958 }, prayers = { 27683 },
      prayerName = "Prayer of Shadow Protection", prayerRanks = { { spellID = 27683, candle = ns.SACRED_CANDLE } },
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
local function LastingExpiration(spellIDs, now, expirationOf)
  for _, spellID in ipairs(spellIDs) do
    local expiration = expirationOf(spellID)
    if expiration and (expiration == 0 or expiration - now >= ns.BUFF_RENEW_SECONDS) then return expiration end
  end
  return nil
end

local function ExpirationOf(buff, now, expirationOf)
  return LastingExpiration(buff.ranks, now, expirationOf) or LastingExpiration(buff.prayers, now, expirationOf)
end

local function CanHave(buff, member)
  return (member.usesMana or not buff.onlyMana) and (member.isMe or not buff.onlyMe)
end

-- The buffs a member misses, as a set, and when the next one they have starts to count as
-- missing, nil if never. A member is { isMe, usesMana, isCounted }; one who isn't counted,
-- being dead, offline or unseen by the client, misses nothing. Fills and returns missing
-- when given, so a caller can reuse its set.
function ns.MissingBuffs(buffs, member, now, expirationOf, missing)
  missing = missing or {}
  for buff in pairs(missing) do missing[buff] = nil end
  local nextDue = nil
  if not member.isCounted then return missing, nextDue end
  for _, buff in ipairs(buffs) do
    if CanHave(buff, member) then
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

-- "My raid groups", saved per character: nil for All, or the chosen groups as a set. My own
-- group always counts.
function ns.IsRaidGroupChosen(chosen, group, myGroup)
  return chosen == nil or chosen[group] == true or group == myGroup
end

-- The choice once a group's number is clicked: that group added or removed. From All, every
-- other group stays chosen, and with all eight chosen it is All again.
function ns.ToggledRaidGroups(chosen, group, groupCount)
  local toggled, isAll = {}, true
  for each = 1, groupCount do
    local isChosen = ns.IsRaidGroupChosen(chosen, each) ~= (each == group)
    toggled[each] = isChosen or nil
    isAll = isAll and isChosen
  end
  return not isAll and toggled or nil
end

-- The highest Prayer rank isKnown(spellID) accepts, { spellID, candle }, or nil
function ns.HighestKnownPrayer(buff, isKnown)
  local ranks = buff.prayerRanks
  if not ranks then return nil end
  for index = #ranks, 1, -1 do
    if isKnown(ranks[index].spellID) then return ranks[index] end
  end
  return nil
end

-- "Use a Prayer when", saved per character: how many must need it, and for "everyone"
-- everyone who can have the buff too
ns.PRAYER_WHEN = { "never", "three", "four", "everyone" }
ns.PRAYER_MINIMUM = { three = 3, four = 4, everyone = 3 }

-- Whether to cast buff's Prayer instead of the single buff: nil for the single buff, or the
-- Prayer's rank, how many need it and whether the bags hold its candle. In Forever a Prayer
-- buffs every party and raid member within 100 yards of me, so every counted member missing
-- the buff needs it: being counted means the client sees them, which is about as far.
-- countOf(itemID) is how many the bags hold. Fills and returns choice when given, so a
-- caller can reuse it.
function ns.PrayerChoice(buff, members, when, isKnown, countOf, choice)
  local rank = ns.HighestKnownPrayer(buff, isKnown)
  local minimum = ns.PRAYER_MINIMUM[when]
  if not (rank and minimum) then return nil end
  local need, canHave = 0, 0
  for _, member in ipairs(members) do
    if member.isCounted and CanHave(buff, member) then
      canHave = canHave + 1
      if member.missing[buff] then need = need + 1 end
    end
  end
  if need < minimum or when == "everyone" and need < canHave then return nil end
  choice = choice or {}
  choice.rank, choice.count, choice.hasCandle = rank, need, countOf(rank.candle.itemID) > 0
  return choice
end
