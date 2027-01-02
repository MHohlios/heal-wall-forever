-- HealWall: "<Spell> ready" in the middle of the screen, with a sound, as a watched spell
-- comes off cooldown.
--
-- The game makes spell cooldowns secret in combat, but never my own casts. So my
-- successful cast of a watched spell starts one timer for its cooldown: the game's own out
-- of combat when it can be read, the cooldown in Alerts.lua otherwise. A cooldown reset
-- early in combat still alerts at the usual time. Nothing runs between alerts: a C_Timer
-- for each running cooldown, and an animation that fades the alert.
local _, ns = ...
local UI = ns.UI

local RISE = 140           -- how far above the screen's middle, clear of my character
local ICON_SIZE = 34
local PADDING, GAP = 6, 10
local HEIGHT = ICON_SIZE + 2 * PADDING
local SHOWN_SECONDS, FADE_SECONDS = 2, 0.4
local GLOBAL_COOLDOWN = 1.5    -- a cooldown no longer than this is the global one, not the spell's
local GOLD = { 0.910, 0.769, 0.282 }
local TEXT_COLOR = { 1, 0.890, 0.541 }
local TEST_SPELL = "Prayer of Mending"

local timers = {}   -- by spell name, the timer of its running cooldown

-- Saved per character and spec group: the rows of the Alerts page, each { spell, sound,
-- combatOnly }, sound nil for None
function ns.AlertRowsFor(group)
  HealWallCharDB.alertsBySpec = HealWallCharDB.alertsBySpec or { {}, {} }
  return HealWallCharDB.alertsBySpec[group]
end

function ns.KnownAlertSpellsNow()
  return ns.KnownAlertSpells(C_SpellBook.IsSpellKnown)
end

-- Adds a row for the first spell I know that the list doesn't watch, if there is one
function ns.AddAlert(group)
  local rows = ns.AlertRowsFor(group)
  local spell = ns.NextAlertSpell(rows, ns.KnownAlertSpellsNow())
  if spell then rows[#rows + 1] = { spell = spell.name, sound = ns.NEW_ALERT_SOUND, combatOnly = true } end
end

-- Sets a row's spell, sound or combatOnly
function ns.SetAlert(group, index, key, value)
  ns.AlertRowsFor(group)[index][key] = value
end

function ns.RemoveAlert(group, index)
  table.remove(ns.AlertRowsFor(group), index)
end

-- The alert: the spell's icon and "<Spell> ready" on a dark plate with a gold edge
local alert = CreateFrame("Frame", "HealWallSpellAlert", UIParent)
alert:SetFrameStrata("HIGH")
alert:SetHeight(HEIGHT)
alert:SetPoint("CENTER", UIParent, "CENTER", 0, RISE)
alert:EnableMouse(false)
UI.Fill(alert, "BACKGROUND", { 0.047, 0.051, 0.063 }, 0.82):SetAllPoints()
UI.Border(alert, GOLD, 0.7)
alert.Icon = alert:CreateTexture(nil, "ARTWORK")
alert.Icon:SetSize(ICON_SIZE, ICON_SIZE)
alert.Icon:SetPoint("LEFT", PADDING, 0)
alert.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
alert.Text = UI.Text(alert, 17, TEXT_COLOR)
alert.Text:SetPoint("LEFT", alert.Icon, "RIGHT", GAP, 0)
alert:Hide()

-- Shows for 2 seconds, then fades and hides
local fade = alert:CreateAnimationGroup()
local fadeOut = fade:CreateAnimation("Alpha")
fadeOut:SetFromAlpha(1)
fadeOut:SetToAlpha(0)
fadeOut:SetStartDelay(SHOWN_SECONDS)
fadeOut:SetDuration(FADE_SECONDS)
fade:SetScript("OnFinished", function() alert:Hide() end)

-- Shows a spell's alert and plays the sound by its key, none for nil
local function ShowAlert(spell, sound)
  alert.Icon:SetTexture(C_Spell.GetSpellTexture(spell.ranks[1]))
  alert.Text:SetText(spell.name .. " ready")
  alert:SetWidth(PADDING + ICON_SIZE + GAP + alert.Text:GetUnboundedStringWidth() + 2 * PADDING)
  fade:Stop()
  alert:Show()
  fade:Play()
  local kit = ns.ALERT_SOUND_KITS[sound]
  if kit then PlaySound(kit, "Master") end
end

-- The alert of the first row of a spec group's list, or Prayer of Mending with a chime
function ns.ShowTestAlert(group)
  local row = ns.AlertRowsFor(group)[1]
  if row then return ShowAlert(ns.ALERT_SPELL_NAMED[row.spell], row.sound) end
  ShowAlert(ns.ALERT_SPELL_NAMED[TEST_SPELL], ns.NEW_ALERT_SOUND)
end

-- The spec in use's row for a spell, nil while it isn't watched
local function WatchedRow(name)
  for _, row in ipairs(ns.AlertRowsFor(ns.ActiveSpecGroup())) do
    if row.spell == name then return row end
  end
  return nil
end

-- Seconds until a rank just cast is ready: the game's cooldown when it can be read and isn't
-- only the global one, the listed cooldown otherwise
local function CooldownLeft(spell, spellID)
  if not InCombatLockdown() then
    local cooldown = C_Spell.GetSpellCooldown(spellID)
    local start, duration = cooldown and cooldown.startTime, cooldown and cooldown.duration
    if start and not (issecretvalue(start) or issecretvalue(duration)) and duration > GLOBAL_COOLDOWN then
      return start + duration - GetTime()
    end
  end
  return spell.cooldowns[spellID]
end

-- Alerts once the cooldown ends, if the spell is still watched then. A cast restarts it.
local function OnCast(spellID)
  if issecretvalue(spellID) then return end
  local spell = ns.ALERT_SPELL_OF_RANK[spellID]
  if not (spell and WatchedRow(spell.name)) then return end
  if timers[spell.name] then timers[spell.name]:Cancel() end
  timers[spell.name] = C_Timer.NewTimer(CooldownLeft(spell, spellID), function()
    timers[spell.name] = nil
    local row = WatchedRow(spell.name)
    if row and (InCombatLockdown() or not row.combatOnly) then ShowAlert(spell, row.sound) end
  end)
end

local caster = CreateFrame("Frame")
caster:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
caster:SetScript("OnEvent", function(_, _, _, _, spellID) OnCast(spellID) end)
