-- Loads HealWall outside the game: just enough WoW API for every TOC file to load.
local M = {}

M.ADDON = "HealWall"

-- A frame that remembers its events, scripts and attributes. Any other method returns a
-- new frame, so textures, font strings and menu entries can be made and set up too.
local function NewFrame(frames, name)
  local frame = { scripts = {}, events = {}, attributes = {} }
  function frame:SetScript(script, fn) self.scripts[script] = fn end
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:UnregisterEvent(event) self.events[event] = nil end
  function frame:SetAttribute(key, value) self.attributes[key] = value end
  -- A group header makes its buttons as they are asked for
  function frame:GetAttribute(key)
    if self.attributes[key] == nil and key:find("^child%d+$") then
      self.attributes[key] = NewFrame(frames)
    end
    return self.attributes[key]
  end
  -- A dropdown builds its menu at once, so the generator runs
  function frame:SetupMenu(generator) generator(self, NewFrame(frames)) end
  frames[#frames + 1] = frame
  if name then _G[name] = frame end
  return setmetatable(frame, { __index = function() return function() return NewFrame(frames) end end })
end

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
  }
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
  _G.CreateFrame = function(_, name) return NewFrame(frames, name) end
  _G.SlashCmdList = {}
  _G.UIParent = NewFrame(frames)
  _G.Settings = NewFrame(frames)
  _G.Enum = { SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { Spell = 1 } }
  M.spells = {}   -- a spec fills this with the character's known helpful spells
  _G.C_SpellBook = SpellbookStub()
  _G.C_Spell = { IsSpellHelpful = function() return true end }
  M.printed = {}
  _G.print = function(text) M.printed[#M.printed + 1] = text end
  M.inCombat = false   -- a spec sets this to enter combat
  _G.InCombatLockdown = function() return M.inCombat end
  _G.HealWallDB, _G.HealWallCharDB = nil, nil   -- SavedVariables arrive empty on a first login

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

  return ns, Fire
end

return M
