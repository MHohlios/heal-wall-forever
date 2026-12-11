-- HealWall: the pure decisions behind click bindings.
--
-- A click is a modifier prefix and a button suffix, as secure buttons name their
-- attributes: "1" is Left, "shift-5" is Shift + Button 5. A binding is
-- { action = "target" }, { action = "menu" } or { action = "spell", spell = name, rank = n },
-- where a nil rank means Latest rank. A click with no binding does nothing.
--
-- The spellbook is the character's known helpful spells and cures: book.names in spellbook order,
-- and book.ranks[name], each { rank = n, spellID = id }, highest rank first.
local _, ns = ...

-- short: how a debuff icon's cure label names the click, such as "S5" for Shift + Button 5
ns.BUTTONS = {
  { suffix = "1", label = "Left", short = "L" },
  { suffix = "2", label = "Right", short = "R" },
  { suffix = "3", label = "Middle", short = "M" },
  { suffix = "4", label = "Button 4", short = "4" },
  { suffix = "5", label = "Button 5", short = "5" },
}

ns.MODIFIERS = {
  { prefix = "", label = "Plain", short = "" },
  { prefix = "shift-", label = "Shift", short = "S" },
  { prefix = "ctrl-", label = "Ctrl", short = "C" },
  { prefix = "alt-", label = "Alt", short = "A" },
}

-- The cures the D8 warning checks, in the order it names them, with the debuff type each cures
local CURES = {
  { spell = "Abolish Disease", dispelType = "Disease" },
  { spell = "Cure Disease", dispelType = "Disease" },
  { spell = "Dispel Magic", dispelType = "Magic" },
}
local CURE_DISPEL_TYPE = {}
for _, cure in ipairs(CURES) do CURE_DISPEL_TYPE[cure.spell] = cure.dispelType end

-- Each click's first known spell, in order of preference: a Holy Priest's HealBot setup.
-- A rank is kept when the spellbook knows it, otherwise the click casts Latest rank.
local STARTER_SPELLS = {
  ["1"] = { { spell = "Flash Heal" } },
  ["2"] = { { spell = "Prayer of Mending" } },
  ["3"] = { { spell = "Greater Heal" }, { spell = "Heal" }, { spell = "Lesser Heal" } },
  ["4"] = { { spell = "Renew" } },
  ["5"] = { { spell = "Abolish Disease" }, { spell = "Cure Disease" } },
  ["shift-1"] = { { spell = "Flash Heal", rank = 1 } },
  ["shift-2"] = { { spell = "Prayer of Healing" } },
  ["shift-3"] = { { spell = "Contingency Plan" } },
  ["shift-5"] = { { spell = "Dispel Magic" } },
}
local STARTER_ACTIONS = {
  ["ctrl-1"] = "target",
  ["ctrl-2"] = "menu",
}

-- Dispel Magic can also target enemies, so the game may not call it helpful
function ns.IsCure(spell)
  return CURE_DISPEL_TYPE[spell] ~= nil
end

function ns.NewSpellbook()
  return { names = {}, ranks = {} }
end

