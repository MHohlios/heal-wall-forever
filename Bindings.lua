-- HealWall: the pure decisions behind click bindings.
--
-- A click is a modifier prefix and a button suffix, as secure buttons name their
-- attributes: "1" is Left, "shift-5" is Shift + Button 5. A binding is
-- { action = "target" }, { action = "focus" }, { action = "menu" } or
-- { action = "spell", spell = name, rank = n },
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
  if binding.action == "target" or binding.action == "focus" then return binding.action end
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

-- A character's clicks are saved in one of two shapes. Shared: charDB.bindings, one set for
-- both specs. Separate, when charDB.clicksPerSpec is true: charDB.bindingsBySpec[group], a
-- set for each spec group. These two read and write the set a spec group uses; it is nil
-- until something is saved.
function ns.BindingsFor(charDB, group)
  if charDB.clicksPerSpec then return charDB.bindingsBySpec[group] end
  return charDB.bindings
end

function ns.SaveBindings(charDB, group, bindings)
  if charDB.clicksPerSpec then
    charDB.bindingsBySpec[group] = bindings
  else
    charDB.bindings = bindings
  end
end

local function SameBindings(first, second)
  local function Matches(a, b)
    for click, binding in pairs(a) do
      local other = b[click]
      if not other or other.action ~= binding.action or other.spell ~= binding.spell
          or other.rank ~= binding.rank then
        return false
      end
    end
    return true
  end
  return Matches(first, second) and Matches(second, first)
end

-- Versions before clicksPerSpec kept a set per spec group, and the first ones a single
-- charDB.bindings. Two sets that differ stay separate; anything else becomes the shared
-- set. Shared mode never keeps bindingsBySpec, so finding it there means an older version
-- ran since and moved the clicks back into it.
function ns.MigrateBindings(charDB)
  local bySpec = charDB.bindingsBySpec
  if charDB.clicksPerSpec or (charDB.clicksPerSpec == false and not bySpec) then return end
  local first, second = bySpec and bySpec[1], bySpec and bySpec[2]
  charDB.clicksPerSpec = first ~= nil and second ~= nil and not SameBindings(first, second)
  if charDB.clicksPerSpec then return end
  charDB.bindings = charDB.bindings or first or second
  charDB.bindingsBySpec = nil
end

-- Fills in the starter set when a spec group has no saved clicks, once the spellbook has
-- been read. Saved clicks, even an empty set, are kept.
function ns.EnsureBindings(charDB, group, book)
  if ns.BindingsFor(charDB, group) == nil and #book.names > 0 then
    ns.SaveBindings(charDB, group, ns.StarterBindings(book))
  end
end

local function CopyBindings(bindings)
  local copy = {}
  for click, binding in pairs(bindings) do
    copy[click] = { action = binding.action, spell = binding.spell, rank = binding.rank }
  end
  return copy
end

-- Gives each spec group its own copy of the shared clicks
function ns.SeparateBindings(charDB)
  local shared = charDB.bindings
  charDB.clicksPerSpec = true
  charDB.bindingsBySpec = { shared, shared and CopyBindings(shared) }
  charDB.bindings = nil
end

-- Makes one spec group's clicks the shared ones, dropping the other group's
function ns.ShareBindings(charDB, group)
  charDB.bindings = charDB.bindingsBySpec[group]
  charDB.clicksPerSpec = false
  charDB.bindingsBySpec = nil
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

-- What the settings window calls spec groups 1 and 2, from each one's main talent tree (nil
-- when there isn't one): "Holy" and "Discipline", "Spec 1" without a tree, or
-- "Holy (spec 1)" and "Holy (spec 2)" when both have the same one
function ns.SpecNames(firstTree, secondTree)
  if firstTree and firstTree == secondTree then
    return { firstTree .. " (spec 1)", secondTree .. " (spec 2)" }
  end
  return { firstTree or "Spec 1", secondTree or "Spec 2" }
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

local ACTION_NAMES = { target = "Target", focus = "Focus", menu = "Menu" }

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
-- bound click: { modifier, rows }, each row { button, text, rank, spellID }. Target, Focus
-- and Menu rows have no rank or spell ID, nor does a spell the character doesn't know.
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

local ROLE_NAMES = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }
local ROLE_TAGS = { TANK = "T", HEALER = "H" }

-- A member's role, "TANK", "HEALER" or "DAMAGER", from the role they set or a role check
-- gave them, nil for none. The raid leader's Main Tank mark counts as tank.
function ns.GroupRole(assigned, raidRole)
  if raidRole == "MAINTANK" then return "TANK" end
  return ROLE_NAMES[assigned] and assigned or nil
end

-- The letter a bar shows after the name: T for a tank, H for a healer, else nil
function ns.RoleTag(role) return ROLE_TAGS[role] end

-- The click tooltip's lines under the name: "Level 60 Priest", with "??" for a level the
-- game doesn't give, or only "Level 60" without a class or creature kind, then " · Tank"
-- with a role; then the zone. Either is nil when unknown.
function ns.ClickTooltipInfo(level, kind, zone, role)
  local knownLevel = level and level > 0 and level
  local info
  if kind then
    info = "Level " .. (knownLevel or "??") .. " " .. kind
  elseif knownLevel then
    info = "Level " .. knownLevel
  end
  if info and ROLE_NAMES[role] then info = info .. " · " .. ROLE_NAMES[role] end
  if zone == "" then zone = nil end
  return info, zone
end

-- The corner of the game's default tooltip spot a tooltip anchors to, given the spot's own
-- anchor point and offsets. Matches GameTooltip_SetDefaultAnchor: a corner stays, any other
-- point becomes the corner its offsets lean toward.
function ns.DefaultTooltipCorner(point, offsetX, offsetY)
  if point == "TOPLEFT" or point == "TOPRIGHT" or point == "BOTTOMLEFT" or point == "BOTTOMRIGHT" then return point end
  local topBottom = offsetY > 0 and "TOP" or "BOTTOM"
  local rightLeft = offsetX > 0 and "RIGHT" or "LEFT"
  if point == "TOP" or point == "BOTTOM" then return point .. rightLeft end
  if point == "LEFT" or point == "RIGHT" then return topBottom .. point end
  return topBottom .. rightLeft
end
