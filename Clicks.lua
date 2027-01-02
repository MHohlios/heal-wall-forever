-- HealWall: reads the spellbook and sets each bar's secure click attributes from the
-- character's bindings, the active talent spec's own when they are separate. The bar's "unit"
-- attribute makes every click cast on that player without changing the target.
local _, ns = ...

local bars = {}
local book = ns.NewSpellbook()
local specGroup = 1
local waitingNoticeShown = false
local appliedBook, appliedBindings = book, {}

local function ReadSpellbook()
  book = ns.NewSpellbook()
  local bank = Enum.SpellBookSpellBank.Player
  for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
    local lineInfo = C_SpellBook.GetSpellBookSkillLineInfo(line)
    for slot = lineInfo.itemIndexOffset + 1, lineInfo.itemIndexOffset + lineInfo.numSpellBookItems do
      local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
      if item.itemType == Enum.SpellBookItemType.Spell and not item.isPassive
          and (C_Spell.IsSpellHelpful(item.spellID) or ns.IsCure(item.name)) then
        ns.AddKnownSpell(book, item.name, item.subName, item.spellID)
      end
    end
  end
end

-- The bindings the active spec uses, empty until the spellbook has been read
function ns.ActiveBindings()
  return ns.BindingsFor(HealWallCharDB, specGroup) or {}
end

function ns.ActiveSpecGroup()
  return specGroup
end

local function ApplyTo(bar)
  local bindings = ns.ActiveBindings()
  for _, modifier in ipairs(ns.MODIFIERS) do
    for _, button in ipairs(ns.BUTTONS) do
      local click = modifier.prefix .. button.suffix
      local actionType, spellID = ns.ClickAction(book, bindings[click])
      bar:SetAttribute(modifier.prefix .. "type" .. button.suffix, actionType)
      bar:SetAttribute(modifier.prefix .. "spell" .. button.suffix, spellID)
    end
  end
end

-- The debuff icons' cure labels follow the bindings, applied at the same time. A copy of
-- what was applied is kept, so the click tooltip shows what clicks cast now, not changes
-- waiting for combat to end. Bindings are replaced, never changed in place.
local function ApplyToAll()
  waitingNoticeShown = false
  for _, bar in ipairs(bars) do ApplyTo(bar) end
  ns.SetCureLabels(ns.CureLabels(book, ns.ActiveBindings()))
  appliedBook, appliedBindings = book, {}
  for click, binding in pairs(ns.ActiveBindings()) do appliedBindings[click] = binding end
end

-- The spellbook and bindings the bars' clicks were last set from
function ns.AppliedClicks()
  return appliedBook, appliedBindings
end

-- Called once per bar as it is built, out of combat
function ns.AddClickBar(bar)
  bars[#bars + 1] = bar
  -- The bar acts on the release it registers for, whatever the game's cast on key down setting
  bar:SetAttribute("useOnKeyDown", false)
  ApplyTo(bar)
end

function ns.Spellbook()
  return book
end

-- Rereads the spellbook, so Latest rank follows newly trained ranks, picks the active
-- spec's bindings, and fills in the starter set when none are saved
local function LoadBindings()
  ReadSpellbook()
  specGroup = ns.ReadSpecGroup(C_SpecializationInfo)
  ns.EnsureBindings(HealWallCharDB, specGroup, book)
  ns.WhenOutOfCombat("bindings", ApplyToAll)
end

-- Applies saved binding changes. In combat the bars change when it ends.
local function ApplyChanges()
  if InCombatLockdown() and not waitingNoticeShown then
    waitingNoticeShown = true
    print("HealWall: binding changes apply when combat ends.")
  end
  ns.WhenOutOfCombat("bindings", ApplyToAll)
end

-- Saves one click's binding in the set the active spec uses, or clears it with nil
function ns.SetBinding(click, binding)
  local bindings = ns.ActiveBindings()
  bindings[click] = binding
  ns.SaveBindings(HealWallCharDB, specGroup, bindings)
  ApplyChanges()
end

-- Gives each spec its own copy of the shared bindings
function ns.SeparateClicks()
  ns.SeparateBindings(HealWallCharDB)
  ApplyChanges()
end

-- Uses the active spec's bindings in both specs
function ns.ShareClicks()
  ns.ShareBindings(HealWallCharDB, specGroup)
  ApplyChanges()
end

-- Replaces the bindings the active spec uses with the starter set for the current spellbook.
-- Until the spellbook has been read, the bindings stay as they are.
function ns.ResetBindings()
  if #book.names == 0 then return end
  ns.SaveBindings(HealWallCharDB, specGroup, ns.StarterBindings(book))
  ApplyChanges()
end

-- Called once at login, before the bars are built. Learning a spell or rank fires
-- SPELLS_CHANGED; SPELL_TEXT_UPDATE brings rank text that wasn't loaded yet. Switching
-- spec fires ACTIVE_TALENT_GROUP_CHANGED, and spending talent points PLAYER_TALENT_UPDATE.
-- The settings window's popups name a spec, so they close when it changes.
function ns.SetUpClicks()
  ns.MigrateBindings(HealWallCharDB)
  LoadBindings()
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("SPELLS_CHANGED")
  frame:RegisterEvent("SPELL_TEXT_UPDATE")
  frame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
  frame:RegisterEvent("PLAYER_TALENT_UPDATE")
  frame:SetScript("OnEvent", function()
    local previousGroup = specGroup
    LoadBindings()
    if specGroup ~= previousGroup then ns.HideBindingsPopups() end
    ns.RefreshSettings("Clicks")
    ns.RefreshSettings("Consumables")   -- it marks the spec in use
    ns.RefreshSettings("Alerts")        -- so does this, and it lists the spells I know
  end)
end
