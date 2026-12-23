-- /healwall perf: HealWall's own time a frame from the game's add-on profiler, beside the
-- busiest other add-ons
local addon = require("spec.helpers.addon")

describe("/healwall perf", function()
  local METRICS = {
    SessionAverageTime = 0, RecentAverageTime = 1, EncounterAverageTime = 2, PeakTime = 4, CountTimeOver1Ms = 5,
  }
  local mine, top

  -- Logs in with the profiler on, HealWall's metrics by name and the session's busiest
  -- add-ons, each { name, ms a frame }
  local function LogIn(metrics, busiest)
    local _, fire = addon.Load()
    _G.Enum.AddOnProfilerMetric = METRICS
    mine, top = metrics, busiest
    _G.C_AddOnProfiler = {
      IsEnabled = function() return true end,
      GetAddOnMetric = function(name, metric)
        assert.equal("HealWall", name)
        for key, value in pairs(METRICS) do
          if value == metric then return mine[key] or 0 end
        end
      end,
      GetTopKAddOnsForMetric = function(metric, k)
        assert.equal(METRICS.SessionAverageTime, metric)
        local results = {}
        for index = 1, math.min(k, #top) do
          results[index] = { addOnName = top[index][1], metricValue = top[index][2] }
        end
        return results
      end,
    }
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")
  end

  local function Perf()
    addon.printed = {}
    _G.SlashCmdList.HEALWALL("perf")
    return addon.printed
  end

  local PREFIX = "|cff4fb86aHealWall|r "
  local function W(text) return "|cffffffff" .. text .. "|r" end
  local function D(text) return "|cffa8a8a8" .. text .. "|r" end
  local function Y(text) return "|cffffd200" .. text .. "|r" end

  it("prints HealWall's averages, its worst frames and the busiest add-ons", function()
    LogIn(
      { RecentAverageTime = 0.0081, SessionAverageTime = 0.006, EncounterAverageTime = 0.011, PeakTime = 0.414,
        CountTimeOver1Ms = 0 },
      { { "Questie", 0.62 }, { "HealBot", 0.381 }, { "Baganator", 0.09 }, { "Details", 0.05 } })
    assert.same({
      PREFIX .. W("0.008 ms") .. D(" a frame now · ") .. W("0.006 ms") .. D(" this session")
        .. D(" · ") .. W("0.011 ms") .. D(" last boss fight"),
      PREFIX .. D("slowest frame ") .. W("0.41 ms") .. D(", frames over 1 ms: ") .. W("0"),
      PREFIX .. D("busiest add-ons this session: ") .. Y("Questie") .. " " .. W("0.62") .. D(", ")
        .. Y("HealBot") .. " " .. W("0.38") .. D(", ") .. Y("Baganator") .. " " .. W("0.09") .. D(" ms a frame"),
    }, Perf())
  end)

  it("leaves out the boss fight before there has been one", function()
    LogIn({ RecentAverageTime = 0.01, SessionAverageTime = 0.02, PeakTime = 1.5, CountTimeOver1Ms = 3 },
      { { "Questie", 0.62 } })
    local printed = Perf()
    assert.equal(PREFIX .. W("0.010 ms") .. D(" a frame now · ") .. W("0.020 ms") .. D(" this session"), printed[1])
    assert.equal(PREFIX .. D("slowest frame ") .. W("1.50 ms") .. D(", frames over 1 ms: ") .. W("3"), printed[2])
  end)

  it("compares only other add-ons, the next one taking HealWall's place", function()
    LogIn({}, { { "Questie", 0.62 }, { "HealWall", 0.4 }, { "HealBot", 0.38 }, { "Baganator", 0.09 } })
    assert.equal(PREFIX .. D("busiest add-ons this session: ") .. Y("Questie") .. " " .. W("0.62") .. D(", ")
      .. Y("HealBot") .. " " .. W("0.38") .. D(", ") .. Y("Baganator") .. " " .. W("0.09") .. D(" ms a frame"),
      Perf()[3])
  end)

  it("says the profiler is off when the game has switched it off, or has none", function()
    local off = { PREFIX .. D("The game's add-on profiler is off, so there is nothing to show.") }
    LogIn({}, {})
    _G.C_AddOnProfiler.IsEnabled = function() return false end
    assert.same(off, Perf())

    _G.C_AddOnProfiler = nil
    assert.same(off, Perf())
  end)

  it("still opens the settings with /healwall alone", function()
    LogIn({}, {})
    _G.SlashCmdList.HEALWALL("")
    assert.is_true(_G.HealWallSettings:IsShown())
    assert.same({}, addon.printed)
  end)
end)
