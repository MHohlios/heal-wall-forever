-- HealWall: /healwall perf. Prints HealWall's own time a frame, as the game's add-on profiler
-- measures it, beside the busiest other add-ons, so anyone can check what HealWall costs.
-- The profiler's times are in milliseconds.
local ADDON, ns = ...
local C = ns.UI.COLORS

local OTHERS = 3   -- the busiest other add-ons listed

local function Paint(hex)
  return function(text) return "|cff" .. hex .. text .. "|r" end
end
local Value, Label, AddOnName = Paint("ffffff"), Paint("a8a8a8"), Paint("ffd200")
local PREFIX = ("|cff%02x%02x%02x%s|r "):format(C.accent[1] * 255, C.accent[2] * 255, C.accent[3] * 255, ADDON)

local function Say(...)
  print(PREFIX .. table.concat({ ... }))
end

local function Metric(name)
  return C_AddOnProfiler.GetAddOnMetric(ADDON, Enum.AddOnProfilerMetric[name])
end

local function Ms(ms, places)
  return Value(("%." .. places .. "f ms"):format(ms))
end

-- Now is the last 60 frames, this session since the game started, the last boss fight only
-- after one
local function SayAverages()
  local line = { Ms(Metric("RecentAverageTime"), 3), Label(" a frame now · "),
    Ms(Metric("SessionAverageTime"), 3), Label(" this session") }
  local encounter = Metric("EncounterAverageTime")
  if encounter > 0 then
    line[#line + 1] = Label(" · ") .. Ms(encounter, 3) .. Label(" last boss fight")
  end
  Say(unpack(line))
end

local function SayWorstFrames()
  Say(Label("slowest frame "), Ms(Metric("PeakTime"), 2), Label(", frames over 1 ms: "),
    Value(("%d"):format(Metric("CountTimeOver1Ms"))))
end

-- The busiest add-ons this session other than HealWall, nothing when there are none
local function SayOthers()
  local top = C_AddOnProfiler.GetTopKAddOnsForMetric(Enum.AddOnProfilerMetric.SessionAverageTime, OTHERS + 1)
  local others = {}
  for _, result in ipairs(top) do
    if result.addOnName ~= ADDON and #others < OTHERS then
      others[#others + 1] = AddOnName(result.addOnName) .. " " .. Value(("%.2f"):format(result.metricValue))
    end
  end
  if #others == 0 then return end
  Say(Label("busiest add-ons this session: "), table.concat(others, Label(", ")), Label(" ms a frame"))
end

function ns.PrintPerf()
  if not (C_AddOnProfiler and C_AddOnProfiler.IsEnabled()) then
    return Say(Label("The game's add-on profiler is off, so there is nothing to show."))
  end
  SayAverages()
  SayWorstFrames()
  SayOthers()
end
