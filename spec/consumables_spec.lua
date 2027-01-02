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
local MANA_POTION, SUPERIOR_MANA_POTION = 13444, 13443
local ELIXIRS = { 3, 4, 5 }   -- the Elixir rows

-- Today's rows, with the picks and ticks given changed: each row's index mapped to
-- { item, ticks }, where ticks such as "--x" are solo, group and raid, and item false is None
local function Rows(changes)
  local rows = ns.FirstConsumableRows(nil)
  for index, change in pairs(changes or {}) do
    if change[1] ~= nil then rows[index].item = change[1] or nil end
    if change[2] then
      for position, where in ipairs(ns.CONTEXTS) do
        rows[index].contexts[where] = change[2]:sub(position, position) == "x"
      end
    end
  end
  return rows
end

-- The names of the reminders for this context, each with its item and count or have/want.
-- have maps spell IDs to expiration times, enchant is the main hand's { enchantID,
-- expiration } and bags maps item IDs to counts.
local function Reminders(context, have, options)
  options = options or {}
  local reminders, nextDue = ns.ConsumableReminders(context, options.rows or Rows(), NOW, {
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

-- Each row's type and the names its pull-down offers
local function Choices()
  local choices = {}
  for index, rowType in ipairs(ns.CONSUMABLE_ROWS) do
    local names = {}
    for _, consumable in ipairs(rowType.choices) do names[#names + 1] = consumable.name end
    choices[index] = rowType.name .. ": " .. table.concat(names, ", ")
  end
  return choices
end

describe("where I am", function()
  it("is solo alone, a group in a party and a raid in a raid", function()
    assert.equal("solo", ns.ConsumableContext(false, false))
    assert.equal("group", ns.ConsumableContext(true, false))
    assert.equal("raid", ns.ConsumableContext(true, true))
  end)
end)

describe("the rows", function()
  it("go by type, three of them elixirs, each offering its type's items", function()
    local elixirs = "Elixir: Elixir of Wisdom, Elixir of Greater Intellect, Mageblood Elixir, "
      .. "Greater Mageblood Elixir, Arcane Elixir, Greater Arcane Elixir, Elixir of Shadow Power, Elixir of Fortitude"
    assert.same({
      "Food: Any buff food, Nightfin Soup, Runn Tum Tuber Surprise",
      "Alcohol: Rumsey Rum Black Label, Rumsey Rum Dark, Rumsey Rum Light, Gordok Green Grog",
      elixirs, elixirs, elixirs,
      "Flask: Flask of Distilled Wisdom, Flask of Supreme Power",
      "Weapon oil: Lesser Mana Oil, Brilliant Mana Oil, Lesser Wizard Oil, Wizard Oil, Brilliant Wizard Oil",
      "Mana potion: Major Mana Potion, Superior Mana Potion",
      "Healing potion: Major Healing Potion, Superior Healing Potion",
    }, Choices())
  end)

  it("start from today's picks and defaults, keeping the pricey ones to raids", function()
    assert.same({ "Any buff food none" }, (Reminders("solo")))
    assert.same({ "Any buff food none", "Major Mana Potion 0/5" }, (Reminders("group")))
    assert.same({
      "Any buff food none", "Rumsey Rum Black Label none", "Elixir of Greater Intellect none",
      "Greater Mageblood Elixir none", "Brilliant Mana Oil none", "Major Mana Potion 0/10",
    }, (Reminders("raid")))
  end)

  it("start from what I ticked and unticked before rows had pull-downs", function()
    local rows = ns.FirstConsumableRows({
      ["Well Fed"] = { solo = false },
      ["Flask of Distilled Wisdom"] = { solo = true },
      ["Greater Mageblood Elixir"] = { raid = false },
      ["Major Healing Potion"] = { solo = true },
    })
    local function Row(index) return { rows[index].type, rows[index].item, rows[index].contexts } end
    assert.same({ "Food", "Any buff food", { solo = false, group = true, raid = true } }, Row(1))
    assert.same({ "Elixir", "Greater Mageblood Elixir", { solo = false, group = false, raid = false } }, Row(4))
    assert.same({ "Elixir", nil, { solo = false, group = false, raid = false } }, Row(5))
    assert.same({ "Flask", "Flask of Distilled Wisdom", { solo = true, group = false, raid = false } }, Row(6))
    assert.same({ "Flask of Distilled Wisdom none", "Major Healing Potion 0/3" },
      (Reminders("solo", nil, { rows = rows })))
    assert.same({ "Any buff food none", "Major Mana Potion 0/5" }, (Reminders("group", nil, { rows = rows })))
  end)

  it("remind me of nothing when set to None, whatever they tick", function()
    local rows = Rows({ [1] = { false, "xxx" }, [8] = { false, "xxx" } })
    assert.same({}, (Reminders("solo", nil, { rows = rows })))
    assert.same({}, (Reminders("group", nil, { rows = rows })))
  end)

  it("remind me once of an elixir picked twice, wherever either wants it", function()
    local rows = Rows({
      [ELIXIRS[1]] = { "Elixir of Shadow Power", "--x" }, [ELIXIRS[2]] = { false },
      [ELIXIRS[3]] = { "Elixir of Shadow Power", "xxx" },
    })
    assert.same({ "Any buff food none", "Elixir of Shadow Power none" }, (Reminders("solo", nil, { rows = rows })))
    local raid = Reminders("raid", nil, { rows = rows })
    assert.same({ "Any buff food none", "Rumsey Rum Black Label none", "Elixir of Shadow Power none",
      "Brilliant Mana Oil none", "Major Mana Potion 0/10" }, raid)
  end)
end)

describe("buffs on me", function()
  it("counts any buff food as Well Fed, and eats the best food I carry", function()
    assert.same({}, (Reminders("solo", { [WELL_FED] = PERMANENT })))
    local bags = { [WOLF_STEAK] = 4, [NIGHTFIN_SOUP] = 2, [DUMPLINGS] = 1 }
    assert.same({ "Any buff food 20452×1" }, (Reminders("solo", nil, { bags = bags })))
  end)

  it("eats the best food I'm high enough level for, never one I can't eat yet", function()
    local bags = { [PROWLER_STEAK] = 5, [DUMPLINGS] = 2, [NIGHTFIN_SOUP] = 3 }
    assert.same({ "Any buff food 238637×5" }, (Reminders("solo", nil, { bags = bags, level = 55 })))
    assert.same({ "Any buff food 20452×2" }, (Reminders("solo", nil, { bags = bags, level = 54 })))
    assert.same({ "Any buff food 13931×3" }, (Reminders("solo", nil, { bags = bags, level = 44 })))
    assert.same({ "Any buff food none" }, (Reminders("solo", nil, { bags = bags, level = 34 })))
  end)

  it("counts the subclass 8 foods' buffs as Well Fed, whatever they're called", function()
    assert.same({}, (Reminders("solo", { [1225778] = PERMANENT })))   -- Prowler Steak
    assert.same({}, (Reminders("solo", { [1225780] = PERMANENT })))   -- Sunrise Omelette
    assert.same({}, (Reminders("solo", { [470367] = PERMANENT })))    -- Smoked Redgill
    assert.same({}, (Reminders("solo", { [470361] = PERMANENT })))    -- Darkclaw Bisque
  end)

  it("eats Smoked Redgill at level 35", function()
    assert.same({ "Any buff food 232438×2" }, (Reminders("solo", nil, { bags = { [232438] = 2 }, level = 35 })))
  end)

  it("wants a named food's own buff, eating that food", function()
    local rows = Rows({ [1] = { "Runn Tum Tuber Surprise" } })
    local bags = { [NIGHTFIN_SOUP] = 2, [18254] = 3 }
    assert.same({ "Runn Tum Tuber Surprise 18254×3" }, (Reminders("solo", { [WELL_FED] = PERMANENT },
      { rows = rows, bags = bags })))
    assert.same({}, (Reminders("solo", { [1248421] = PERMANENT }, { rows = rows })))
    assert.same({ "Runn Tum Tuber Surprise none" }, (Reminders("solo", nil, { rows = rows, bags = bags, level = 34 })))
  end)

  it("counts a buff with under 2 minutes left as missing, and says when the next runs low", function()
    local rows = Rows({ [ELIXIRS[1]] = { nil, "x--" } })
    local bags = { [INTELLECT_ELIXIR] = 4 }
    local missing, nextDue = Reminders("solo", { [WELL_FED] = NOW + 900, [INTELLECT] = NOW + 119 },
      { rows = rows, bags = bags })
    assert.same({ "Elixir of Greater Intellect 9179×4" }, missing)
    assert.equal(NOW + 780, nextDue)

    missing, nextDue = Reminders("solo", { [WELL_FED] = NOW + 900, [INTELLECT] = NOW + 120 }, { rows = rows })
    assert.same({}, missing)
    assert.equal(NOW, nextDue)
  end)

  it("looks for the weapon oil on my main hand, not in my auras", function()
    local oilOnly = Rows({ [1] = { false }, [2] = { false }, [3] = { false }, [4] = { false }, [8] = { false } })
    local function Oil(enchant)
      return Reminders("raid", nil, { rows = oilOnly, enchant = enchant, bags = { [MANA_OIL] = 2 } })
    end
    assert.same({ "Brilliant Mana Oil 20748×2" }, (Oil(nil)))
    assert.same({ "Brilliant Mana Oil 20748×2" }, (Oil({ 2628, NOW + 1800 })))   -- another oil
    assert.same({ "Brilliant Mana Oil 20748×2" }, (Oil({ MANA_OIL_ENCHANT, NOW + 60 })))
    local missing, nextDue = Oil({ MANA_OIL_ENCHANT, NOW + 1800 })
    assert.same({}, missing)
    assert.equal(NOW + 1680, nextDue)
  end)
end)

describe("Forever's second copies of an item", function()
  it("count and are used as the item, with the same buff, enchant or count", function()
    local rows = Rows({
      [1] = { false }, [2] = { "Rumsey Rum Dark", "xxx" }, [3] = { false }, [4] = { false },
      [7] = { "Lesser Wizard Oil", "xxx" }, [8] = { "Superior Mana Potion" },
      [9] = { "Superior Healing Potion", "xxx" },
    })
    -- Only copies, but for a Superior Mana Potion and enough Superior Healing Potions
    local bags = { [287972] = 2, [287979] = 1, [288897] = 3, [13443] = 1, [288896] = 4 }
    assert.same({ "Rumsey Rum Dark 287972×2", "Lesser Wizard Oil 287979×1", "Superior Mana Potion 4/10" },
      (Reminders("raid", nil, { rows = rows, bags = bags })))
  end)

  it("uses the level 1 copy of Lesser Wizard Oil below level 30, the original from 30", function()
    local rows = Rows({ [1] = { false }, [7] = { "Lesser Wizard Oil", "x--" } })
    local bags = { [20746] = 1, [287979] = 2 }
    assert.same({ "Lesser Wizard Oil 287979×2" }, (Reminders("solo", nil, { rows = rows, bags = bags, level = 20 })))
    assert.same({ "Lesser Wizard Oil 20746×1" }, (Reminders("solo", nil, { rows = rows, bags = bags, level = 30 })))
  end)
end)

describe("the level an item needs", function()
  it("keeps a click from an elixir or oil I'm not high enough level to use", function()
    local rows = Rows({ [1] = { false }, [3] = { "Elixir of Shadow Power", "x--" }, [7] = { "Wizard Oil", "x--" } })
    local bags = { [9264] = 2, [20750] = 1 }
    assert.same({ "Elixir of Shadow Power none", "Wizard Oil none" },
      (Reminders("solo", nil, { rows = rows, bags = bags, level = 39 })))
    assert.same({ "Elixir of Shadow Power 9264×2", "Wizard Oil 20750×1" },
      (Reminders("solo", nil, { rows = rows, bags = bags, level = 40 })))
  end)
end)

describe("potions to carry", function()
  local wellFed = { [WELL_FED] = PERMANENT }
  local potionsOnly = { [2] = { false }, [3] = { false }, [4] = { false }, [7] = { false } }

  it("wants more in raids, and is content with enough", function()
    assert.same({ "Major Mana Potion 3/5" }, (Reminders("group", wellFed, { bags = { [MANA_POTION] = 3 } })))
    assert.same({}, (Reminders("group", wellFed, { bags = { [MANA_POTION] = 5 } })))
    assert.same({ "Major Mana Potion 5/10" },
      (Reminders("raid", wellFed, { rows = Rows(potionsOnly), bags = { [MANA_POTION] = 5 } })))
  end)

  it("wants as many of whichever potion the row picks", function()
    local rows = Rows({
      [2] = { false }, [3] = { false }, [4] = { false }, [7] = { false },
      [8] = { "Superior Mana Potion" }, [9] = { "Superior Healing Potion", "--x" },
    })
    assert.same({ "Superior Mana Potion 4/10", "Superior Healing Potion 0/3" },
      (Reminders("raid", wellFed, { rows = rows, bags = { [SUPERIOR_MANA_POTION] = 4, [MANA_POTION] = 20 } })))
  end)
end)
