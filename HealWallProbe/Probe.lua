-- HealWallProbe: test bars with real aura containers, the automatic tests, and /hwprobe.
-- Aura containers are all built out of combat: building or enabling one in combat is a
-- hard client error.
local _, ns = ...

local IsSecret = issecretvalue or function() return false end

local UNITS = { "player", "party1", "party2", "party3", "party4" }
local TRACKED = {}
for _, unit in ipairs(UNITS) do TRACKED[unit] = true end

local BAR_WIDTH, BAR_HEIGHT, ROW_GAP = 240, 34, 22
local ICON, SMALL_ICON = 18, 12
local MAX_AURAS = 40

-- Click label per dispel type, matching the PRD's example bindings
local CURE_LABELS = { Magic = "S5", Disease = "5", Curse = "C", Poison = "P" }
-- Priest cures by spell ID: Dispel Magic ranks, Cure and Abolish Disease
local PRIEST_CURES = { Magic = { 527, 988 }, Disease = { 528, 552 } }

local db
local anchor, roleHeader
local built = false
local buildErrors = {}
local reported = {}      -- observation keys already logged this session
local cureTypes = {}
local fight              -- { signals = {} } while in combat

local function Now() return time() end

-- Logs an observation once per session, so repeated aura updates don't flood the log
local function RecordOnce(key, testId, result, evidence, note)
  if reported[key] then return end
  reported[key] = true
  ns.Record(db, testId, result, evidence, Now(), note)
end

