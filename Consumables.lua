-- HealWall: the consumables a healer may want where they are, and which ones they lack. No
-- WoW API here, so specs can check it.
--
-- Item, spell and enchant IDs are from the Forever client's own data, build 1.60.1.71427
-- (wago.tools DB2: ItemSparse, ItemXItemEffect, ItemEffect, SpellEffect, SpellItemEnchantment).
local _, ns = ...

-- Where I am: alone, in a party or in a raid
ns.CONTEXTS = { "solo", "group", "raid" }

-- Every food that leaves a buff once eaten a while, by the level needed to eat it, best
-- first, and those buffs. Forever's foods share a few "Well Fed" spells, and a few give
-- buffs of other names; their IDs tell food buffs apart from other auras.
local BUFF_FOODS_BY_LEVEL = {
  { level = 55, 238637, 238638, 238639, 267341 },
  { level = 45, 8957, 13933, 13934, 13935, 20452, 21023, 232436, 249870, 249876, 250066, 250067,
    250068, 250069, 250070, 250071, 250072, 250075, 250081 },
  { level = 40, 16971 },
  { level = 35, 6887, 12212, 12218, 13927, 13928, 13929, 13930, 13931, 13932, 16766, 17222, 18045,
    18254, 232438, 249869, 249875, 250065, 250076, 286152 },
  { level = 30, 21217 },
  { level = 25, 3728, 4457, 4594, 6038, 8364, 10841, 12215, 12216, 13851, 20074, 249868, 249874,
    250073, 250074, 250078, 274971, 274976 },
  { level = 15, 1017, 2685, 3664, 3665, 3666, 3727, 3729, 4593, 5480, 5527, 12209, 12210, 12214,
    249867, 249873 },
  { level = 10, 21072 },
  { level = 5, 724, 733, 1082, 2683, 2684, 2687, 3220, 3662, 3726, 4592, 5095, 5476, 5479, 5526,
    6316, 12213, 249866, 249872, 250077, 250080, 263509, 263512, 268912, 268913 },
  { level = 1, 787, 2680, 2681, 2682, 2888, 3663, 5472, 5474, 5477, 5525, 6290, 6888, 6890, 7806,
    7807, 7808, 12224, 17197, 17198, 206177, 249865, 249871, 250079, 287973, 287974 },
  { level = 0, 11584 },
}
local FOOD_BUFFS = {
  19705, 19710, 25661, 470361, 470367, 1225778, 1225779, 1225780, 1248406, 1248420, 1248421,
  1248422, 1248688, 1249519, 1249520, 1249521, 1249523, 1249907, 1249926, 1249927, 1294007,
  1319310,
}

