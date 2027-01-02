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

-- A consumable's items are those that give it, and clicking uses the first I carry and am
-- high enough level for, where levels gives the level each item needs. copyID is Forever's
-- second item of the same name and effect, when there is one; every copy needs level 1.
local COPY_LEVEL = 1

local function LevelsOf(itemID, level, copyID)
  local levels = { [itemID] = level }
  if copyID then levels[copyID] = COPY_LEVEL end
  return levels
end

-- A buff on me from one item, needing level, or its copy
local function Buff(name, cost, itemID, level, buffID, copyID)
  return {
    name = name, cost = cost, items = { itemID, copyID }, levels = LevelsOf(itemID, level, copyID), buffs = { buffID },
  }
end

-- A weapon oil: an enchant on my main hand, not an aura
local function Oil(name, cost, itemID, level, enchantID, copyID)
  return {
    name = name, cost = cost, items = { itemID, copyID }, levels = LevelsOf(itemID, level, copyID),
    enchant = enchantID,
  }
end

-- A potion to carry, wanted as many as its row wants in each context, the copy counted too
local MANA_POTIONS = { solo = 5, group = 5, raid = 10 }
local HEALING_POTIONS = { solo = 3, group = 3, raid = 3 }
local function Potion(name, cost, itemID, wanted, copyID)
  return { name = name, cost = cost, items = { itemID, copyID }, wanted = wanted }
end

ns.ANY_BUFF_FOOD = "Any buff food"

-- The Consumables page's rows by type, each with the items its pull-down offers. Elixirs
-- stack, so three rows pick from them. A consumable is known by its name.
local FOOD = {
  name = "Food",
  choices = {
    {
      name = ns.ANY_BUFF_FOOD, cost = "$", items = BUFF_FOODS, levels = FOOD_LEVELS, iconItem = 20452,
      buffs = FOOD_BUFFS,
    },
    Buff("Nightfin Soup", "$", 13931, 35, 1249520),
    Buff("Runn Tum Tuber Surprise", "$", 18254, 35, 1248421),
  },
}
local ALCOHOL = {
  name = "Alcohol",
  choices = {
    Buff("Rumsey Rum Black Label", "$", 21151, 0, 25804),
    Buff("Rumsey Rum Dark", "$", 21114, 0, 25722, 287972),
    Buff("Rumsey Rum Light", "$", 20709, 0, 25037),
    Buff("Gordok Green Grog", "$", 18269, 0, 22789),
  },
}
local ELIXIR = {
  name = "Elixir",
  choices = {
    Buff("Elixir of Wisdom", "$", 3383, 10, 3166),
    Buff("Elixir of Greater Intellect", "$$", 9179, 37, 11396),
    Buff("Mageblood Elixir", "$", 20007, 40, 24363),
    Buff("Greater Mageblood Elixir", "$$", 250341, 55, 1250948),
    Buff("Arcane Elixir", "$$", 9155, 37, 11390),
    Buff("Greater Arcane Elixir", "$$$", 13454, 47, 17539),
    Buff("Elixir of Shadow Power", "$$", 9264, 40, 11474),
    Buff("Elixir of Fortitude", "$", 250334, 45, 1250928),
  },
}
local FLASK = {
  name = "Flask",
  choices = {
    Buff("Flask of Distilled Wisdom", "$$$", 13511, 50, 17627),
    Buff("Flask of Supreme Power", "$$$", 13512, 50, 17628),
  },
}
local WEAPON_OIL = {
  name = "Weapon oil",
  choices = {
    Oil("Lesser Mana Oil", "$", 20747, 40, 2625),
    Oil("Brilliant Mana Oil", "$$", 20748, 45, 2629),
    Oil("Lesser Wizard Oil", "$", 20746, 30, 2626, 287979),
    Oil("Wizard Oil", "$", 20750, 40, 2627),
    Oil("Brilliant Wizard Oil", "$$", 20749, 45, 2628),
  },
}
local MANA_POTION = {
  name = "Mana potion",
  choices = {
    Potion("Major Mana Potion", "$$", 13444, MANA_POTIONS),
    Potion("Superior Mana Potion", "$", 13443, MANA_POTIONS, 288897),
  },
}
local HEALING_POTION = {
  name = "Healing potion",
  choices = {
    Potion("Major Healing Potion", "$", 13446, HEALING_POTIONS),
    Potion("Superior Healing Potion", "$", 3928, HEALING_POTIONS, 288896),
  },
}
ns.CONSUMABLE_ROWS = { FOOD, ALCOHOL, ELIXIR, ELIXIR, ELIXIR, FLASK, WEAPON_OIL, MANA_POTION, HEALING_POTION }

