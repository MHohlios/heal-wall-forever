-- HealWall: "<Spell> ready" in the middle of the screen, with a sound, as a watched spell
-- comes off cooldown.
--
-- The game makes spell cooldowns secret in combat, but never my own casts. So my
-- successful cast of a watched spell starts one timer for its cooldown: the game's own out
-- of combat when it can be read, otherwise the one it last gave out of combat, learned so
-- talents count, or else the cooldown in Alerts.lua. A cooldown reset early in combat
-- still alerts at the usual time. Nothing runs between alerts: a C_Timer
-- for each running cooldown, and an animation that fades each alert.
local _, ns = ...
local UI = ns.UI

local RISE = 140           -- how far above the screen's middle, clear of my character
local ICON_SIZE = 34
local PADDING, GAP = 6, 10
local HEIGHT = ICON_SIZE + 2 * PADDING
local STACK_GAP = 6        -- between alerts showing at once, the later above
local MAX_ALERTS = 3       -- showing at once
local SHOWN_SECONDS, FADE_SECONDS = 2, 0.4
local GLOBAL_COOLDOWN = 1.5    -- a cooldown no longer than this is the global one, not the spell's
local GOLD = { 0.910, 0.769, 0.282 }
local TEXT_COLOR = { 1, 0.890, 0.541 }
local TEST_SPELL = "Prayer of Mending"

local timers = {}   -- by spell name, the timer of its running cooldown
-- By spell name, the rank just cast out of combat whose cooldown the game hadn't published
-- yet: the game updates it only after the cast's event, so it is read again as it changes
local unread = {}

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

-- The alerts, made as more show at once than ever before: the nth is the spell's icon and
-- "<Spell> ready" on a dark plate with a gold edge, n - 1 places up. They sit over every
-- window, the settings window included, and take no clicks.
local alerts = {}

local function CreateAlert(index)
  local alert = CreateFrame("Frame", "HealWallSpellAlert" .. index, UIParent)
  alert:SetFrameStrata("FULLSCREEN_DIALOG")
  alert:SetHeight(HEIGHT)
  alert:SetPoint("CENTER", UIParent, "CENTER", 0, RISE + (index - 1) * (HEIGHT + STACK_GAP))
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
  alert.fade = alert:CreateAnimationGroup()
  local fadeOut = alert.fade:CreateAnimation("Alpha")
  fadeOut:SetFromAlpha(1)
  fadeOut:SetToAlpha(0)
  fadeOut:SetStartDelay(SHOWN_SECONDS)
  fadeOut:SetDuration(FADE_SECONDS)
  alert.fade:SetScript("OnFinished", function() alert:Hide() end)
  return alert
end

-- The alert showing this spell, else the lowest free one, else, with all of them showing,
-- the one shown longest, so the stack stays on screen
local function AlertFor(spell)
  for _, alert in ipairs(alerts) do
    if alert:IsShown() and alert.spell == spell then return alert end
  end
  for _, alert in ipairs(alerts) do
    if not alert:IsShown() then return alert end
  end
  if #alerts < MAX_ALERTS then
    alerts[#alerts + 1] = CreateAlert(#alerts + 1)
    return alerts[#alerts]
  end
  local oldest = alerts[1]
  for _, alert in ipairs(alerts) do
    if alert.shownAt < oldest.shownAt then oldest = alert end
  end
  return oldest
end

-- Shows a spell's alert and plays the sound by its key, none for nil
local function ShowAlert(spell, sound)
  local alert = AlertFor(spell)
  alert.spell, alert.shownAt = spell, GetTime()
  alert.Icon:SetTexture(C_Spell.GetSpellTexture(spell.ranks[1]))
  alert.Text:SetText(spell.name .. " ready")
  alert:SetWidth(PADDING + ICON_SIZE + GAP + alert.Text:GetUnboundedStringWidth() + 2 * PADDING)
  alert.fade:Stop()
  alert:Show()
  alert.fade:Play()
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

-- Saved per character and spec group, as talents differ: each rank's cooldown as the game
-- last gave it out of combat in the spec in use, in seconds, talents and set bonuses
-- included, for casts in combat
local function LearnedCooldowns()
  HealWallCharDB.alertCooldownsBySpec = HealWallCharDB.alertCooldownsBySpec or { {}, {} }
  return HealWallCharDB.alertCooldownsBySpec[ns.ActiveSpecGroup()]
end

-- Seconds until a rank just cast is ready by the game's cooldown, out of combat, when it
-- can be read and isn't only the global one, learning its length; nil otherwise
local function GameCooldownLeft(spellID)
  if InCombatLockdown() then return nil end
  local cooldown = C_Spell.GetSpellCooldown(spellID)
  local start, duration = cooldown and cooldown.startTime, cooldown and cooldown.duration
  if start and not (issecretvalue(start) or issecretvalue(duration)) and duration > GLOBAL_COOLDOWN then
    LearnedCooldowns()[spellID] = duration
    return start + duration - GetTime()
  end
  return nil
end

local caster = CreateFrame("Frame")

-- Hears cooldown changes only while a cast's cooldown waits to be read
local function WatchUnread()
  if next(unread) then
    caster:RegisterEvent("SPELL_UPDATE_COOLDOWN")
  else
    caster:UnregisterEvent("SPELL_UPDATE_COOLDOWN")
  end
end

-- Alerts once the cooldown ends, if the spell is still watched then
local function StartCooldown(spell, seconds)
  if timers[spell.name] then timers[spell.name]:Cancel() end
  timers[spell.name] = C_Timer.NewTimer(seconds, function()
    timers[spell.name], unread[spell.name] = nil, nil
    WatchUnread()
    local row = WatchedRow(spell.name)
    if row and (InCombatLockdown() or not row.combatOnly) then ShowAlert(spell, row.sound) end
  end)
end

-- Starts the learned or listed cooldown until the game's can be read. A cast restarts it.
local function OnCast(spellID)
  if issecretvalue(spellID) then return end
  local spell = ns.ALERT_SPELL_OF_RANK[spellID]
  if not (spell and WatchedRow(spell.name)) then return end
  local seconds = GameCooldownLeft(spellID)
  StartCooldown(spell, seconds or LearnedCooldowns()[spellID] or spell.cooldowns[spellID])
  unread[spell.name] = not (seconds or InCombatLockdown()) and spellID or nil
  WatchUnread()
end

local function OnCooldownUpdate()
  for name, spellID in pairs(unread) do
    local seconds = GameCooldownLeft(spellID)
    if seconds then
      unread[name] = nil
      StartCooldown(ns.ALERT_SPELL_NAMED[name], seconds)
    end
  end
  WatchUnread()
end

caster:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
caster:SetScript("OnEvent", function(_, event, _, _, spellID)
  if event == "SPELL_UPDATE_COOLDOWN" then OnCooldownUpdate() else OnCast(spellID) end
end)
