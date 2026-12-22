-- Who misses which buff, and which to cast next on whom
local ns = {}
assert(loadfile("Buffs.lua"))("HealWall", ns)

local NOW = 1000
local FORTITUDE, SPIRIT, SHADOW, INNER_FIRE = unpack(ns.BUFFS.PRIEST)
local PERMANENT = 0

local function Member(fields)
  local member = { isCounted = true, usesMana = true, isMe = false }
  for key, value in pairs(fields or {}) do member[key] = value end
  return member
end

-- The short names of what a member with these auras misses, in casting order, and when the
-- next buff runs low. auras maps spell IDs to expiration times.
local function Missing(member, auras)
  local missing, nextDue = ns.MissingBuffs(ns.BUFFS.PRIEST, member, NOW, function(spellID)
    return (auras or {})[spellID]
  end)
  local names = {}
  for _, buff in ipairs(ns.BUFFS.PRIEST) do
    if missing[buff] then names[#names + 1] = buff.short end
  end
  return names, nextDue
end

describe("who misses what", function()
  it("wants Inner Fire only on me, and Spirit only on classes with mana", function()
    assert.same({ "Fortitude", "Spirit", "Shadow Prot.", "Inner Fire" }, (Missing(Member({ isMe = true }))))
    assert.same({ "Fortitude", "Spirit", "Shadow Prot." }, (Missing(Member())))
    assert.same({ "Fortitude", "Shadow Prot." }, (Missing(Member({ usesMana = false }))))
  end)

  it("accepts any rank and the group prayers", function()
    local later = NOW + 1800
    for _, fortitude in ipairs({ 1243, 2791, 10938, 21562, 21564 }) do
      for _, spirit in ipairs({ 14752, 27681 }) do
        for _, shadow in ipairs({ 976, 27683 }) do
          local auras = { [fortitude] = later, [spirit] = later, [shadow] = later }
          assert.same({}, (Missing(Member(), auras)))
        end
      end
    end
  end)

  it("doesn't take a Shadow Protection Potion for the spell, though their auras share a name", function()
    local auras = { [10938] = PERMANENT, [27841] = PERMANENT, [7242] = NOW + 3600, [17548] = NOW + 3600 }
    assert.same({ "Shadow Prot." }, (Missing(Member(), auras)))
  end)

  it("counts a buff with under 2 minutes left as missing, but never a permanent one", function()
    local auras = { [10938] = NOW + 119, [27841] = NOW + 120, [10958] = PERMANENT }
    assert.same({ "Fortitude" }, (Missing(Member(), auras)))
  end)

  it("accepts a fresh prayer over a spell running out", function()
    local auras = { [10938] = NOW + 60, [21564] = NOW + 3600, [27841] = PERMANENT, [10958] = PERMANENT }
    assert.same({}, (Missing(Member(), auras)))
  end)

  it("says when the next buff will count as missing", function()
    local auras = { [10938] = NOW + 1800, [27841] = NOW + 600, [10958] = PERMANENT }
    assert.same({ {}, NOW + 480 }, { Missing(Member(), auras) })
    auras = { [10938] = PERMANENT, [27841] = PERMANENT, [10958] = PERMANENT }
    assert.is_nil(select(2, Missing(Member(), auras)))
  end)

  it("misses nothing on someone dead, offline or unseen", function()
    assert.same({}, (Missing(Member({ isCounted = false }))))
  end)
end)

describe("the rank to cast", function()
  local function Knows(...)
    local known = {}
    for _, spellID in ipairs({ ... }) do known[spellID] = true end
    return function(spellID) return known[spellID] end
  end

  it("is the highest known", function()
    assert.equal(2791, ns.HighestKnownRank(FORTITUDE, Knows(1243, 1244, 1245, 2791)))
  end)

  it("is none for a buff the character doesn't know, even knowing its prayer", function()
    assert.is_nil(ns.HighestKnownRank(SPIRIT, Knows(1243, 27681)))
  end)
end)

describe("battle buffs", function()
  it("are only buffs on me, so a Priest's is Inner Fire alone", function()
    assert.same({ INNER_FIRE }, ns.BattleBuffs(ns.BUFFS.PRIEST))
    assert.same({}, ns.BattleBuffs({ FORTITUDE, SPIRIT }))
    for _, buff in ipairs(ns.BattleBuffs(ns.BUFFS.PRIEST)) do assert.is_true(buff.onlyMe) end
  end)
end)

describe("the next buff", function()
  local tooFar, failed
  before_each(function() tooFar, failed = {}, {} end)

  local function Missers(list)
    local members = {}
    for index, entry in ipairs(list) do
      local missing = {}
      for _, buff in ipairs(entry[2]) do missing[buff] = true end
      members[index] = { name = entry[1], missing = missing }
    end
    return members
  end

  -- What the button shows, such as "Fortitude on Yolo"
  local function Next(members, buffs)
    local buff, member, isInRange = ns.NextBuff(buffs or ns.BUFFS.PRIEST, members,
      function(_, candidate) return not tooFar[candidate.name] end,
      function(candidate) return failed[candidate.name] end)
    if not buff then return nil end
    return buff.short .. (isInRange and " on " or " too far from ") .. member.name
  end

  it("goes by buff first, then by the members' order", function()
    local members = Missers({ { "Me", { SPIRIT } }, { "Yolo", { FORTITUDE, SPIRIT } }, { "Mossy", { FORTITUDE } } })
    assert.equal("Fortitude on Yolo", Next(members))
    members[2].missing[FORTITUDE] = nil
    assert.equal("Fortitude on Mossy", Next(members))
    members[3].missing[FORTITUDE] = nil
    assert.equal("Spirit on Me", Next(members))
  end)

  it("moves to the next player, then the next buff, as people walk away", function()
    local members = Missers({ { "Yolo", { FORTITUDE } }, { "Mossy", { FORTITUDE } }, { "Frostina", { SPIRIT } } })
    tooFar.Yolo = true
    assert.equal("Fortitude on Mossy", Next(members))
    tooFar.Mossy = true
    assert.equal("Spirit on Frostina", Next(members))
    tooFar.Frostina = true
    assert.equal("Fortitude too far from Yolo", Next(members))
    tooFar.Yolo = false
    assert.equal("Fortitude on Yolo", Next(members))
  end)

  it("puts a player whose cast failed behind everyone else in range, for every buff", function()
    local members = Missers({ { "Yolo", { FORTITUDE, SPIRIT } }, { "Frostina", { SPIRIT } } })
    failed.Yolo = true
    assert.equal("Spirit on Frostina", Next(members))
    tooFar.Frostina = true
    assert.equal("Fortitude on Yolo", Next(members))   -- nobody else is left
  end)

  it("looks only at the buffs it is given", function()
    local members = Missers({ { "Me", { FORTITUDE, INNER_FIRE } } })
    assert.equal("Inner Fire on Me", Next(members, { SHADOW, INNER_FIRE }))
  end)

  it("is none once nobody misses anything", function()
    assert.is_nil(Next(Missers({ { "Me", {} } })))
    assert.is_nil(Next({}))
  end)

  it("counts everyone who misses a buff, in range or not", function()
    local members = Missers({ { "Me", { FORTITUDE } }, { "Yolo", { FORTITUDE, SPIRIT } }, { "Mossy", {} } })
    tooFar.Yolo = true
    assert.equal(2, ns.CountMissing(FORTITUDE, members))
    assert.equal(1, ns.CountMissing(SPIRIT, members))
    assert.equal(0, ns.CountMissing(SHADOW, members))
  end)
end)

describe("a Prayer or the single buff", function()
  local SACRED, HOLY = ns.SACRED_CANDLE.itemID, ns.HOLY_CANDLE.itemID
  local known, bags

  before_each(function()
    known = { [21562] = true, [21564] = true, [27681] = true, [27683] = true }
    bags = { [SACRED] = 14, [HOLY] = 3 }
  end)

  -- The party or raid, each member missing the buffs given
  local function Group(...)
    local group = {}
    for index, buffs in ipairs({ ... }) do
      local member = Member()
      member.missing = {}
      for _, buff in ipairs(buffs) do member.missing[buff] = true end
      group[index] = member
    end
    return group
  end

  local function Choose(buff, group, when)
    return ns.PrayerChoice(buff, group, when or "three", function(spellID) return known[spellID] end,
      function(itemID) return bags[itemID] or 0 end)
  end

  -- "Prayer 21564 for 3" or "single"
  local function Cast(buff, group, when)
    local choice = Choose(buff, group, when)
    if not (choice and choice.hasCandle) then return "single" end
    return string.format("Prayer %d for %d", choice.rank.spellID, choice.count)
  end

  local F = { FORTITUDE }

  it("casts the Prayer at or above the threshold, and the single buff below it", function()
    assert.equal("single", Cast(FORTITUDE, Group(F, F, {})))
    assert.equal("Prayer 21564 for 3", Cast(FORTITUDE, Group(F, F, F, {})))
    assert.equal("single", Cast(FORTITUDE, Group(F, F, F, {}), "four"))
    assert.equal("Prayer 21564 for 4", Cast(FORTITUDE, Group(F, F, F, F), "four"))
  end)

  it("never counts the dead, offline or unseen, who are out of its reach", function()
    local group = Group(F, F, F)
    group[3].isCounted = false
    assert.equal("single", Cast(FORTITUDE, group))
  end)

  it("never casts a Prayer when told Never", function()
    assert.equal("single", Cast(FORTITUDE, Group(F, F, F, F, F), "never"))
  end)

  it("for Everyone, needs everyone who can have the buff to need it", function()
    assert.equal("single", Cast(FORTITUDE, Group(F, F, F, {}), "everyone"))
    assert.equal("Prayer 21564 for 3", Cast(FORTITUDE, Group(F, F, F), "everyone"))
    assert.equal("single", Cast(FORTITUDE, Group(F, F), "everyone"))   -- still three at least
    local group = Group(F, F, F, {})
    group[4].isCounted = false   -- the dead can't have it
    assert.equal("Prayer 21564 for 3", Cast(FORTITUDE, group, "everyone"))
  end)

  it("counts only those with mana for Divine Spirit", function()
    local S = { SPIRIT }
    local group = Group(S, S, {}, {})
    group[3].usesMana, group[4].usesMana = false, false
    assert.equal("single", Cast(SPIRIT, group))
    group[3].usesMana, group[3].missing[SPIRIT] = true, true
    assert.equal("Prayer 27681 for 3", Cast(SPIRIT, group))
    group[4].usesMana = false   -- a warrior never counts against Everyone
    assert.equal("Prayer 27681 for 3", Cast(SPIRIT, group, "everyone"))
  end)

  it("needs the Prayer known, and never casts 450086, which no priest can", function()
    known = { [21562] = true, [450086] = true }
    assert.equal("Prayer 21562 for 3", Cast(FORTITUDE, Group(F, F, F)))
    known = { [450086] = true }
    assert.is_nil(Choose(FORTITUDE, Group(F, F, F)))
    assert.is_nil(Choose(INNER_FIRE, Group({ INNER_FIRE }, { INNER_FIRE }, { INNER_FIRE })))
  end)

  it("needs the rank's own candle: a Holy Candle for rank 1, a Sacred Candle for rank 2", function()
    bags[SACRED] = nil
    local choice = Choose(FORTITUDE, Group(F, F, F))
    assert.same({ 21564, "Sacred Candle", 3, false },
      { choice.rank.spellID, choice.rank.candle.name, choice.count, choice.hasCandle })
    known[21564] = nil
    assert.equal("Prayer 21562 for 3", Cast(FORTITUDE, Group(F, F, F)))
    bags[HOLY] = nil
    assert.equal("single", Cast(FORTITUDE, Group(F, F, F)))
  end)
end)

describe("my raid groups", function()
  local function Chosen(chosen, myGroup)
    local groups = {}
    for group = 1, 8 do
      if ns.IsRaidGroupChosen(chosen, group, myGroup) then groups[#groups + 1] = group end
    end
    return groups
  end

  it("are all eight by default, nil when saved", function()
    assert.same({ 1, 2, 3, 4, 5, 6, 7, 8 }, Chosen(nil))
  end)

  it("always include my own group", function()
    assert.same({ 1, 2 }, Chosen({ [1] = true, [2] = true }))
    assert.same({ 1, 2, 3 }, Chosen({ [1] = true, [2] = true }, 3))
    assert.same({ 6 }, Chosen({}, 6))
  end)

  it("toggle one group, from All keeping every other, and are All again with all eight", function()
    local fromAll = ns.ToggledRaidGroups(nil, 4, 8)
    assert.same({ 1, 2, 3, 5, 6, 7, 8 }, Chosen(fromAll))
    assert.same({ 2 }, Chosen(ns.ToggledRaidGroups({ [1] = true, [2] = true }, 1, 8)))
    assert.same({}, Chosen(ns.ToggledRaidGroups({ [1] = true }, 1, 8)))
    assert.is_nil(ns.ToggledRaidGroups(fromAll, 4, 8))
  end)
end)