ns.CONSUMABLES = {}
for _, rowType in ipairs({ FOOD, ALCOHOL, ELIXIR, FLASK, WEAPON_OIL, MANA_POTION, HEALING_POTION }) do
  for _, consumable in ipairs(rowType.choices) do ns.CONSUMABLES[consumable.name] = consumable end
end

-- Each row's pick before rows had pull-downs, the name its ticks were saved under then when
-- not the pick's, and the contexts that wanted it unless ticked otherwise
local FIRST_ROWS = {
  { item = ns.ANY_BUFF_FOOD, savedAs = "Well Fed", defaults = { solo = true, group = true, raid = true } },
  { item = "Rumsey Rum Black Label", defaults = { raid = true } },
  { item = "Elixir of Greater Intellect", defaults = { raid = true } },
  { item = "Greater Mageblood Elixir", defaults = { raid = true } },
  { defaults = {} },
  { item = "Flask of Distilled Wisdom", defaults = {} },
  { item = "Brilliant Mana Oil", defaults = { raid = true } },
  { item = "Major Mana Potion", defaults = { group = true, raid = true } },
  { item = "Major Healing Potion", defaults = {} },
}

-- A spec's first rows, each { type, item, contexts }, from choices saved before rows had
-- pull-downs: a consumable's name mapped to the contexts ticked or unticked
function ns.FirstConsumableRows(choices)
  local rows = {}
  for index, first in ipairs(FIRST_ROWS) do
    local chosen = choices and choices[first.savedAs or first.item] or {}
    local contexts = {}
    for _, where in ipairs(ns.CONTEXTS) do
      local isWanted = chosen[where]
      if isWanted == nil then isWanted = first.defaults[where] == true end
      contexts[where] = isWanted
    end
    rows[index] = { type = ns.CONSUMABLE_ROWS[index].name, item = first.item, contexts = contexts }
  end
  return rows
end

-- The item to picture a consumable by when I carry none
function ns.PictureItem(consumable)
  return consumable.iconItem or consumable.items[1]
end

function ns.ConsumableContext(isInGroup, isInRaid)
  if isInRaid then return "raid" end
  return isInGroup and "group" or "solo"
end

-- The consumable a row reminds me of in this context, nil for None or an unticked context
local function WantedIn(row, context)
  return row.contexts[context] and ns.CONSUMABLES[row.item] or nil
end

-- Whether a row above this one already reminds me of the same consumable
local function IsWantedAbove(rows, index, context, consumable)
  for above = 1, index - 1 do
    if WantedIn(rows[above], context) == consumable then return true end
  end
  return false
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

-- The reminders for this context from a spec's rows, in row order, a consumable picked twice
-- once, and when a buff I have starts to count as missing, nil if never. look gives
-- expirationOf(spellID), enchantExpiration(enchantID), countOf(itemID), the number I carry,
-- and my level. A buff reminder has the item to use, if any, and its count; a potion's has
-- and wants a count.
function ns.ConsumableReminders(context, rows, now, look)
  local reminders, nextDue = {}, nil
  for index, row in ipairs(rows) do
    local consumable = WantedIn(row, context)
    if consumable and not IsWantedAbove(rows, index, context, consumable) then
      if consumable.wanted then
        local have, wanted = 0, consumable.wanted[context]
        for _, itemID in ipairs(consumable.items) do have = have + look.countOf(itemID) end
        if have < wanted then
          reminders[#reminders + 1] = { consumable = consumable, count = have, wanted = wanted }
        end
      else
        local expiration = ExpirationOf(consumable, now, look)
        if not expiration then
          local itemID, count = FirstUsable(consumable, look)
          reminders[#reminders + 1] = { consumable = consumable, item = itemID, count = count }
        elseif expiration > 0 then
          nextDue = math.min(nextDue or math.huge, expiration - ns.BUFF_RENEW_SECONDS)
        end
      end
    end
  end
  return reminders, nextDue
end