-- Adds one known spell rank. subName is the spellbook's "Rank 3"; when it holds no
-- number, because the spell has no ranks or its text isn't loaded yet, ranks count up
-- in the order the spellbook lists them, lowest first.
function ns.AddKnownSpell(book, name, subName, spellID)
  local ranks = book.ranks[name]
  if not ranks then
    ranks = {}
    book.ranks[name] = ranks
    book.names[#book.names + 1] = name
  end
  local rankFromText = tonumber(subName:match("%d+"))
  ranks[#ranks + 1] = { rank = rankFromText or #ranks + 1, spellID = spellID, hasRankText = rankFromText ~= nil }
  table.sort(ranks, function(a, b) return a.rank > b.rank end)
end

-- The ranks the rank dropdown offers after Latest rank: only those named by the
-- spellbook, so a spell with no ranks, such as Cure Disease, offers none
function ns.ChoosableRanks(book, spell)
  local choosable = {}
  for _, known in ipairs(book.ranks[spell] or {}) do
    if known.hasRankText then choosable[#choosable + 1] = known.rank end
  end
  return choosable
end

-- The spell ID a spell binding casts, or nil when that spell or rank isn't known
function ns.ResolveSpellID(book, binding)
  local ranks = book.ranks[binding.spell]
  if not ranks then return nil end
  if not binding.rank then return ranks[1].spellID end
  for _, known in ipairs(ranks) do
    if known.rank == binding.rank then return known.spellID end
  end
  return nil
end

-- The secure "type" attribute and, for a spell, the spell ID, or nil for a click that
-- does nothing
function ns.ClickAction(book, binding)
  if not binding then return nil end
  if binding.action == "target" then return "target" end
  if binding.action == "menu" then return "togglemenu" end
  local spellID = ns.ResolveSpellID(book, binding)
  if spellID then return "spell", spellID end
  return nil
end

function ns.StarterBindings(book)
  local bindings = {}
  for click, action in pairs(STARTER_ACTIONS) do
    bindings[click] = { action = action }
  end
  for click, choices in pairs(STARTER_SPELLS) do
    for _, choice in ipairs(choices) do
      if book.ranks[choice.spell] then
        local binding = { action = "spell", spell = choice.spell, rank = choice.rank }
        if not ns.ResolveSpellID(book, binding) then binding.rank = nil end
        bindings[click] = binding
        break
      end
    end
  end
  return bindings
end

-- The active talent spec group, 1 or 2, from the game's C_SpecializationInfo; 1 when the
-- game doesn't say
function ns.ReadSpecGroup(specInfo)
  local GetActiveSpecGroup = specInfo and specInfo.GetActiveSpecGroup
  return GetActiveSpecGroup and GetActiveSpecGroup() or 1
end

-- Each spec group keeps its own bindings, in charDB.bindingsBySpec[group]. Bindings saved
-- before that, in charDB.bindings, move to the group active when they are first loaded.
-- A group's first load fills in the starter set, once the spellbook has been read.
-- Saved bindings, even an empty set, are kept.
function ns.EnsureBindings(charDB, group, book)
  charDB.bindingsBySpec = charDB.bindingsBySpec or {}
  if charDB.bindings ~= nil then
    charDB.bindingsBySpec[group] = charDB.bindings
    charDB.bindings = nil
  end
  if charDB.bindingsBySpec[group] == nil and #book.names > 0 then
    charDB.bindingsBySpec[group] = ns.StarterBindings(book)
  end
  return charDB.bindingsBySpec[group]
end

-- The name of the talent tree with the most points, from a list of { name, points }; nil
-- when no tree has points, when the top two tie, or when the game names the tree for the
-- player's class (className) instead of for a tree
function ns.MainTreeName(trees, className)
  local main, runnerUpPoints = nil, 0
  for _, tree in ipairs(trees) do
    if not main or tree.points > main.points then
      if main then runnerUpPoints = main.points end
      main = tree
    elseif tree.points > runnerUpPoints then
      runnerUpPoints = tree.points
    end
  end
  if not main or main.points == 0 or main.points == runnerUpPoints then return nil end
  if main.name == className then return nil end
  return main.name
end

-- The bindings screen's top line, such as "Clicks for Holy (spec 2)". treeName is the
-- spec's main talent tree, or nil when there isn't one.
function ns.SpecLabel(group, treeName)
  if treeName then return "Clicks for " .. treeName .. " (spec " .. group .. ")" end
  return "Clicks for spec " .. group
end

-- Known cures, in a fixed order, that no click casts
function ns.UncoveredCures(book, bindings)
  local bound = {}
  for _, binding in pairs(bindings) do
    if binding.spell then bound[binding.spell] = true end
  end

  local uncovered = {}
  for _, cure in ipairs(CURES) do
    if book.ranks[cure.spell] and not bound[cure.spell] then uncovered[#uncovered + 1] = cure.spell end
  end
  return uncovered
end

-- The cure label each debuff type's icons show, such as { Magic = "S5", Disease = "5" }: the
-- first click, in bindings-screen order, that casts a known cure for that type. A type with
-- no such click maps to "", so its icons show no label rather than the game's own symbol.
function ns.CureLabels(book, bindings)
  local labels = {}
  for _, cure in ipairs(CURES) do labels[cure.dispelType] = "" end
  for _, modifier in ipairs(ns.MODIFIERS) do
    for _, button in ipairs(ns.BUTTONS) do
      local binding = bindings[modifier.prefix .. button.suffix]
      local dispelType = binding and CURE_DISPEL_TYPE[binding.spell]
      if dispelType and labels[dispelType] == "" and ns.ResolveSpellID(book, binding) then
        labels[dispelType] = modifier.short .. button.short
      end
    end
  end
  return labels
end

-- The D8 warning naming the cures UncoveredCures found, or "" when there are none
function ns.UncoveredCuresWarning(cures)
  if #cures == 0 then return "" end
  local pronoun = #cures == 1 and "it" or "them"
  return "You know " .. table.concat(cures, " and ") .. " but no click casts " .. pronoun .. "."
end

-- How many of a modifier's five clicks are bound
function ns.CountBound(bindings, prefix)
  local count = 0
  for _, button in ipairs(ns.BUTTONS) do
    if bindings[prefix .. button.suffix] then count = count + 1 end
  end
  return count
end

local ACTION_NAMES = { target = "Target", menu = "Menu" }

-- What a spell click casts: "Rank 7 (latest)" for Latest rank, "Rank 1" for a fixed rank,
-- "" for a spell without ranks and "Not known" when the spellbook lacks it
local function RankText(book, binding, spellID)
  if not spellID then return "Not known" end
  if binding.rank then return "Rank " .. binding.rank end
  local latest = book.ranks[binding.spell][1]
  if latest.hasRankText then return "Rank " .. latest.rank .. " (latest)" end
  return ""
end

-- The click tooltip's groups, in bindings-screen order, leaving out modifiers with no
-- bound click: { modifier, rows }, each row { button, text, rank, spellID }. Target and
-- Menu rows have no rank or spell ID, nor does a spell the character doesn't know.
function ns.ClickTooltipGroups(book, bindings)
  local groups = {}
  for _, modifier in ipairs(ns.MODIFIERS) do
    local rows = {}
    for _, button in ipairs(ns.BUTTONS) do
      local binding = bindings[modifier.prefix .. button.suffix]
      if binding and binding.action == "spell" then
        local spellID = ns.ResolveSpellID(book, binding)
        rows[#rows + 1] = {
          button = button.label, text = binding.spell, rank = RankText(book, binding, spellID), spellID = spellID,
        }
      elseif binding then
        rows[#rows + 1] = { button = button.label, text = ACTION_NAMES[binding.action], rank = "" }
      end
    end
    if #rows > 0 then groups[#groups + 1] = { modifier = modifier, rows = rows } end
  end
  return groups
end

-- The prefix of the modifier group the next click uses: "" with none held, nil with more
-- than one, since no click is bound to a combination
function ns.HeldModifierPrefix(shift, ctrl, alt)
  local held = {}
  if shift then held[#held + 1] = "shift-" end
  if ctrl then held[#held + 1] = "ctrl-" end
  if alt then held[#held + 1] = "alt-" end
  if #held > 1 then return nil end
  return held[1] or ""
end

-- The side of the display the click tooltip goes on, "right" or "left": right when it
-- fits there, otherwise whichever side has more room. Every value is in screen pixels.
function ns.ClickTooltipSide(displayLeft, displayRight, tooltipWidth, screenWidth)
  local roomRight = screenWidth - displayRight
  if roomRight >= tooltipWidth or roomRight >= displayLeft then return "right" end
  return "left"
end
