-- Which consumables I want where I am, and which of them I lack
local ns = {}
assert(loadfile("Buffs.lua"))("HealWall", ns)
assert(loadfile("Consumables.lua"))("HealWall", ns)

local NOW = 1000
local PERMANENT = 0
local NIGHTFIN_SOUP, DUMPLINGS, WOLF_STEAK, PROWLER_STEAK = 13931, 20452, 18045, 238637
local WELL_FED = 1249520   -- Nightfin Soup's buff
local INTELLECT_ELIXIR, INTELLECT = 9179, 11396
local MANA_OIL, MANA_OIL_ENCHANT = 20748, 2629
local MANA_POTION = 13444

-- The names of the reminders for this context, each with its item and count or have/want.
-- have maps spell IDs to expiration times, enchant is the main hand's { enchantID,
-- expiration } and bags maps item IDs to counts.
local function Reminders(context, have, options)
  options = options or {}
  local reminders, nextDue = ns.ConsumableReminders(context, options.choices, NOW, {
    expirationOf = function(spellID) return (have or {})[spellID] end,
    enchantExpiration = function(enchantID)
      local enchant = options.enchant
      return enchant and enchant[1] == enchantID and enchant[2] or nil
    end,
    countOf = function(itemID) return (options.bags or {})[itemID] or 0 end,
    level = options.level or 60,
  })
  local shown = {}
  for _, reminder in ipairs(reminders) do
    local text = reminder.consumable.name
    if reminder.wanted then
      text = text .. " " .. reminder.count .. "/" .. reminder.wanted
    elseif reminder.item then
      text = text .. " " .. reminder.item .. "×" .. reminder.count
    else
      text = text .. " none"
    end
    shown[#shown + 1] = text
  end
  return shown, nextDue
end

describe("where I am", function()
  it("is solo alone, a group in a party and a raid in a raid", function()
    assert.equal("solo", ns.ConsumableContext(false, false))
    assert.equal("group", ns.ConsumableContext(true, false))
    assert.equal("raid", ns.ConsumableContext(true, true))
  end)
end)

describe("the consumables I want", function()
  it("keeps the pricey ones to raids by default", function()
    assert.same({ "Well Fed none" }, (Reminders("solo")))
    assert.same({ "Well Fed none", "Major Mana Potion 0/5" }, (Reminders("group")))
    assert.same({
      "Well Fed none", "Rumsey Rum Black Label none", "Elixir of Greater Intellect none",
      "Greater Mageblood Elixir none", "Brilliant Mana Oil none", "Major Mana Potion 0/10",
    }, (Reminders("raid")))
  end)

  it("follows what I tick and untick, leaving the rest at their defaults", function()
    local choices = {
      ["Well Fed"] = { solo = false },
      ["Flask of Distilled Wisdom"] = { solo = true },
      ["Major Healing Potion"] = { solo = true },
    }
    assert.same({ "Flask of Distilled Wisdom none", "Major Healing Potion 0/3" },
      (Reminders("solo", nil, { choices = choices })))
    assert.same({ "Well Fed none", "Major Mana Potion 0/5" }, (Reminders("group", nil, { choices = choices })))
  end)
end)

describe("buffs on me", function()
  it("counts any buff food as Well Fed, and eats the best food I carry", function()
    assert.same({}, (Reminders("solo", { [WELL_FED] = PERMANENT })))
    local bags = { [WOLF_STEAK] = 4, [NIGHTFIN_SOUP] = 2, [DUMPLINGS] = 1 }
    assert.same({ "Well Fed 20452×1" }, (Reminders("solo", nil, { bags = bags })))
  end)

  it("eats the best food I'm high enough level for, never one I can't eat yet", function()
    local bags = { [PROWLER_STEAK] = 5, [DUMPLINGS] = 2, [NIGHTFIN_SOUP] = 3 }
    assert.same({ "Well Fed 238637×5" }, (Reminders("solo", nil, { bags = bags, level = 55 })))
    assert.same({ "Well Fed 20452×2" }, (Reminders("solo", nil, { bags = bags, level = 54 })))
    assert.same({ "Well Fed 13931×3" }, (Reminders("solo", nil, { bags = bags, level = 44 })))
    assert.same({ "Well Fed none" }, (Reminders("solo", nil, { bags = bags, level = 34 })))
  end)

  it("counts the subclass 8 foods' buffs as Well Fed, whatever they're called", function()
    assert.same({}, (Reminders("solo", { [1225778] = PERMANENT })))   -- Prowler Steak
    assert.same({}, (Reminders("solo", { [1225780] = PERMANENT })))   -- Sunrise Omelette
    assert.same({}, (Reminders("solo", { [470367] = PERMANENT })))    -- Smoked Redgill
    assert.same({}, (Reminders("solo", { [470361] = PERMANENT })))    -- Darkclaw Bisque
  end)

  it("eats Smoked Redgill at level 35", function()
    assert.same({ "Well Fed 232438×2" }, (Reminders("solo", nil, { bags = { [232438] = 2 }, level = 35 })))
  end)

  it("counts a buff with under 2 minutes left as missing, and says when the next runs low", function()
    local choices = { ["Elixir of Greater Intellect"] = { solo = true } }
    local bags = { [INTELLECT_ELIXIR] = 4 }
    local missing, nextDue = Reminders("solo", { [WELL_FED] = NOW + 900, [INTELLECT] = NOW + 119 },
      { choices = choices, bags = bags })
    assert.same({ "Elixir of Greater Intellect 9179×4" }, missing)
    assert.equal(NOW + 780, nextDue)

    missing, nextDue = Reminders("solo", { [WELL_FED] = NOW + 900, [INTELLECT] = NOW + 120 }, { choices = choices })
    assert.same({}, missing)
    assert.equal(NOW, nextDue)
  end)

  it("looks for Brilliant Mana Oil on my main hand, not in my auras", function()
    local raidOnly = { ["Well Fed"] = { raid = false }, ["Rumsey Rum Black Label"] = { raid = false },
      ["Elixir of Greater Intellect"] = { raid = false }, ["Greater Mageblood Elixir"] = { raid = false },
      ["Major Mana Potion"] = { raid = false } }
    local function Oil(enchant)
      return Reminders("raid", nil, { choices = raidOnly, enchant = enchant, bags = { [MANA_OIL] = 2 } })
    end
    assert.same({ "Brilliant Mana Oil 20748×2" }, (Oil(nil)))
    assert.same({ "Brilliant Mana Oil 20748×2" }, (Oil({ 2628, NOW + 1800 })))   -- another oil
    assert.same({ "Brilliant Mana Oil 20748×2" }, (Oil({ MANA_OIL_ENCHANT, NOW + 60 })))
    local missing, nextDue = Oil({ MANA_OIL_ENCHANT, NOW + 1800 })
    assert.same({}, missing)
    assert.equal(NOW + 1680, nextDue)
  end)
end)

describe("potions to carry", function()
  it("wants more in raids, and is content with enough", function()
    local wellFed = { [WELL_FED] = PERMANENT }
    assert.same({ "Major Mana Potion 3/5" }, (Reminders("group", wellFed, { bags = { [MANA_POTION] = 3 } })))
    assert.same({}, (Reminders("group", wellFed, { bags = { [MANA_POTION] = 5 } })))
    local raid = { ["Rumsey Rum Black Label"] = { raid = false }, ["Elixir of Greater Intellect"] = { raid = false },
      ["Greater Mageblood Elixir"] = { raid = false }, ["Brilliant Mana Oil"] = { raid = false } }
    assert.same({ "Major Mana Potion 5/10" },
      (Reminders("raid", wellFed, { choices = raid, bags = { [MANA_POTION] = 5 } })))
  end)
end)
