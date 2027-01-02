-- Loads HealWall outside the game: just enough WoW API for every TOC file to load.
local M = {}

M.ADDON = "HealWall"

-- Every call HealWall makes to the game, counted: M.calls is the number of stubbed API
-- functions and widget methods called. A stub calling another stub is one call. The memory
-- a stub allocates is the stand-in's, not HealWall's, so it is kept apart in M.stubKB.
M.calls, M.stubKB = 0, 0
local inStub = false   -- a stub is running, so calls it makes aren't HealWall's

local function LeaveStub(before, ...)
  inStub = false
  M.stubKB = M.stubKB + collectgarbage("count") - before
  return ...
end

-- Counting a function twice still counts each call once, as the outer count is in the stub
local function Counted(fn)
  return function(...)
    if inStub then return fn(...) end
    M.calls = M.calls + 1
    inStub = true
    return LeaveStub(collectgarbage("count"), fn(...))
  end
end

-- Runs HealWall's own code that a stub calls, such as a script, as HealWall's: its calls
-- are counted, and its allocations are taken back out of the stub's
local function AsHealWall(fn, ...)
  local wasInStub = inStub
  inStub = false
  local before = collectgarbage("count")
  fn(...)
  M.stubKB = M.stubKB - (collectgarbage("count") - before)
  inStub = wasInStub
end

-- Counts calls to a game object's methods, its capitalized functions
local function Count(object)
  for key, value in pairs(object) do
    if type(value) == "function" and type(key) == "string" and key:find("^%u") then object[key] = Counted(value) end
  end
  return object
end

-- Counts calls to the game API in _G: its capitalized functions, issecretvalue, and the
-- functions in its C_ namespaces and Settings. Load does this; a spec that stubs more of
-- the API after loading calls it again.
function M.CountGameCalls()
  for key, value in pairs(_G) do
    if type(value) == "function" and (key:find("^%u") or key == "issecretvalue") then
      _G[key] = Counted(value)
    elseif type(value) == "table" and (key:find("^C_") or key == "Settings") then
      Count(value)
    end
  end
end

-- Runs fn twice with the collector stopped, and measures the second run: the game calls it
-- made and the bytes HealWall allocated, the stand-ins' own allocations left out. The first
-- run leaves the strings it makes in place, so the bytes don't depend on which strings
-- happen to exist already. fn must leave things as it found them.
function M.Measure(fn)
  collectgarbage("collect")
  collectgarbage("stop")
  fn()
  local calls, stubKB, before = M.calls, M.stubKB, collectgarbage("count")
  fn()
  local kb = collectgarbage("count") - before - (M.stubKB - stubKB)
  collectgarbage("restart")
  return M.calls - calls, math.floor(kb * 1024 + 0.5)
end

local NewFrame, RunRestricted

