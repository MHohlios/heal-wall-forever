-- Loads HealWall outside the game: just enough WoW API for every TOC file to load.
local M = {}

M.ADDON = "HealWall"

local function noop() end

-- A frame that remembers its events and scripts; any other method is a no-op
local function NewFrame(frames)
  local frame = { scripts = {}, events = {} }
  function frame:SetScript(name, fn) self.scripts[name] = fn end
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:UnregisterEvent(event) self.events[event] = nil end
  frames[#frames + 1] = frame
  return setmetatable(frame, { __index = function() return noop end })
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
  _G.CreateFrame = function() return NewFrame(frames) end
  _G.SlashCmdList = {}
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