-- The foods in order, best first, and the level each needs
local BUFF_FOODS, FOOD_LEVELS = {}, {}
for _, foods in ipairs(BUFF_FOODS_BY_LEVEL) do
  for _, itemID in ipairs(foods) do
    BUFF_FOODS[#BUFF_FOODS + 1] = itemID
    FOOD_LEVELS[itemID] = foods.level
  end
end

-- Buffs on me, each from one of its items, and the contexts that want it unless I choose
-- otherwise. Clicking uses the first item I carry and am high enough level for, where
-- levels gives the level an item needs. A weapon oil is an enchant on my main hand, not an
-- aura. iconItem is the item to picture it by, when not the first.
ns.BUFF_CONSUMABLES = {
  {
    name = "Well Fed", note = "any buff food", cost = "$", items = BUFF_FOODS, levels = FOOD_LEVELS,
    iconItem = 20452, buffs = FOOD_BUFFS, defaults = { solo = true, group = true, raid = true },
  },
  {
    name = "Rumsey Rum Black Label", note = "+15 Stamina", cost = "$", items = { 21151 }, buffs = { 25804 },
    defaults = { raid = true },
  },
  {
    name = "Elixir of Greater Intellect", cost = "$$", items = { 9179 }, buffs = { 11396 },
    defaults = { raid = true },
  },
  {
    name = "Greater Mageblood Elixir", note = "mana per 5", cost = "$$", items = { 250341 }, buffs = { 1250948 },
    defaults = { raid = true },
  },
  {
    name = "Flask of Distilled Wisdom", cost = "$$$", items = { 13511 }, buffs = { 17627 },
    defaults = {},
  },
  {
    name = "Brilliant Mana Oil", note = "on your weapon", cost = "$$", items = { 20748 }, enchant = 2629,
    defaults = { raid = true },
  },
}

-- Potions to carry, with how many I want in each context
ns.CARRIED_CONSUMABLES = {
  {
    name = "Major Mana Potion", note = "at least 5 / 10 in raids", cost = "$$", item = 13444,
    wanted = { solo = 5, group = 5, raid = 10 }, defaults = { group = true, raid = true },
  },
  {
    name = "Major Healing Potion", note = "at least 3", cost = "$", item = 13446,
    wanted = { solo = 3, group = 3, raid = 3 }, defaults = {},
  },
}

-- The item to picture a consumable by when I carry none
function ns.PictureItem(consumable)
  return consumable.iconItem or consumable.item or consumable.items[1]
end

function ns.ConsumableContext(isInGroup, isInRaid)
  if isInRaid then return "raid" end
  return isInGroup and "group" or "solo"
end

-- choices maps a consumable's name to the contexts ticked or unticked; one not chosen keeps
-- its default.
function ns.IsConsumableWanted(consumable, context, choices)
  local chosen = choices and choices[consumable.name]
  if chosen and chosen[context] ~= nil then return chosen[context] end
  return consumable.defaults[context] == true
end

-- When a buff runs out: 0 for a permanent one, nil when it is missing or runs low
local function ExpirationOf(consumable, now, look)
  if consumable.enchant then
    local expiration = look.enchantExpiration(consumable.enchant)
    if expiration and expiration - now >= ns.BUFF_RENEW_SECONDS then return expiration end
    return nil
  end
  for _, spellID in ipairs(consumable.buffs) do
    local expiration = look.expirationOf(spellID)
    if expiration and (expiration == 0 or expiration - now >= ns.BUFF_RENEW_SECONDS) then return expiration end
  end
  return nil
end

-- The first of its items I carry and can use, and how many I carry
local function FirstUsable(consumable, look)
  for _, itemID in ipairs(consumable.items) do
    local count = look.countOf(itemID)
    local isHighEnough = not consumable.levels or consumable.levels[itemID] <= look.level
    if count > 0 and isHighEnough then return itemID, count end
  end
  return nil, 0
end

-- The reminders for this context, in list order, and when a buff I have starts to count as
-- missing, nil if never. look gives expirationOf(spellID), enchantExpiration(enchantID),
-- countOf(itemID), the number I carry, and my level. A buff reminder has the item to use,
-- if any, and its count; a carried one has and wants a count.
function ns.ConsumableReminders(context, choices, now, look)
  local reminders, nextDue = {}, nil
  for _, consumable in ipairs(ns.BUFF_CONSUMABLES) do
    if ns.IsConsumableWanted(consumable, context, choices) then
      local expiration = ExpirationOf(consumable, now, look)
      if not expiration then
        local itemID, count = FirstUsable(consumable, look)
        reminders[#reminders + 1] = { consumable = consumable, item = itemID, count = count }
      elseif expiration > 0 then
        nextDue = math.min(nextDue or math.huge, expiration - ns.BUFF_RENEW_SECONDS)
      end
    end
  end
  for _, consumable in ipairs(ns.CARRIED_CONSUMABLES) do
    if ns.IsConsumableWanted(consumable, context, choices) then
      local have, wanted = look.countOf(consumable.item), consumable.wanted[context]
      if have < wanted then
        reminders[#reminders + 1] = { consumable = consumable, count = have, wanted = wanted }
      end
    end
  end
  return reminders, nextDue
end