local function Joined(list)
  local parts = {}
  for _, value in ipairs(list) do parts[#parts + 1] = tostring(value) end
  return table.concat(parts, ",")
end

local function SecrecyOf(spellId)
  if not (C_Secrets and C_Secrets.GetSpellAuraSecrecy) then return "unavailable" end
  local ok, level = pcall(C_Secrets.GetSpellAuraSecrecy, spellId)
  if not ok or IsSecret(level) then return "unreadable" end
  return ns.SecrecyName(level, Enum and Enum.SecrecyLevel)
end

local function UpdateCureTypes()
  cureTypes = {}
  local _, class = UnitClass("player")
  if class ~= "PRIEST" then return end
  for dispelType, spellIds in pairs(PRIEST_CURES) do
    for _, id in ipairs(spellIds) do
      if IsSpellKnown(id) then cureTypes[dispelType] = true end
    end
  end
end

local function CureList()
  local list = {}
  for dispelType in pairs(cureTypes) do list[#list + 1] = dispelType end
  table.sort(list)
  return Joined(list)
end

-- ---------------------------------------------------------------------------
-- Reading auras, whenever the game lets addons read them

-- The aura at index, or nil and true when its details are secret
local function ReadAura(unit, index, filter)
  local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
  if not ok or aura == nil then return nil, not ok end
  if IsSecret(aura) or IsSecret(aura.spellId) then return nil, true end
  return aura
end

-- Calls fn for each readable aura, skipping secret or unreadable ones without
-- stopping. Returns true if any aura was skipped.
local function ForEachAura(unit, filter, fn)
  local skipped = false
  for index = 1, MAX_AURAS do
    local aura, secret = ReadAura(unit, index, filter)
    if aura then
      fn(aura)
    elseif secret then
      skipped = true
    else
      break
    end
  end
  return skipped
end

-- Whether the aura passes a filter string; nil when the game won't say
local function Passes(unit, aura, filter)
  local ok, filteredOut = pcall(C_UnitAuras.IsAuraFilteredOutByInstanceID, unit, aura.auraInstanceID, filter)
  if not ok or IsSecret(filteredOut) then return nil end
  return not filteredOut
end

local function Evidence(unit, aura)
  return {
    unit = unit,
    spellId = aura.spellId,
    name = aura.name,
    dispelType = aura.dispelName or "None",
    duration = aura.duration,
    applications = aura.applications,
    fromPlayer = aura.isFromPlayerOrPlayerPet and true or false,
    isBossAura = aura.isBossAura and true or false,
    isBossOrRoleAura = ns.IsBossOrRoleAura(aura),
    secrecy = SecrecyOf(aura.spellId),
    inCombat = InCombatLockdown() and true or false,
  }
end

local function ScanHarmful(unit)
  ForEachAura(unit, "HARMFUL", function(aura)
    local evidence = Evidence(unit, aura)
    evidence.raidPass = Passes(unit, aura, "HARMFUL|RAID")
    evidence.crowdControlPass = Passes(unit, aura, "HARMFUL|CROWD_CONTROL")
    evidence.weakenedSoulTraits = ns.MatchesWeakenedSoulTraits(aura)
    evidence.myCures = CureList()
    ns.NoteDebuff(db.debuffs, evidence, Now())

    local key = unit .. ":" .. aura.auraInstanceID
    if aura.spellId == ns.SPELL.WEAKENED_SOUL then
      local testId = evidence.fromPlayer and "ws_trait_match" or "ws_other_priest"
      RecordOnce(key .. ":ws", testId, evidence.weakenedSoulTraits and "yes" or "no", evidence)
    elseif evidence.weakenedSoulTraits then
      RecordOnce(key .. ":wsfalse", "ws_trait_false_match", "yes", evidence)
    end

    local curable = cureTypes[aura.dispelName] == true
    if next(cureTypes) and evidence.raidPass ~= nil then
      RecordOnce(key .. ":raid", "raid_only_dispellable", evidence.raidPass == curable and "yes" or "no", evidence)
    end
    if curable or evidence.raidPass then
      RecordOnce(key .. ":flags", "cc_boss_flags", "observed", evidence)
    end
  end)
end

local lastPrayerOfMendingCast

local function ScanHelpful(unit)
  ForEachAura(unit, "HELPFUL", function(aura)
    local key = unit .. ":" .. aura.auraInstanceID

    if aura.spellId == ns.SPELL.PRAYER_OF_MENDING_BUFF
      and aura.applications and aura.applications > 0 and aura.applications < ns.PRAYER_OF_MENDING_CHARGES then
      local evidence = Evidence(unit, aura)
      evidence.playerFilterPass = Passes(unit, aura, "HELPFUL|PLAYER")
      evidence.iCastOneInLastMinute = lastPrayerOfMendingCast ~= nil and GetTime() - lastPrayerOfMendingCast < 60
      local note = not evidence.fromPlayer and "Not marked mine: mine after a jump, or another Priest's?" or nil
      RecordOnce(key .. ":" .. aura.applications, "pom_mine_after_jump", evidence.fromPlayer and "yes" or "observed",
        evidence, note)
    elseif ns.RENEW_IDS[aura.spellId] and aura.isFromPlayerOrPlayerPet then
      local evidence = Evidence(unit, aura)
      evidence.playerFilterPass = Passes(unit, aura, "HELPFUL|PLAYER")
      evidence.secondsLeft = aura.expirationTime and math.floor(aura.expirationTime - GetTime()) or nil
      local ok = evidence.playerFilterPass and evidence.secondsLeft and evidence.secondsLeft > 0
      RecordOnce(key, "renew_mine", ok and "yes" or "no", evidence)
    end
  end)
end

local function ScanUnit(unit)
  if not UnitExists(unit) then return end
  ScanHarmful(unit)
  ScanHelpful(unit)
end

-- Once a session: can an addon read aura details in combat?
local function CheckCombatSecrecy()
  if reported["combat-secrecy"] then return end
  local secretAny, readable = false, false
  for _, filter in ipairs({ "HARMFUL", "HELPFUL" }) do
    local aura, secret = ReadAura("player", 1, filter)
    secretAny = secretAny or secret
    readable = readable or aura ~= nil
  end
  if not secretAny and not readable then return end   -- no auras to judge by yet
  local shouldBeSecret
  if C_Secrets and C_Secrets.ShouldAurasBeSecret then
    local ok, value = pcall(C_Secrets.ShouldAurasBeSecret)
    if ok and not IsSecret(value) then shouldBeSecret = value end
  end
  RecordOnce("combat-secrecy", "auras_secret_in_combat", secretAny and "yes" or "no",
    { readable = readable, shouldAurasBeSecret = shouldBeSecret })
end

-- ---------------------------------------------------------------------------
-- Aura containers

-- Aura buttons are set up when their first aura arrives, long after Build, so any
-- error re-records containers_built as "no"
local function NoteBuildError(message)
  buildErrors[#buildErrors + 1] = message
  if db then ns.Record(db, "containers_built", "no", { errors = buildErrors }, Now()) end
end

-- An initializeFrame function that gives each aura button its parts
local function IconBuilder(bar, size, parts)
  return function(button)
    local ok, err = pcall(function()
      button:SetSize(size, size)
      local icon = button:CreateTexture(nil, "ARTWORK")
      icon:SetAllPoints(button)
      icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      button:SetIcon(icon)

      if parts.duration then
        local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
        cooldown:SetAllPoints(button)
        cooldown:SetReverse(true)
        cooldown:SetHideCountdownNumbers(true)
        button:SetDurationCooldown(cooldown)
        local timeLeft = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        timeLeft:SetPoint("BOTTOM", button, "BOTTOM", 0, -1)
        button:SetDurationText(timeLeft, {})
      end
      if parts.count then
        local count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        count:SetPoint("TOPRIGHT", button, "TOPRIGHT", 2, 2)
        button:SetApplicationCount(count, {})
      end
      if parts.dispel then
        local border = button:CreateTexture(nil, "OVERLAY")
        border:SetAllPoints(button)
        button:AddDispelTypeTexture(border)
        local cure = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cure:SetPoint("TOPLEFT", button, "TOPLEFT", -1, 1)
        button:SetDispelTypeText(cure, { customDispelTextMap = CURE_LABELS })
      end
      if parts.spellName then
        local name = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        name:SetPoint("BOTTOM", bar, "BOTTOM", 0, 2)
        button:SetSpellName(name)
      end
      if parts.pulse then
        local glow = button:CreateTexture(nil, "OVERLAY")
        glow:SetAllPoints(button)
        glow:SetColorTexture(1, 1, 1)
        glow:SetAlpha(0)
        local flash = button:CreateAnimationGroup()
        local fade = flash:CreateAnimation("Alpha")
        fade:SetTarget(glow)
        fade:SetFromAlpha(0.9)
        fade:SetToAlpha(0)
        fade:SetDuration(0.8)
        button:AddAuraShownAnimation(flash)
      end
      if parts.tag then
        local tag = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        tag:SetPoint("TOP", button, "BOTTOM", 0, 0)
        tag:SetText(parts.tag)
      end
      if not parts.mouse and button.SetMouseClickEnabled then
        button:SetMouseClickEnabled(false)
        button:SetMouseMotionEnabled(false)
      end
    end)
    if not ok then NoteBuildError("icon " .. (parts.tag or "") .. ": " .. tostring(err)) end
  end
end

-- spec: key, filter, point (on the bar), x, y, growLeft, size, count, candidates, parts
local function AddContainer(bar, spec)
  local ok, err = pcall(function()
    local container = CreateFrame("AuraContainer", nil, bar, "CustomAuraContainerTemplate")
    container:SetPoint(spec.point, bar, spec.point, spec.x, spec.y)
    container:SetFrameLevel(bar:GetFrameLevel() + 5)
    -- Layout extras are optional: a missing one shouldn't cost the whole container
    pcall(function()
      container:SetFlowLayoutAnchorPoint(spec.point)
      local flow = AnchorUtil.FlowDirection
      container:SetFlowLayoutGrowthDirection(spec.growLeft and flow.Left or flow.Right, flow.Down)
    end)
    container:SetUnit(bar.unit)
    container:AddAuraGroup(spec.key, spec.filter, {
      maxFrameCount = spec.count or 1,
      candidateFilters = spec.candidates,
      initializeFrame = IconBuilder(bar, spec.size or ICON, spec.parts),
      layout = { elementWidth = spec.size or ICON, elementHeight = spec.size or ICON, elementSpacing = 2 },
    })
    container:SetEnabled(true)
  end)
  if not ok then NoteBuildError(spec.key .. ": " .. tostring(err)) end
end

local function Set(...)
  local set = {}
  for _, id in ipairs({ ... }) do set[id] = true end
  return set
end

local function AddAuraContainers(bar)
  local pom = Set(ns.SPELL.PRAYER_OF_MENDING_BUFF, ns.SPELL.PRAYER_OF_MENDING_CAST)
  -- Left end: Renew, then the two Weakened Soul variants
  AddContainer(bar, { key = "renew", filter = "HELPFUL|PLAYER", point = "TOPLEFT", x = 2, y = -2,
    candidates = { includeSpellIDs = ns.RENEW_IDS }, parts = { duration = true, tag = "R" } })
  AddContainer(bar, { key = "wsExact", filter = "HARMFUL", point = "TOPLEFT", x = 24, y = -2,
    candidates = { includeSpellIDs = Set(ns.SPELL.WEAKENED_SOUL) }, parts = { duration = true, tag = "ID" } })
  AddContainer(bar, { key = "wsTraits", filter = "HARMFUL", point = "TOPLEFT", x = 46, y = -2,
    candidates = {
      excludeDispelTypes = ns.WEAKENED_SOUL_EXCLUDED_DISPEL_TYPES,
      maxDuration = ns.WEAKENED_SOUL_MAX_DURATION,
      isFromPlayerOrPlayerPet = true,
      isBossOrRoleAura = false,
    },
    parts = { duration = true, tag = "T" } })
  -- Middle: anyone's Prayer of Mending, and a small one that must be mine
  AddContainer(bar, { key = "pom", filter = "HELPFUL", point = "TOP", x = -8, y = -1, size = 22,
    candidates = { includeSpellIDs = pom }, parts = { count = true, pulse = true } })
  AddContainer(bar, { key = "pomMine", filter = "HELPFUL|PLAYER", point = "TOP", x = 14, y = -1, size = SMALL_ICON,
    candidates = { includeSpellIDs = pom }, parts = { tag = "M" } })
  -- Right end: curable debuffs, newest layout as Milestone 3 plans, with tooltips left on
  AddContainer(bar, { key = "debuffs", filter = "HARMFUL|RAID", point = "TOPRIGHT", x = -2, y = -2, growLeft = true,
    count = 3, parts = { duration = true, dispel = true, mouse = true } })
  -- The first curable debuff's name. The container pools its buttons and shows whichever
  -- it acquires, so every button carries the name and only one is ever shown; its icon is 1px.
  AddContainer(bar, { key = "debuffName", filter = "HARMFUL|RAID", point = "BOTTOM", x = 0, y = 0, size = 1,
    parts = { spellName = true } })
  -- Below the bar: curable crowd control, and curable boss or role debuffs
  AddContainer(bar, { key = "crowdControl", filter = "HARMFUL|RAID|CROWD_CONTROL", point = "BOTTOMLEFT",
    x = 20, y = -(SMALL_ICON + 2), size = SMALL_ICON, count = 3, parts = {} })
  AddContainer(bar, { key = "bossOrRole", filter = "HARMFUL|RAID", point = "BOTTOMRIGHT",
    x = -2, y = -(SMALL_ICON + 2), size = SMALL_ICON, count = 3, growLeft = true,
    candidates = { isBossOrRoleAura = true }, parts = {} })
end

-- ---------------------------------------------------------------------------
-- Bars and the role-order header

local function UpdateHealth(bar)
  bar.health:SetMinMaxValues(0, UnitHealthMax(bar.unit))
  bar.health:SetValue(UnitHealth(bar.unit))
end

local function Label(parent, text, point, relativePoint, x, y)
  local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint(point, parent, relativePoint, x, y)
  label:SetText(text)
  return label
end

local bars = {}

local function CreateBar(unit, index)
  local bar = CreateFrame("Button", "HealWallProbeBar" .. index, anchor, "SecureUnitButtonTemplate")
  bar.unit = unit
  bar:SetSize(BAR_WIDTH, BAR_HEIGHT)
  bar:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(index - 1) * (BAR_HEIGHT + ROW_GAP) - 4)
  -- Harmless click action, so test 4 can tell whether a click reached the bar
  bar:SetAttribute("unit", unit)
  bar:SetAttribute("type1", "target")
  bar:RegisterForClicks("AnyUp")
  RegisterUnitWatch(bar)

  local background = bar:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints(bar)
  background:SetColorTexture(0, 0, 0, 0.6)
  bar.health = CreateFrame("StatusBar", nil, bar)
  bar.health:SetAllPoints(bar)
  bar.health:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  bar.health:SetStatusBarColor(0.15, 0.55, 0.2)

  Label(bar, unit, "RIGHT", "LEFT", -4, 0)
  Label(bar, "CC", "TOPLEFT", "BOTTOMLEFT", 2, -2)
  Label(bar, "B", "TOPRIGHT", "BOTTOMRIGHT", -44, -2)
  AddAuraContainers(bar)
  UpdateHealth(bar)
  bars[unit] = bar
end

local function CreateRoleHeader()
  roleHeader = CreateFrame("Frame", "HealWallProbeRoleHeader", anchor, "SecurePartyHeaderTemplate")
  roleHeader:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 40, -4)
  roleHeader:SetAttribute("template", "SecureUnitButtonTemplate")
  roleHeader:SetAttribute("initialConfigFunction", [[ self:SetWidth(110) self:SetHeight(14) ]])
  roleHeader:SetAttribute("point", "TOP")
  roleHeader:SetAttribute("showPlayer", true)
  roleHeader:SetAttribute("showParty", true)
  roleHeader:SetAttribute("groupBy", "ASSIGNEDROLE")
  roleHeader:SetAttribute("groupingOrder", "TANK,HEALER,DAMAGER,NONE")
  roleHeader:Show()
  Label(anchor, "Role order", "BOTTOMLEFT", "TOPRIGHT", 40, -16)
end

local function RoleOf(unit)
  local role = UnitGroupRolesAssigned(unit)
  if IsSecret(role) then return "secret" end
  return role or "NONE"
end

-- Roles of the header's buttons, in the order it shows them; labels each button
local function HeaderRoles()
  local roles = {}
  for index = 1, 5 do
    local child = roleHeader:GetAttribute("child" .. index)
    local unit = child and child:IsShown() and child:GetAttribute("unit")
    if unit then
      roles[#roles + 1] = RoleOf(unit)
      child.roleText = child.roleText or Label(child, "", "LEFT", "LEFT", 2, 0)
      child.roleText:SetText(roles[#roles] .. "  " .. unit)
    end
  end
  return roles
end

local function CheckRoles()
  if InCombatLockdown() or not IsInGroup() or not roleHeader then return end
  local roles = { RoleOf("player") }
  for index = 1, GetNumSubgroupMembers() do roles[#roles + 1] = RoleOf("party" .. index) end
  local assigned = ns.AnyRoleAssigned(roles)
  RecordOnce("roles:" .. Joined(roles), "roles_assigned", assigned and "yes" or "no",
    { roles = Joined(roles), groupSize = #roles })
  local order = HeaderRoles()
  if assigned then
    RecordOnce("rolesort:" .. Joined(order), "roles_sort", ns.RolesInOrder(order) and "yes" or "no",
      { shownOrder = Joined(order) })
  end
end

local function CreateAnchor()
  anchor = CreateFrame("Frame", "HealWallProbeFrame", UIParent)
  anchor:SetSize(BAR_WIDTH, 16)
  local position = db.position
  if position then
    anchor:SetPoint(position.point, UIParent, position.point, position.x, position.y)
  else
    anchor:SetPoint("LEFT", UIParent, "LEFT", 80, 120)
  end
  anchor:SetMovable(true)
  anchor:EnableMouse(true)
  anchor:RegisterForDrag("LeftButton")
  anchor:SetScript("OnDragStart", anchor.StartMoving)
  anchor:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, _, x, y = self:GetPoint(1)
    db.position = { point = point, x = x, y = y }
  end)
  Label(anchor, "HealWallProbe (drag here)", "LEFT", "LEFT", 0, 0)
end

local function Build()
  if built or InCombatLockdown() then return end
  built = true
  CreateAnchor()
  for index, unit in ipairs(UNITS) do CreateBar(unit, index) end
  CreateRoleHeader()
  if #buildErrors == 0 then ns.Record(db, "containers_built", "yes", { errors = buildErrors }, Now()) end
end

-- ---------------------------------------------------------------------------
-- Slash command

local function PrintSummary()
  local pending = ns.PendingTests(db)
  print(("HealWallProbe: %d of %d tests have a result."):format(#ns.TESTS - #pending, #ns.TESTS))
  for _, test in ipairs(pending) do
    print(("  pending [%s] %s: %s"):format(test.kind, test.id, test.question))
  end
end

-- Records every aura on the player, for the campfire test
local function SnapshotPlayerAuras()
  if InCombatLockdown() then
    print("HealWallProbe: rest at the campfire out of combat, then try again.")
    return
  end
  local auras = {}
  local skipped = false
  for _, filter in ipairs({ "HARMFUL", "HELPFUL" }) do
    skipped = ForEachAura("player", filter, function(aura)
      local evidence = Evidence("player", aura)
      evidence.harmful = filter == "HARMFUL"
      evidence.permanent = aura.duration == 0
      auras[#auras + 1] = evidence
    end) or skipped
  end
  ns.Record(db, "campfire", "observed", { auras = auras, skippedUnreadable = skipped }, Now())
  print(("HealWallProbe: recorded %d auras on you for the campfire test."):format(#auras))
end

SLASH_HWPROBE1 = "/hwprobe"
SlashCmdList.HWPROBE = function(message)
  if message:lower():match("^%s*camp") then
    SnapshotPlayerAuras()
    return
  end
  ns.ShowChecklist(ns.VisualTestsFor({ unknown = true }))
  PrintSummary()
end

-- ---------------------------------------------------------------------------
-- Events

local handlers = {}

function handlers.ADDON_LOADED(name)
  if name ~= "HealWallProbe" then return end
  db = ns.InitDB(HealWallProbeDB)
  HealWallProbeDB = db
  ns.db = db
end

function handlers.PLAYER_LOGIN()
  UpdateCureTypes()
  local secrecy = SecrecyOf(ns.SPELL.WEAKENED_SOUL)
  local known = secrecy ~= "unavailable" and secrecy ~= "unreadable"
  local result = not known and "observed" or (secrecy == "NeverSecret" and "yes" or "no")
  RecordOnce("ws-secrecy", "ws_never_secret", result, { secrecy = secrecy })
  Build()
end

function handlers.SPELLS_CHANGED()
  UpdateCureTypes()
end

-- Raises the fight signal for an aura; one that can't be read makes every question worth asking
local function NoteAuraSignal(aura)
  if IsSecret(aura) or IsSecret(aura.spellId) or IsSecret(aura.isHarmful) then
    fight.signals.unknown = true
    return
  end
  local signal = ns.SignalForAura(aura.spellId)
  if signal then fight.signals[signal] = true end
  if aura.isHarmful then fight.signals.debuff = true end
end

-- Auras already up at the pull, such as a Prayer of Mending cast beforehand, count too
function handlers.PLAYER_REGEN_DISABLED()
  fight = { signals = {} }
  for _, unit in ipairs(UNITS) do
    for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
      if ForEachAura(unit, filter, NoteAuraSignal) then fight.signals.unknown = true end
    end
  end
end

function handlers.PLAYER_REGEN_ENABLED()
  Build()
  for _, unit in ipairs(UNITS) do ScanUnit(unit) end
  CheckRoles()
  if not fight then return end
  local tests = ns.VisualTestsFor(fight.signals)
  fight = nil
  if #tests > 0 then ns.ShowChecklist(tests) end
end

function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellId)
  if unit ~= "player" then return end
  if IsSecret(spellId) then
    if fight then fight.signals.unknown = true end
    return
  end
  if spellId == ns.SPELL.PRAYER_OF_MENDING_CAST then lastPrayerOfMendingCast = GetTime() end
  local signal = ns.SignalForCast(spellId)
  if fight and signal then fight.signals[signal] = true end
end

-- Auras added in combat, whoever cast them (another Priest's shield, a jumped Prayer of Mending)
local function NoteAddedAuras(updateInfo)
  for _, aura in ipairs(updateInfo and updateInfo.addedAuras or {}) do NoteAuraSignal(aura) end
end

function handlers.UNIT_AURA(unit, updateInfo)
  if not TRACKED[unit] or not db then return end
  if InCombatLockdown() then
    if fight then NoteAddedAuras(updateInfo) end
    if unit == "player" then CheckCombatSecrecy() end
  end
  ScanUnit(unit)
end

local function UpdateAllHealth()
  for _, bar in pairs(bars) do UpdateHealth(bar) end
end

function handlers.UNIT_HEALTH(unit)
  if bars[unit] then UpdateHealth(bars[unit]) end
end
handlers.UNIT_MAXHEALTH = handlers.UNIT_HEALTH

function handlers.GROUP_ROSTER_UPDATE()
  UpdateAllHealth()
  -- Give the secure header a moment to re-sort before reading its order
  C_Timer.After(1, CheckRoles)
end
handlers.PLAYER_ROLES_ASSIGNED = handlers.GROUP_ROSTER_UPDATE
handlers.PLAYER_ENTERING_WORLD = UpdateAllHealth

local events = CreateFrame("Frame")
for event in pairs(handlers) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
