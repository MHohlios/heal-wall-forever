-- What HealWall asks of the game in a 40-player raid, played as a priest: the game calls,
-- Lua allocations and OnUpdate handlers of each kind of work, held to limits so make check
-- fails when one rises. The counts are exact, as the stand-ins are, so a limit has no
-- slack: lower it when a change makes the work cheaper. make bench prints the numbers.
local addon = require("spec.helpers.addon")

local MEMBERS = 40
local FRAMES = 100   -- the frames drawn while idle or hovering
local ELAPSED = 0.016   -- a frame's seconds at 60 frames a second
local CLASSES = { "WARRIOR", "PRIEST", "MAGE", "ROGUE", "DRUID", "HUNTER", "WARLOCK", "PALADIN" }
local SPELLS = {
  { "Flash Heal", "Rank 1", 2061 }, { "Renew", "Rank 1", 139 }, { "Cure Disease", "", 528 },
  { "Dispel Magic", "Rank 1", 527 }, { "Power Word: Fortitude", "Rank 1", 1243 },
  { "Divine Spirit", "Rank 1", 14752 }, { "Shadow Protection", "Rank 1", 976 }, { "Inner Fire", "Rank 1", 588 },
}
local FORTITUDE, BUFFS = 1243, { 1243, 14752, 976, 588 }
local ME = "raid3"   -- as the helper has me
local COMBAT_EVENTS = {
  "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_HEAL_PREDICTION", "UNIT_AURA",
  "UNIT_IN_RANGE_UPDATE", "UNIT_THREAT_SITUATION_UPDATE", "UNIT_FLAGS", "UNIT_FACTION",
}
local LAYOUT_ORDER = { "compact", "big", "small" }
local LAYOUTS = { compact = "mine", big = "all", small = "small" }   -- each layout's bigRaidLayout choice
-- Each layout's columns, my group's first
local COLUMNS = { compact = { "MyGroup" }, big = { "MyGroup" }, small = { "MyGroupSmall" } }
local OTHERS = { compact = "Compact", big = "Big", small = "Small" }
for layout, columns in pairs(COLUMNS) do
  for index = 1, 7 do columns[#columns + 1] = OTHERS[layout] .. index end
end
-- My column's drag area, among the ring's columns: my big column's first, my compact one's next
local MY_AREA = { compact = 1, big = 1, small = 2 }

-- The most each work may cost over its whole run, set from the numbers measured:
-- { game calls, bytes allocated, OnUpdate handlers run }
local LIMITS = {
  compact = {
    ["UNIT_HEALTH, in combat"] = { 360, 0, 0 },
    ["UNIT_MAXHEALTH, in combat"] = { 400, 0, 0 },
    ["UNIT_POWER_UPDATE, in combat"] = { 60, 0, 0 },
    ["UNIT_HEAL_PREDICTION, in combat"] = { 160, 0, 0 },
    ["UNIT_AURA, in combat"] = { 40, 0, 0 },
    ["UNIT_IN_RANGE_UPDATE, in combat"] = { 119, 0, 0 },
    ["UNIT_THREAT_SITUATION_UPDATE, in combat"] = { 120, 0, 0 },
    ["UNIT_FLAGS, in combat"] = { 240, 0, 0 },   -- 120 for the status, 120 for the mind-control mark
    ["UNIT_FACTION, in combat"] = { 120, 0, 0 },
    ["GROUP_ROSTER_UPDATE"] = { 2736, 15936, 2 },   -- the mind-control mark: 3 calls a bar
    ["buff refresh, all buffed"] = { 235, 0, 1 },
    ["buff refresh, one missing"] = { 253, 0, 1 },
    ["idle frame"] = { 0, 0, 0 },
    ["hovered frame"] = { 1000, 0, 100 },
  },
  big = {
    ["UNIT_HEALTH, in combat"] = { 360, 0, 0 },
    ["UNIT_MAXHEALTH, in combat"] = { 400, 0, 0 },
    ["UNIT_POWER_UPDATE, in combat"] = { 60, 0, 0 },
    ["UNIT_HEAL_PREDICTION, in combat"] = { 160, 0, 0 },
    ["UNIT_AURA, in combat"] = { 40, 0, 0 },
    ["UNIT_IN_RANGE_UPDATE, in combat"] = { 119, 0, 0 },
    ["UNIT_THREAT_SITUATION_UPDATE, in combat"] = { 120, 0, 0 },
    ["UNIT_FLAGS, in combat"] = { 240, 0, 0 },   -- 120 for the status, 120 for the mind-control mark
    ["UNIT_FACTION, in combat"] = { 120, 0, 0 },
    ["GROUP_ROSTER_UPDATE"] = { 2736, 15936, 2 },   -- the mind-control mark: 3 calls a bar
    ["buff refresh, all buffed"] = { 235, 0, 1 },
    ["buff refresh, one missing"] = { 253, 0, 1 },
    ["idle frame"] = { 0, 0, 0 },
    ["hovered frame"] = { 1000, 0, 100 },
  },
  small = {
    ["UNIT_HEALTH, in combat"] = { 360, 0, 0 },
    ["UNIT_MAXHEALTH, in combat"] = { 400, 0, 0 },
    ["UNIT_POWER_UPDATE, in combat"] = { 60, 0, 0 },
    ["UNIT_HEAL_PREDICTION, in combat"] = { 160, 0, 0 },
    ["UNIT_AURA, in combat"] = { 40, 0, 0 },
    ["UNIT_IN_RANGE_UPDATE, in combat"] = { 119, 0, 0 },
    ["UNIT_THREAT_SITUATION_UPDATE, in combat"] = { 120, 0, 0 },
    ["UNIT_FLAGS, in combat"] = { 240, 0, 0 },   -- 120 for the status, 120 for the mind-control mark
    ["UNIT_FACTION, in combat"] = { 120, 0, 0 },
    ["GROUP_ROSTER_UPDATE"] = { 2736, 15936, 2 },   -- the mind-control mark: 3 calls a bar
    ["buff refresh, all buffed"] = { 235, 0, 1 },
    ["buff refresh, one missing"] = { 253, 0, 1 },
    ["idle frame"] = { 0, 0, 0 },
    ["hovered frame"] = { 1200, 0, 100 },   -- my compact column's drag area is the second looked at
  },
}

local units = {}
for index = 1, MEMBERS do units[index] = "raid" .. index end

-- Each member's class, and my group's index in the roster: five to a group, in order
local function ClassOf(unit)
  if unit == "player" or unit == ME then return "PRIEST" end
  return CLASSES[(tonumber(unit:match("%d+")) - 1) % #CLASSES + 1]
end

local function StubRaid()
  addon.class, addon.spells = "PRIEST", SPELLS
  addon.raidGroup, addon.members = 1, MEMBERS
  _G.GetRaidRosterInfo = function(index)
    return "Member" .. index, 0, math.ceil(index / 5), 60, "", ClassOf(units[index]), addon.zone
  end
  _G.UnitExists = function(unit) return unit == "player" or ClassOf(unit) ~= nil end
  _G.UnitName = function(unit) return unit end
  _G.UnitClass = function(unit) return "", ClassOf(unit), 5 end
  _G.UnitIsUnit = function(unit, other)
    local function Me(token) return token == "player" or token == ME end
    return unit == other or Me(unit) and Me(other)
  end
  _G.UnitIsVisible = function() return true end
  _G.UnitIsConnected = function() return true end
  _G.UnitIsDead = function() return false end
  _G.UnitIsGhost = function() return false end
  _G.UnitInRange = function() return true end
  _G.UnitHealth = function() return 800 end
  _G.UnitHealthMax = function() return 1000 end
  _G.UnitPower = function() return 500 end
  _G.UnitPowerMax = function() return 1000 end
  _G.RAID_CLASS_COLORS = {}
  for _, class in ipairs(CLASSES) do _G.RAID_CLASS_COLORS[class] = { r = 0.5, g = 0.5, b = 0.5 } end
  addon.CountGameCalls()
end

-- The OnUpdate handlers the game runs in a frame: every shown frame's whose parents are
-- shown. Read without IsShown, which would count as HealWall's call.
local onUpdates = 0
local function IsVisible(frame)
  while frame do
    if rawget(frame, "hidden") then return false end
    frame = rawget(frame, "parent")
  end
  return true
end

local function NextFrame()
  for _, frame in ipairs(addon.frames) do
    local onUpdate = frame.scripts.OnUpdate
    if onUpdate and IsVisible(frame) then
      onUpdates = onUpdates + 1
      onUpdate(frame, ELAPSED)
    end
  end
end

-- Seats each group's members on the column showing that group, as its header does
local function SeatRaid(layout)
  for _, name in ipairs(COLUMNS[layout]) do
    local header = _G["HealWall" .. name]
    local group = tonumber(header:GetAttribute("groupFilter"))
    for slot = 1, 5 do
      local bar = header:GetAttribute("child" .. slot)
      bar.scripts.OnAttributeChanged(bar, "unit", units[(group - 1) * 5 + slot])
    end
  end
end

local function Buff(unit, spellIDs)
  addon.auras[unit] = addon.auras[unit] or {}
  for _, spellID in ipairs(spellIDs) do addon.auras[unit][spellID] = 0 end
end

-- Logs in to the raid in the layout, everyone buffed, the display unlocked
local function JoinRaid(layout)
  local _, fire = addon.Load()
  StubRaid()
  fire("ADDON_LOADED", addon.ADDON)
  _G.HealWallDB.bigRaidLayout = LAYOUTS[layout]
  fire("PLAYER_LOGIN")
  SeatRaid(layout)
  Buff("player", BUFFS)
  for _, unit in ipairs(units) do Buff(unit, BUFFS) end
  NextFrame()
  return fire
end

local function EnterCombat(fire)
  addon.inCombat, addon.secretAuras = true, true
  fire("PLAYER_REGEN_DISABLED")
  NextFrame()
end

-- An event for every member, then the frame after it
local function EveryMember(event)
  return function()
    for _, unit in ipairs(units) do addon.FireUnitEvent(event, unit) end
    NextFrame()
  end
end

local function Frames()
  for _ = 1, FRAMES do NextFrame() end
end

-- Each work: its name, its runs (events or frames), how to set it up and what to measure
local WORKS = {}
for _, event in ipairs(COMBAT_EVENTS) do
  WORKS[#WORKS + 1] = { name = event .. ", in combat", runs = MEMBERS, setUp = EnterCombat, run = EveryMember(event) }
end
WORKS[#WORKS + 1] = {
  name = "GROUP_ROSTER_UPDATE", runs = 1,
  run = function(fire)
    fire("GROUP_ROSTER_UPDATE")
    NextFrame()
  end,
}
WORKS[#WORKS + 1] = { name = "buff refresh, all buffed", runs = MEMBERS, run = EveryMember("UNIT_AURA") }
WORKS[#WORKS + 1] = {
  name = "buff refresh, one missing", runs = MEMBERS,
  setUp = function() addon.auras.raid17[FORTITUDE] = nil end,
  run = EveryMember("UNIT_AURA"),
}
WORKS[#WORKS + 1] = { name = "idle frame", runs = FRAMES, run = Frames }
WORKS[#WORKS + 1] = {
  name = "hovered frame", runs = FRAMES,
  -- The pointer on my first bar is over its column's drag area too, so the ring shows
  setUp = function(_, layout)
    local bar = _G["HealWall" .. COLUMNS[layout][1]]:GetAttribute("child1")
    _G.HealWallDragRing.Columns[MY_AREA[layout]].mouseOver = true
    bar.scripts.OnEnter(bar)
    assert.is_true(_G.HealWallClickTooltip:IsShown())
    assert.is_function(_G.HealWallDragRing.scripts.OnUpdate)
  end,
  run = Frames,
}

local measured = {}   -- by layout, each work's { calls, bytes, OnUpdate handlers }

-- One section a layout: each work's runs, its totals, and its calls a run
local function PrintTable()
  local out = { "", "HealWall benchmark: a priest in a 40-player raid, totals for each work's runs" }
  for _, layout in ipairs(LAYOUT_ORDER) do
    out[#out + 1] = ("%-40s %5s %8s %9s %8s %10s"):format(layout .. " layout", "runs", "calls", "calls/run", "bytes",
      "OnUpdates")
    for _, work in ipairs(WORKS) do
      local cost = measured[layout][work.name]
      if cost then
        out[#out + 1] = ("%-40s %5d %8d %9.1f %8d %10d"):format(work.name, work.runs, cost[1], cost[1] / work.runs,
          cost[2], cost[3])
      end
    end
  end
  io.write(table.concat(out, "\n"), "\n")
end

describe("counting", function()
  it("counts the calls and allocations of HealWall's script that a stub runs", function()
    addon.Load()
    _G.UnitHealth = function() return 1 end
    addon.CountGameCalls()
    local slider = _G.CreateFrame("Slider")
    local made
    slider:SetScript("OnValueChanged", function()
      _G.UnitHealth("player")
      made = {}
    end)
    local value = 1
    local calls, bytes = addon.Measure(function()
      value = 3 - value
      slider:SetValue(value)
    end)
    assert.equal(2, calls)   -- SetValue, then UnitHealth from the script
    assert.is_true(bytes > 0)
    assert.is_table(made)
  end)
end)

describe("the benchmark", function()
  for _, layout in ipairs(LAYOUT_ORDER) do
    measured[layout] = {}
    describe("in the " .. layout .. " layout", function()
      for _, work in ipairs(WORKS) do
        it("keeps " .. work.name .. " within its limits", function()
          local fire = JoinRaid(layout)
          if work.setUp then work.setUp(fire, layout) end
          local handlers   -- of the measured run
          local calls, bytes = addon.Measure(function()
            local before = onUpdates
            work.run(fire)
            handlers = onUpdates - before
          end)
          local cost = { calls, bytes, handlers }
          measured[layout][work.name] = cost
          local limit = LIMITS[layout][work.name]
          assert(limit, ("%s in the %s layout has no limit; it cost %d calls, %d bytes, %d OnUpdates"):format(
            work.name, layout, cost[1], cost[2], cost[3]))
          for index, measure in ipairs({ "game calls", "bytes", "OnUpdate handlers" }) do
            assert(cost[index] <= limit[index], ("%s in the %s layout made %d %s, over its limit of %d"):format(
              work.name, layout, cost[index], measure, limit[index]))
          end
        end)
      end
    end)
  end

  teardown(function()
    if os.getenv("HEALWALL_BENCH") then PrintTable() end
  end)
end)