-- Every frame's methods. A frame remembers its events, scripts and attributes. Any other
-- method returns a new frame, so textures and font strings can be made and set up too.
local frameMethods
do
  local frame = {}
  function frame:SetScript(script, fn) self.scripts[script] = fn end
  function frame:HookScript(script, fn)
    local original = self.scripts[script]
    self.scripts[script] = original and function(...) original(...) fn(...) end or fn
  end
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:UnregisterEvent(event) self.events[event], self.unitEvents[event] = nil, nil end
  -- The units it is for, to fire it for them alone with M.FireUnitEvent
  function frame:RegisterUnitEvent(event, ...)
    self.events[event] = true
    self.unitEvents[event] = { ... }
  end
  function frame:UnregisterAllEvents() self.events, self.unitEvents = {}, {} end
  function frame:SetAttribute(key, value) self.attributes[key] = value end
  -- A group header makes its buttons as they are asked for, each with a frame ref, and
  -- sizes them by its initial config, as the game's does
  function frame:GetAttribute(key)
    local child = key:match("^frameref%-(child%d+)$")
    if child then return self.attributes[child] end
    if self.attributes[key] == nil and key:find("^child%d+$") then
      local button = NewFrame()
      button.isProtected = true
      self.attributes[key] = button
      local config = self.attributes.initialConfigFunction
      if config then RunRestricted(config, button) end
    end
    return self.attributes[key]
  end
  -- An aura container records its groups and slots, and builds one button for each
  local function AuraButton(container, options)
    local button = NewFrame()
    button.frameLevel = container:GetFrameLevel() + 1   -- a new child sits above its parent
    -- Like the game, which denies HealWall an aura button while auras are secret
    function button.CanBeAccessedInContext() return not M.secretAuras end
    -- ...and forbids its scripts, so they can't be hooked
    function button.HookScript(_, script)
      error("Cannot assign script handler for '" .. script:lower() .. "' (cannot replace a forbidden script handler)")
    end
    function button:SetDurationText(text, textOptions)
      assert(not M.secretAuras, "SetDurationText on an aura button while auras are secret")
      self.durationText = { text = text, options = textOptions }
    end
    Count(button)
    if options.initializeFrame then AsHealWall(options.initializeFrame, button) end
    return button
  end
  function frame:AddAuraGroup(key, filter, options)
    self.groups = rawget(self, "groups") or {}
    self.groups[key] = { filter = filter, options = options, button = AuraButton(self, options) }
  end
  function frame:AddAuraSlot(key, filter, options)
    self.slots = rawget(self, "slots") or {}
    self.slots[key] = { filter = filter, options = options, button = AuraButton(self, options) }
    return self.slots[key].button
  end
  -- A button's textures, and those the game tints by dispel type with their options
  function frame:CreateTexture(_, layer)
    local texture = NewFrame()
    texture.isRegion = true
    texture.layer = layer
    self.textures = rawget(self, "textures") or {}
    self.textures[#self.textures + 1] = texture
    return texture
  end
  function frame.AddDispelTypeTexture(_, texture, options)
    texture.dispelTypeOptions = options
  end
  function frame:SetDispelTypeText(_, options) self.dispelTextOptions = options end
  -- The animation groups an aura button plays as it appears
  function frame:AddAuraShownAnimation(group)
    self.shownAnimations = rawget(self, "shownAnimations") or {}
    self.shownAnimations[#self.shownAnimations + 1] = group
  end
  function frame:SetApplicationCount(_, options) self.applicationCountOptions = options end
  function frame:SetUnit(unit) self.unit = unit end
  function frame:SetChecked(checked) self.checked = checked end
  function frame:GetChecked() return rawget(self, "checked") or false end
  function frame:SetEnabled(enabled) self.enabled = enabled end
  function frame:SetText(text) self.text = text end
  -- A table stands in for a secret value, which the game formats without reading: keep the
  -- arguments as they came
  function frame:SetFormattedText(format, ...)
    for index = 1, select("#", ...) do
      if type(select(index, ...)) == "table" then
        self.text, self.formatted = nil, { format, ... }
        return
      end
    end
    self.text, self.formatted = format:format(...), nil
  end
  -- The latest anchor, and every anchor by its point
  function frame:SetPoint(point, ...)
    self.anchor = { point, ... }
    self.points = rawget(self, "points") or {}
    self.points[point] = { ... }
  end
  function frame:SetAllPoints(target) self.allPoints = target end
  function frame:ClearAllPoints() self.anchor, self.points = nil, nil end
  function frame:GetParent() return rawget(self, "parent") end
  function frame:SetMouseClickEnabled(enabled) self.clicksEnabled = enabled end
  function frame:SetTextColor(...) self.textColor = { ... } end
  function frame:SetTexture(texture) self.texture = texture end
  -- Shown until hidden, as in the game. Parents are ignored here, so visible means shown.
  function frame:Show() self.hidden = false end
  function frame:Hide() self.hidden = true end
  function frame:SetShown(shown) self.hidden = not shown end
  function frame:IsShown() return not rawget(self, "hidden") end
  function frame:IsVisible() return self:IsShown() end
  -- Edges and size in its own scale, as a spec sets them, 0 otherwise. A frame whose
  -- layout is unresolved, as mid-layout in the game, reports no edges.
  local function Edge(field)
    return function(self)
      if rawget(self, "unresolved") then return nil end
      return rawget(self, field) or 0
    end
  end
  frame.GetLeft, frame.GetRight, frame.GetTop, frame.GetBottom =
    Edge("left"), Edge("right"), Edge("top"), Edge("bottom")
  function frame:GetWidth() return rawget(self, "width") or 0 end
  function frame:GetHeight() return rawget(self, "height") or 0 end
  function frame.GetStringHeight() return 0 end
  -- 5 pixels a character; a secret text's width is secret too
  function frame:GetUnboundedStringWidth()
    local text = rawget(self, "text")
    if type(text) ~= "string" then return text or 0 end
    return #text * 5
  end
  function frame:GetCenter() return rawget(self, "centerX") or 0, rawget(self, "centerY") or 0 end
  function frame:SetSize(width, height) self.width, self.height = width, height end
  function frame:SetWidth(width) self.width = width end
  function frame:SetHeight(height) self.height = height end
  function frame:RegisterForClicks(...) self.clicks = { ... } end
  function frame:SetDesaturated(desaturated) self.desaturated = desaturated end
  function frame:SetClampRectInsets(...) self.clampInsets = { ... } end
  function frame:SetAlpha(alpha) self.alpha = alpha end
  -- The game picks the alpha from a boolean it may keep secret: keep the arguments as they came
  function frame:SetAlphaFromBoolean(...) self.alphaFromBoolean = { ... } end
  function frame:SetFrameStrata(strata) self.strata = strata end
  function frame:SetColorTexture(...) self.color = { ... } end
  function frame:SetVertexColor(...) self.vertexColor = { ... } end
  -- A played animation group is a timer in M.timers, due once its longest animation ends,
  -- its start delay included
  function frame.CreateAnimationGroup()
    local group = NewFrame()
    group.animations = {}
    function group:CreateAnimation()
      local animation = NewFrame()
      function animation.SetDuration(_, seconds) animation.duration = seconds end
      function animation.SetStartDelay(_, seconds) animation.delay = seconds end
      self.animations[#self.animations + 1] = animation
      return Count(animation)
    end
    function group:Play()
      local duration = 0
      for _, animation in ipairs(self.animations) do
        duration = math.max(duration, (animation.delay or 0) + (animation.duration or 0))
      end
      self.due = M.now + duration
      M.timers[self] = true
    end
    function group:Stop() M.timers[self] = nil end
    function group.callback()
      M.timers[group] = nil
      if group.scripts.OnFinished then group.scripts.OnFinished(group) end
    end
    return Count(group)
  end
  -- The pointer is over a frame when a spec sets its mouseOver
  function frame:IsMouseOver() return rawget(self, "mouseOver") or false end
  function frame:EnableMouse(enabled) self.mouseEnabled = enabled end
  function frame:StartMoving() self.moving = true end
  function frame:StopMovingOrSizing() self.moving = false end
  function frame:GetEffectiveScale() return rawget(self, "scale") or 1 end
  function frame:SetFrameLevel(level) self.frameLevel = level end
  function frame:GetFrameLevel() return rawget(self, "frameLevel") or 0 end
  -- A status bar remembers its texture, color, range and value
  function frame:SetStatusBarTexture(texture) self.texture = texture end
  function frame:SetStatusBarColor(...) self.color = { ... } end
  function frame:SetMinMaxValues(min, max) self.range = { min, max } end
  -- A slider, like the game's, runs its OnValueChanged when the value changes
  function frame:SetValue(value)
    local changed = rawget(self, "value") ~= value
    self.value = value
    if changed and self.scripts.OnValueChanged then AsHealWall(self.scripts.OnValueChanged, self, value) end
  end
  function frame:GetStatusBarTexture()
    self.fill = rawget(self, "fill") or NewFrame()
    self.fill.isRegion = true
    return self.fill
  end
  function frame.CreateFontString()
    local fontString = NewFrame()
    fontString.isRegion = true
    return fontString
  end
  frameMethods = Count(frame)
end

-- WoW's methods are capitalized; a lowercase key is a field, such as a bar's unit, unset
-- until something sets it
local otherMethods = {}   -- by name, each method no frame defines
local FRAME = { __index = function(_, key)
  local method = frameMethods[key]
  if method or key:find("^%l") then return method end
  otherMethods[key] = otherMethods[key] or Counted(function() return NewFrame() end)
  return otherMethods[key]
end }

-- A new frame in M.frames, and in _G by its name if it has one. A spec or a stand-in that
-- gives one frame its own methods counts them with Count.
function NewFrame(name)
  local new = setmetatable({ scripts = {}, events = {}, unitEvents = {}, attributes = {} }, FRAME)
  M.frames[#M.frames + 1] = new
  if name then _G[name] = new end
  return new
end

-- Like the game, refuses to anchor a protected frame to a region: a texture or font string
local function RefuseRegionAnchor(method, target)
  assert(not (type(target) == "table" and rawget(target, "isRegion")),
    method .. " failed because[Cannot anchor protected frames to regions]")
end

-- Like the game, refuses an addon's changes to a protected frame in combat, and its anchors
-- to regions
local function Protect(frame)
  frame.isProtected = true
  local setPoint, setAllPoints = frame.SetPoint, frame.SetAllPoints
  function frame:SetPoint(point, relativeTo, ...)
    RefuseRegionAnchor("SetPoint", relativeTo)
    return setPoint(self, point, relativeTo, ...)
  end
  function frame:SetAllPoints(target)
    RefuseRegionAnchor("SetAllPoints", target)
    return setAllPoints(self, target)
  end
  for _, method in ipairs({ "SetAttribute", "Show", "Hide", "SetShown", "SetPoint", "SetSize", "SetAlpha" }) do
    local original = frame[method]
    frame[method] = function(...)
      assert(not M.inCombat, method .. " on a protected frame in combat")
      return original(...)
    end
  end
end

-- A protected frame as restricted code sees it, through the handle methods HealWall uses,
-- as Blizzard_RestrictedAddOnEnvironment/RestrictedFrames.lua defines them. Secure code
-- may change a protected frame in combat. Here it anchors only to another handle, which
-- must be protected too.
local function Handle(frame)
  assert(rawget(frame, "isProtected"), "Invalid frame handle")
  local handle = {}
  function handle.IsShown() return frame:IsShown() end
  function handle.GetHeight() return frame:GetHeight() end
  function handle.GetAttribute(_, name)
    local value = frame:GetAttribute(name)
    if type(value) ~= "table" then return value end
  end
  function handle.GetFrameRef(_, label)
    local target = frame:GetAttribute("frameref-" .. label)
    return target and Handle(target)
  end
  function handle.SetWidth(_, width) frameMethods.SetWidth(frame, width) end
  function handle.SetHeight(_, height) frameMethods.SetHeight(frame, height) end
  function handle.SetPoint(_, point, relative, relativePoint, x, y)
    assert(type(relative) == "table" and relative.frame, "Invalid relative frame handle")
    frameMethods.SetPoint(frame, point, relative.frame, relativePoint, x, y)
  end
  function handle.RunAttribute(_, name) RunRestricted(frame:GetAttribute(name), frame) end
  handle.frame = frame
  return handle
end

-- Like Blizzard_RestrictedAddOnEnvironment, runs a snippet with self and control as
-- handles, refusing any "function" in it and any global its environment lacks.
function RunRestricted(body, selfFrame, controlFrame)
  assert(not body:find("function"), "The function keyword is not permitted")
  local env = setmetatable({ max = math.max, min = math.min, floor = math.floor, ceil = math.ceil },
    { __index = function(_, name) error("restricted code has no " .. name) end })
  env.control = Handle(controlFrame or selfFrame)
  local chunk = assert(loadstring("local self = ...\n" .. body))
  setfenv(chunk, env)
  chunk(Handle(selfFrame))
end

-- Shows or hides a frame whose scripts a handler wraps, running the wrapping snippet as
-- its visibility changes
local function ShowWrapped(frame, shown)
  shown = not not shown
  if shown == frame:IsShown() then return end
  frameMethods.SetShown(frame, shown)
  for _, wrap in ipairs(frame.wraps[shown and "OnShow" or "OnHide"] or {}) do
    RunRestricted(wrap.body, frame, wrap.handler)
  end
end

-- SecureHandlerBaseTemplate's methods, as SecureHandlers.lua defines them, out of combat only
local function MakeSecureHandler(handler)
  local function OutOfCombat(method)
    assert(not M.inCombat, method .. ": Cannot use SecureHandlers API during combat")
  end
  function handler:SetFrameRef(label, frame)
    OutOfCombat("SetFrameRef")
    self.attributes["frameref-" .. label] = frame
  end
  function handler:Execute(body)
    OutOfCombat("Execute")
    RunRestricted(body, self)
  end
  function handler:WrapScript(frame, script, preBody)
    OutOfCombat("WrapScript")
    if not rawget(frame, "wraps") then
      frame.wraps = {}
      function frame.Show() ShowWrapped(frame, true) end
      function frame.Hide() ShowWrapped(frame, false) end
      function frame.SetShown(_, shown) ShowWrapped(frame, shown) end
    end
    frame.wraps[script] = frame.wraps[script] or {}
    table.insert(frame.wraps[script], { handler = self, body = preBody })
  end
  Count(handler)
end

-- Auras, spells and time for the missing buffs. A spec sets M.auras[unit][spellID] to an
-- aura's expiration time. Reading one while auras are secret is an error.
local function BuffStubs()
  M.auras = {}
  M.secretAuras = false
  _G.C_Secrets = { ShouldAurasBeSecret = function() return M.secretAuras end }
  _G.C_UnitAuras = {
    GetUnitAuraBySpellID = function(unit, spellID)
      assert(not M.secretAuras, "read an aura while auras are secret")
      local expiration = M.auras[unit] and M.auras[unit][spellID]
      return expiration and { expirationTime = expiration }
    end,
  }
  _G.C_UnitAuras.GetPlayerAuraBySpellID = function(spellID)
    return _G.C_UnitAuras.GetUnitAuraBySpellID("player", spellID)
  end
  M.drivers = {}   -- what the game sets by itself: each frame's drivers, by state or attribute
  local function RegisterDriver(frame, key, values)
    M.drivers[frame] = M.drivers[frame] or {}
    M.drivers[frame][key] = values
  end
  _G.RegisterStateDriver, _G.RegisterAttributeDriver = RegisterDriver, RegisterDriver
  M.now = 1000
  M.timers = {}
  _G.GetTime = function() return M.now end
  _G.C_Timer = {
    NewTimer = function(seconds, callback)
      local timer = { due = M.now + seconds, callback = callback }
      function timer:Cancel() M.timers[self] = nil end
      M.timers[timer] = true
      return Count(timer)
    end,
  }
end

-- Bags and the main hand for the consumables. M.bags maps an item ID to the number carried,
-- and M.mainHandEnchant is the main hand's temporary enchant, { enchantID, timeLeftMs }.
local function ItemStubs()
  M.bags = {}
  M.mainHandEnchant = nil
  _G.C_Item = {
    GetItemCount = function(itemID) return M.bags[itemID] or 0 end,
    GetItemIconByID = function(itemID) return "item" .. itemID end,
    GetWeaponEnchantInfo = function(slot)
      assert(slot == _G.Enum.WeaponSlot.MainHand)
      local enchant = M.mainHandEnchant
      if not enchant then return { { hasEnchant = false, enchantID = 0, timeLeft = 0 } } end
      return { { hasEnchant = true, enchantID = enchant[1], timeLeft = enchant[2] } }
    end,
  }
end

-- The candle each Prayer uses, by spell ID, as the game checks it: Holy for Prayer of
-- Fortitude rank 1, Sacred for the rest
local PRAYER_CANDLES = { [21562] = 17028, [21564] = 17029, [27681] = 17029, [27683] = 17029 }

-- One spellbook skill line holding M.spells, each { name, subName, spellID }
local function SpellbookStub()
  local function Item(slot)
    local spell = M.spells[slot]
    return { itemType = 1, isPassive = false, name = spell[1], subName = spell[2], spellID = spell[3] }
  end
  return {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #M.spells } end,
    GetSpellBookItemInfo = Item,
    IsSpellKnown = function(spellID)
      for _, spell in ipairs(M.spells) do
        if spell[3] == spellID then return true end
      end
      return false
    end,
  }
end

-- A numeric rule formatter: the breakpoint with the highest threshold at or below the
-- number formats it, or its components, each the number divided, then its remainder taken,
-- then rounded down to whole steps (the only rounding HealWall uses)
local function NumericRuleFormatter()
  local formatter = { breakpoints = {} }
  function formatter:SetBreakpoints(breakpoints) self.breakpoints = breakpoints end
  function formatter:FormatNumber(number)
    local rule
    for _, breakpoint in ipairs(self.breakpoints) do
      if number >= breakpoint.threshold and (not rule or breakpoint.threshold > rule.threshold) then
        rule = breakpoint
      end
    end
    if not rule then return "" end
    if not rule.components then return rule.format:format(number) end
    local values = {}
    for index, component in ipairs(rule.components) do
      assert(component.rounding == _G.Enum.NumericRuleFormatRounding.Down)
      local value = number / (component.div or 1)
      if component.mod then value = value % component.mod end
      values[index] = math.floor(value / component.step) * component.step
    end
    return rule.format:format(unpack(values))
  end
  return Count(formatter)
end

-- The heal prediction calculator and the call that fills it: M.incomingHeals maps a unit
-- to { mine, others }, as the game splits heals coming from "player" and everyone else
local function HealPredictionStub()
  local calculator = { settings = {} }
  function calculator:SetIncomingHealClampMode(mode) self.settings.clampMode = mode end
  function calculator:SetIncomingHealOverflowPercent(percent) self.settings.overflow = percent end
  function calculator:GetIncomingHeals()
    local mine, others = self.heals[1], self.heals[2]
    return mine + others, mine, others, false
  end
  M.healPrediction = Count(calculator)
  _G.CreateUnitHealPredictionCalculator = function() return calculator end
  _G.UnitGetDetailedHealPrediction = function(unit, healer, filled)
    assert(healer == "player")
    filled.heals = M.incomingHeals[unit] or { 0, 0 }
  end
end

-- Settings categories, identified by name. M.panel is HealWall's page.
local function SettingsStub()
  return {
    RegisterCanvasLayoutCategory = function(panel, name)
      M.panel = panel
      return { GetID = function() return name end }
    end,
    RegisterAddOnCategory = function() end,
  }
end

-- Opens the settings window, if it isn't open, on a page, as clicking the page's name does,
-- and returns the page
function M.OpenSettingsPage(name)
  local window = _G.HealWallSettings
  if not window:IsShown() then _G.SlashCmdList.HEALWALL("") end
  local item = window.rail[name]
  item.scripts.OnClick(item)
  return window.pages[name]
end

-- The frames of a type, such as "CheckButton", made anywhere inside a page, in the order made
function M.FramesOn(page, frameType)
  local found = {}
  for _, frame in ipairs(M.frames) do
    local ancestor = rawget(frame, "parent")
    while ancestor and ancestor ~= page do ancestor = rawget(ancestor, "parent") end
    if ancestor and rawget(frame, "frameType") == frameType then found[#found + 1] = frame end
  end
  return found
end

-- The HealWall dropdowns on a page, in the order made
function M.DropdownsOn(page)
  local found = {}
  for _, button in ipairs(M.FramesOn(page, "Button")) do
    if rawget(button, "Entries") then found[#found + 1] = button end
  end
  return found
end

-- The open dropdown's list items, each { text, marked, choosable }, in order
function M.ListShowing()
  local list = _G.HealWallDropdownList
  if not list:IsShown() then return nil end
  local items = {}
  for _, item in ipairs(list.items) do
    if item:IsShown() then
      items[#items + 1] = { item.label.text, item.marker:IsShown(), item.mouseEnabled }
    end
  end
  return items
end

-- The confirm dialog showing, if one is, and its lines: the title, then any description
function M.Question()
  for _, frame in ipairs(M.frames) do
    if rawget(frame, "Ask") and frame:IsShown() then
      local lines = { frame.title.text }
      if frame.description:IsShown() then lines[2] = frame.description.text end
      return frame, lines
    end
  end
  return nil
end

-- Files listed in the TOC, in load order
function M.TocFiles()
  local files = {}
  for line in io.lines(M.ADDON .. ".toc") do
    line = line:gsub("%s+$", "")
    if line ~= "" and not line:find("^#") then files[#files + 1] = line end
  end
  return files
end

-- Fresh globals and a fresh addon namespace on every call, so tests do not share state.
-- Returns the namespace and a function that fires an event at every frame registered for it.
function M.Load()
  local frames = {}
  M.frames = frames
  inStub = false   -- a stub that raised an error, as a refused action does, never left
  _G.CreateFrame = function(frameType, name, parent, template)
    local made = NewFrame(name)
    made.frameType = frameType
    made.parent = parent
    made.template = template
    if template and template:find("^Secure") then Protect(made) end
    if template == "SecureHandlerBaseTemplate" then MakeSecureHandler(made) end
    return made
  end
  _G.SlashCmdList = {}
  _G.UIParent = NewFrame()
  _G.Settings = SettingsStub()
  _G.SettingsPanel = NewFrame()
  _G.HideUIPanel = function(frame) frame:Hide() end
  _G.UISpecialFrames = {}   -- the frames Escape closes, by name
  _G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
  _G.Minimap = NewFrame()
  _G.Minimap.width = 198
  _G.GameTooltip = NewFrame()
  -- The lines added since the tooltip's owner was last set. Hiding it drops its owner.
  function _G.GameTooltip:SetOwner(owner) self.owner, self.lines = owner, {} end
  function _G.GameTooltip:AddLine(text) self.lines[#self.lines + 1] = text end
  function _G.GameTooltip:IsOwned(frame) return rawget(self, "owner") == frame end
  function _G.GameTooltip:Hide() self.owner, self.hidden = nil, true end
  Count(_G.GameTooltip)
  -- The game's default tooltip spot, where Edit Mode leaves it unless a spec moves it
  _G.GameTooltipDefaultContainer = NewFrame()
  M.defaultTooltipAnchor = { "BOTTOMRIGHT", _G.UIParent, "BOTTOMRIGHT", -9, 85 }
  function _G.GameTooltipDefaultContainer.GetPoint() return unpack(M.defaultTooltipAnchor) end
  Count(_G.GameTooltipDefaultContainer)
  -- Runs a hook after the function a table holds, with the same arguments
  function _G.hooksecurefunc(target, name, hook)
    local original = target[name]
    target[name] = function(...) original(...) hook(...) end
  end
  _G.Enum = {
    SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { Spell = 1 },
    CustomAuraButtonDispelTypeTextureStyle = { PreserveAsset = 3 },
    NumericRuleFormatRounding = { Nearest = 0, Up = 1, Down = 2 },
    WeaponSlot = { MainHand = 0, OffHand = 1, Ranged = 2 },
  }
  _G.Enum.UnitIncomingHealClampMode = { MissingHealth = 0, MaximumHealth = 1 }
  _G.Enum.PowerType = { Mana = 0, Focus = 2 }
  _G.CurveConstants = { ScaleTo100 = {} }
  M.powerTypes = {}   -- a unit's main power type, mana unless a spec says otherwise
  _G.UnitPowerType = function(unit) return M.powerTypes[unit] or _G.Enum.PowerType.Mana end
  _G.UnitHealthPercent = function() return 0 end
  _G.UnitPowerPercent = function() return 0 end
  M.incomingHeals = {}
  HealPredictionStub()
  M.threat = {}   -- a unit's threat status, nil while no monster has it on its list
  _G.UnitThreatSituation = function(unit) return M.threat[unit] end
  M.charmed = {}   -- whether a unit is charmed; a table stands in for a secret answer
  _G.UnitIsCharmed = function(unit) return M.charmed[unit] or false end
  _G.AnchorUtil = { FlowDirection = { Left = 1, Up = 2 } }
  _G.AuraContainerSortMethod = { AuraInstanceIDOnly = 8 }
  _G.AuraContainerSortDirection = { Reverse = 1 }
  _G.GameFontHighlightSmall = NewFrame()
  M.class = "PRIEST"   -- the player's class file
  _G.UnitName = function() return "Fikus", nil end
  M.level = 60   -- the player's level
  M.levels = {}   -- another unit's level, -1 when the game hides it
  _G.UnitLevel = function(unit)
    if unit == "player" then return M.level end
    return M.levels[unit]
  end
  _G.UnitClass = function() return "Priest", M.class, 5 end
  M.creatureFamilies, M.creatureTypes = {}, {}   -- a pet's, by unit
  _G.UnitCreatureFamily = function(unit) return M.creatureFamilies[unit] end
  _G.UnitCreatureType = function(unit) return M.creatureTypes[unit] end
  M.zone = "Stormwind City"   -- where I am
  _G.GetRealZoneText = function() return M.zone end
  M.unitMaps = {}   -- a party member's map ID, nil where the game doesn't say
  M.mapNames = { [232] = "Molten Core" }
  _G.C_Map = {
    GetBestMapForUnit = function(unit) return M.unitMaps[unit] end,
    GetMapInfo = function(mapID) return { name = M.mapNames[mapID] } end,
  }
  M.spells = {}   -- a spec fills this with the character's known helpful spells
  _G.C_SpellBook = SpellbookStub()
  _G.C_Spell = {
    IsSpellHelpful = function() return true end,
    GetSpellTexture = function(spellID) return "icon" .. spellID end,
    IsSpellInRange = function(_, unit) return not M.outOfRange[unit] end,
    -- M.cooldowns gives a spell's running cooldown, { startTime, duration }, by spell ID
    GetSpellCooldown = function(spellID)
      local cooldown = M.cooldowns[spellID] or { 0, 0 }
      return { isActive = M.onCooldown, startTime = cooldown[1], duration = cooldown[2] }
    end,
    GetSpellPowerCost = function(spellID)
      local mana = M.manaCosts[spellID]
      return mana and { { type = 0, cost = mana } } or {}
    end,
  }
  M.manaCosts = {}   -- spell ID to mana cost; a spell without one costs nothing
  M.tooLittleMana = {}   -- the spell IDs I lack the mana for
  M.needsNoCandles = false   -- the "no reagents" legacy point
  _G.C_Spell.IsSpellUsable = function(spellID)
    local candle = PRAYER_CANDLES[spellID]
    if candle and not M.needsNoCandles and (M.bags[candle] or 0) == 0 then return false, false end
    local tooLittle = M.tooLittleMana[spellID] or false
    return not tooLittle, tooLittle
  end
  _G.BreakUpLargeNumbers = function(number)
    if type(number) == "table" then return number end   -- a secret in, a secret out
    local text = tostring(number)
    return (text:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
  end
  M.outOfRange = {}   -- the units no spell reaches
  M.onCooldown = false
  M.cooldowns = {}
  M.played = {}   -- each sound played, { soundKitID, channel }
  _G.PlaySound = function(soundKitID, channel) M.played[#M.played + 1] = { soundKitID, channel } end
  BuffStubs()
  ItemStubs()
  M.keys = {}   -- the modifier keys held, such as { shift = true }
  _G.IsShiftKeyDown = function() return M.keys.shift end
  _G.IsControlKeyDown = function() return M.keys.ctrl end
  _G.IsAltKeyDown = function() return M.keys.alt end
  M.specGroup = 1   -- the active talent spec group
  M.specCount = 2   -- the spec groups the character has
  _G.GetNumSpecGroups = function() return M.specCount end
  M.points = { { 0, 0, 0 }, { 0, 0, 0 } }   -- each spec group's points in Discipline, Holy and Shadow
  _G.C_SpecializationInfo = {
    GetActiveSpecGroup = function() return M.specGroup end,
    GetNumSpecializationsForClassID = function(classID)
      assert(classID == 5)
      return 3
    end,
    GetSpecializationInfo = function(index, _, _, _, _, group)
      return 0, ({ "Discipline", "Holy", "Shadow" })[index], "", 0, "", 0, M.points[group][index]
    end,
  }
  _G.C_StringUtil = { CreateNumericRuleFormatter = NumericRuleFormatter }
  _G.CreateColor = function(r, g, b)
    return Count({ GetRGBA = function() return r, g, b, 1 end })
  end
  M.printed = {}
  _G.print = function(text) M.printed[#M.printed + 1] = text end
  M.cursor = nil   -- the cursor SetCursor last set, nil for the normal one
  _G.SetCursor = function(cursor) M.cursor = cursor end
  M.inCombat = false   -- a spec sets this to enter combat
  _G.InCombatLockdown = function() return M.inCombat end
  -- My raid group, nil while not in a raid. I am raid member 3, unless a spec sets
  -- M.raidIndex, such as to a secret value; raidN is member N. The roster gives each
  -- member's zone, by raid index.
  M.raidGroup = nil
  M.raidIndex = 3
  M.raidZones = {}
  _G.IsInRaid = function() return M.raidGroup ~= nil end
  M.members = 0   -- the players in my group or raid, me included
  _G.GetNumGroupMembers = function() return M.members end
  M.inParty = false   -- a spec sets this to be in a party; a raid is a group too
  _G.IsInGroup = function() return M.inParty or M.raidGroup ~= nil end
  _G.UnitInRaid = function(unit)
    if not M.raidGroup then return nil end
    if unit == "player" then return M.raidIndex end
    return tonumber(unit:match("^raid(%d+)$"))
  end
  -- M.raidRoles gives a member's raid role, such as "MAINTANK", by raid index
  M.raidRoles = {}
  _G.GetRaidRosterInfo = function(index)
    local raidRole = M.raidRoles[index]
    if index == M.raidIndex then
      return "Me", 0, M.raidGroup, M.level, "Priest", M.class, M.zone, true, false, raidRole
    end
    return "Member", 0, 1, 60, "Priest", "PRIEST", M.raidZones[index], true, false, raidRole
  end
  M.roles = {}   -- a unit's assigned role, "NONE" unless a spec says otherwise
  _G.UnitGroupRolesAssigned = function(unit) return M.roles[unit] or "NONE" end
  _G.issecretvalue = function() return false end
  _G.HealWallDB, _G.HealWallCharDB = nil, nil   -- SavedVariables arrive empty on a first login
  M.CountGameCalls()

  local ns = {}
  for _, file in ipairs(M.TocFiles()) do
    local chunk = assert(loadfile(file))
    chunk(M.ADDON, ns)
  end

  local function Fire(event, ...)
    for _, frame in ipairs(frames) do
      if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
  end

  -- Fires a unit's event, as the game does, at the frames registered for it for that unit
  -- or for every unit
  local function IsRegistered(frame, event, unit)
    local units = frame.unitEvents[event]
    if not units then return frame.events[event] end
    for _, registered in ipairs(units) do
      if registered == unit then return true end
    end
    return false
  end

  function M.FireUnitEvent(event, unit, ...)
    for _, frame in ipairs(frames) do
      local onEvent = frame.scripts.OnEvent
      if onEvent and IsRegistered(frame, event, unit) then onEvent(frame, event, unit, ...) end
    end
  end

  return ns, Fire
end

return M
