-- "<Spell> ready" in the middle of the screen as a watched spell comes off cooldown, and the
-- Alerts page that picks the spells
local addon = require("spec.helpers.addon")

describe("spell alerts", function()
  local fire
  local MENDING, MENDING_RANK_3, INNER_FOCUS, MIND_BLAST = 401859, 1240827, 14751, 8092
  local CHIME, RAID_WARNING = 18019, 8959

  -- Runs the timers due by then in order, as an alert's timer starts its fade's
  local function Wait(seconds)
    addon.now = addon.now + seconds
    local due = {}
    for timer in pairs(addon.timers) do
      if timer.due <= addon.now + 1e-9 then due[#due + 1] = timer end
    end
    table.sort(due, function(a, b) return a.due < b.due end)
    for _, timer in ipairs(due) do
      if addon.timers[timer] then
        addon.timers[timer] = nil
        timer.callback()
      end
    end
  end

  -- Logs in as a Holy priest with Shadow as the other spec, with these saved alerts
  local function LogIn(alertsBySpec)
    for index = 1, 10 do _G["HealWallSpellAlert" .. index] = nil end   -- an earlier test's
    local _
    _, fire = addon.Load()
    addon.spells = {
      { "Prayer of Mending", "", MENDING }, { "Inner Focus", "", INNER_FOCUS }, { "Mind Blast", "Rank 1", MIND_BLAST },
    }
    addon.points = { { 0, 30, 0 }, { 0, 0, 30 } }
    _G.HealWallCharDB = alertsBySpec and { version = 1, alertsBySpec = alertsBySpec }
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")
  end

  local function Watching(row)
    LogIn({ { row }, {} })
  end

  local function Cast(spellID)
    addon.FireUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", spellID)
  end

  local function SetCombat(inCombat)
    addon.inCombat = inCombat
    fire(inCombat and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
  end

  -- The texts of the alerts showing, lowest first
  local function Alerts()
    local texts, index = {}, 1
    while _G["HealWallSpellAlert" .. index] do
      local alert = _G["HealWallSpellAlert" .. index]
      if alert:IsShown() then texts[#texts + 1] = alert.Text.text end
      index = index + 1
    end
    return texts
  end

  -- The lowest alert's text while one shows, nil while none does
  local function Alert()
    return Alerts()[1]
  end

  local function SwitchSpec(group)
    addon.specGroup = group
    fire("ACTIVE_TALENT_GROUP_CHANGED", group, 3 - group)
  end

  describe("in play", function()
    it("starts empty, watching nothing", function()
      LogIn()
      Cast(MENDING)
      assert.is_nil(next(addon.timers))
    end)

    it("alerts once, with its icon and sound, as a cast in combat comes off the listed cooldown", function()
      Watching({ spell = "Prayer of Mending", sound = "chime", combatOnly = true })
      SetCombat(true)
      addon.cooldowns[MENDING_RANK_3] = { addon.now, 30 }   -- secret in combat, so never read
      Cast(MENDING_RANK_3)
      Wait(9.9)
      assert.is_nil(Alert())
      Wait(0.1)
      assert.equal("Prayer of Mending ready", Alert())   -- the table's, with nothing learned
      assert.same({ {}, {} }, _G.HealWallCharDB.alertCooldownsBySpec)
      local alert = _G.HealWallSpellAlert1
      assert.equal("icon" .. MENDING, alert.Icon.texture)
      assert.same({ { CHIME, "Master" } }, addon.played)
      local point, relativeTo, relativePoint, x, y = unpack(alert.anchor)
      assert.same({ "CENTER", _G.UIParent, "CENTER", 0 }, { point, relativeTo, relativePoint, x })
      assert.is_true(y > 0)   -- a little above the middle
      assert.equal("DIALOG", _G.HealWallSettings.strata)
      assert.equal("FULLSCREEN_DIALOG", alert.strata)   -- over the settings window

      Wait(2)
      assert.equal("Prayer of Mending ready", Alert())
      Wait(0.4)
      assert.is_nil(Alert())
      Wait(60)
      assert.is_nil(Alert())
      assert.equal(1, #addon.played)
    end)

    it("restarts the timer on a recast", function()
      Watching({ spell = "Prayer of Mending", sound = "chime", combatOnly = true })
      SetCombat(true)
      Cast(MENDING)
      Wait(6)
      Cast(MENDING)
      Wait(6)
      assert.is_nil(Alert())
      Wait(4)
      assert.equal("Prayer of Mending ready", Alert())
      assert.equal(1, #addon.played)
    end)

    it("shows two alerts due together one above the other, each for its full 2 seconds", function()
      LogIn({ {
        { spell = "Prayer of Mending", sound = "chime", combatOnly = true },
        { spell = "Mind Blast", sound = "alarm", combatOnly = true },
      }, {} })
      SetCombat(true)
      Cast(MENDING)
      Wait(2)
      Cast(MIND_BLAST)   -- 8 seconds, so both are ready together
      Wait(8)
      local shown = Alerts()
      table.sort(shown)
      assert.same({ "Mind Blast ready", "Prayer of Mending ready" }, shown)
      assert.equal(2, #addon.played)
      assert.is_true(_G.HealWallSpellAlert2.anchor[5] > _G.HealWallSpellAlert1.anchor[5])
      Wait(2)
      assert.equal(2, #Alerts())
      Wait(0.4)
      assert.same({}, Alerts())

      _G.HealWall.ShowTestAlert(1)
      _G.HealWall.ShowTestAlert(1)   -- the same spell's alert shows again, not a second
      assert.same({ "Prayer of Mending ready" }, Alerts())
    end)

    it("shows at most 3 alerts at once, a 4th taking the place of the one shown longest", function()
      LogIn({ {
        { spell = "Prayer of Mending", sound = "chime", combatOnly = true },   -- 10 seconds
        { spell = "Mind Blast", sound = "chime", combatOnly = true },          -- 8
        { spell = "Circle of Healing", sound = "chime", combatOnly = true },   -- 6
        { spell = "Power Word: Shield", sound = "chime", combatOnly = true },  -- 4
      }, {} })
      SetCombat(true)
      Cast(MENDING)
      Wait(2.2)
      Cast(MIND_BLAST)
      Wait(2.2)
      Cast(401946)
      Wait(2.2)
      Cast(17)
      Wait(3.4)
      for _ = 1, 3 do Wait(0.2) end
      assert.same({ "Power Word: Shield ready", "Mind Blast ready", "Circle of Healing ready" }, Alerts())
      assert.is_nil(_G.HealWallSpellAlert4)
      assert.equal(4, #addon.played)
    end)

    it("learns a cooldown out of combat, talents included, and counts it in combat", function()
      Watching({ spell = "Mind Blast", sound = "chime", combatOnly = false })
      addon.cooldowns[MIND_BLAST] = { addon.now, 6.5 }   -- 8 seconds, shortened by a talent
      Cast(MIND_BLAST)
      assert.same({ { [MIND_BLAST] = 6.5 }, {} }, _G.HealWallCharDB.alertCooldownsBySpec)
      Wait(7)

      SetCombat(true)
      Cast(MIND_BLAST)
      Wait(6.4)
      assert.same({}, Alerts())
      Wait(0.1)
      assert.equal("Mind Blast ready", Alert())
    end)

    it("learns each spec's cooldowns apart, as their talents differ", function()
      local mindBlast = { spell = "Mind Blast", sound = "chime", combatOnly = false }
      LogIn({ { mindBlast }, { mindBlast } })
      SwitchSpec(2)
      addon.cooldowns[MIND_BLAST] = { addon.now, 5.5 }   -- Shadow's talent shortens it
      Cast(MIND_BLAST)
      Wait(6)

      SwitchSpec(1)   -- Holy, without the talent
      SetCombat(true)
      Cast(MIND_BLAST)
      Wait(7.9)
      assert.same({}, Alerts())
      Wait(0.1)
      assert.equal("Mind Blast ready", Alert())
      assert.same({ {}, { [MIND_BLAST] = 5.5 } }, _G.HealWallCharDB.alertCooldownsBySpec)
    end)

    it("reads the game's cooldown as it publishes it after an out of combat cast", function()
      Watching({ spell = "Prayer of Mending", sound = "chime", combatOnly = false })
      addon.cooldowns[MENDING] = { addon.now, 1.5 }   -- only the global cooldown yet
      Cast(MENDING)
      addon.cooldowns[MENDING] = { addon.now, 9 }   -- a set bonus's shorter cooldown
      fire("SPELL_UPDATE_COOLDOWN")
      assert.same({ [MENDING] = 9 }, _G.HealWallCharDB.alertCooldownsBySpec[1])
      Wait(8.9)
      assert.is_nil(Alert())
      Wait(0.1)
      assert.equal("Prayer of Mending ready", Alert())
      local caster
      for _, frame in ipairs(addon.frames) do
        if frame.unitEvents.UNIT_SPELLCAST_SUCCEEDED and frame.unitEvents.UNIT_SPELLCAST_SUCCEEDED[1] == "player"
          and frame.scripts.OnEvent and not frame.events.UNIT_SPELLCAST_SENT then caster = frame end
      end
      assert.is_nil(caster.events.SPELL_UPDATE_COOLDOWN)   -- heard only while a read waits
    end)

    it("reads the game's cooldown out of combat, unless it is only the global cooldown", function()
      Watching({ spell = "Inner Focus", sound = "chime", combatOnly = false })
      addon.cooldowns[INNER_FOCUS] = { addon.now, 1.5 }
      Cast(INNER_FOCUS)   -- nothing learned yet, so the table's 180 seconds
      Wait(179.9)
      assert.is_nil(Alert())
      Wait(0.1)
      assert.equal("Inner Focus ready", Alert())

      Wait(3)
      addon.cooldowns[INNER_FOCUS] = { addon.now - 1, 150 }
      Cast(INNER_FOCUS)
      Wait(148.9)
      assert.is_nil(Alert())
      Wait(0.1)
      assert.equal("Inner Focus ready", Alert())
    end)

    it("falls back to the listed cooldown out of combat while the game's is secret", function()
      Watching({ spell = "Prayer of Mending", sound = "chime", combatOnly = false })
      local secret = {}
      addon.cooldowns[MENDING] = { secret, secret }
      _G.issecretvalue = function(value) return value == secret end
      Cast(MENDING)
      Wait(10)
      assert.equal("Prayer of Mending ready", Alert())
    end)

    it("skips an In combat only alert whose cooldown ends out of combat", function()
      Watching({ spell = "Prayer of Mending", sound = "chime", combatOnly = true })
      Cast(MENDING)
      Wait(10)
      assert.is_nil(Alert())

      SetCombat(true)
      Cast(MENDING)
      Wait(5)
      SetCombat(false)
      Wait(5)
      assert.is_nil(Alert())

      Cast(MENDING)   -- out of combat, with combat started before it's ready
      SetCombat(true)
      Wait(10)
      assert.equal("Prayer of Mending ready", Alert())
    end)

    it("watches only the spec in use's spells", function()
      Watching({ spell = "Prayer of Mending", sound = "chime", combatOnly = false })
      Cast(MENDING)
      SwitchSpec(2)
      Wait(10)
      assert.is_nil(Alert())
      Cast(MENDING)
      assert.is_nil(next(addon.timers))

      SwitchSpec(1)
      Cast(MENDING)
      Wait(10)
      assert.equal("Prayer of Mending ready", Alert())
    end)

    it("shows an alert without a sound set to None", function()
      Watching({ spell = "Prayer of Mending", combatOnly = false })
      Cast(MENDING)
      Wait(10)
      assert.equal("Prayer of Mending ready", Alert())
      assert.same({}, addon.played)
    end)

    it("ignores spells it doesn't watch and casts it can't read", function()
      Watching({ spell = "Prayer of Mending", sound = "chime", combatOnly = false })
      local secret = {}
      _G.issecretvalue = function(value) return value == secret end
      Cast(INNER_FOCUS)
      Cast(secret)
      Cast(12345)
      assert.is_nil(next(addon.timers))
    end)
  end)

  describe("the Alerts page", function()
    local function Page() return addon.OpenSettingsPage("Alerts") end

    local function Shown(frames)
      local shown = {}
      for _, frame in ipairs(frames) do
        if frame:IsShown() then shown[#shown + 1] = frame end
      end
      return shown
    end

    local function Button(text)
      for _, button in ipairs(addon.FramesOn(Page(), "Button")) do
        if rawget(button, "text") == text and button:IsShown() then return button end
      end
      error("no button " .. text)
    end

    local function Click(button) button.scripts.OnClick(button) end

    -- Each row as the page shows it, such as "Prayer of Mending · Chime · x"
    local function Rows()
      local picks = Shown(addon.DropdownsOn(Page()))
      local boxes = Shown(addon.FramesOn(Page(), "CheckButton"))
      local rows = {}
      for index, box in ipairs(boxes) do
        local spell, sound = picks[2 * index - 1], picks[2 * index]
        rows[index] = spell.label.text .. " · " .. sound.label.text .. " · " .. (box:GetChecked() and "x" or "-")
      end
      return rows
    end

    -- Opens a pull-down, 1 the first row's spell and 2 its sound, and picks the choice of that text
    local function Pick(pull, text)
      local pick = Shown(addon.DropdownsOn(Page()))[pull]
      pick.scripts.OnClick(pick)
      for _, item in ipairs(_G.HealWallDropdownList.items) do
        if item:IsShown() and item.label.text == text then return item.scripts.OnClick(item) end
      end
      error("no choice " .. text)
    end

    local function Choices(pull)
      local pick = Shown(addon.DropdownsOn(Page()))[pull]
      pick.scripts.OnClick(pick)
      local texts = {}
      for index, item in ipairs(addon.ListShowing()) do texts[index] = item[1] end
      pick.scripts.OnClick(pick)
      return texts
    end

    local function Choose(group)
      local switch = addon.FramesOn(Page(), "Button")[group]
      switch.scripts.OnClick(switch)
    end

    it("sits after Consumables in the list of pages, with a Spec card like it", function()
      LogIn()
      local window = _G.HealWallSettings
      assert.is_true(window.rail.Alerts.anchor[3] < window.rail.Consumables.anchor[3])
      local switch = addon.FramesOn(Page(), "Button")
      assert.equal("Holy · in use", switch[1].text)
      assert.equal("Shadow", switch[2].text)
    end)

    it("is a Priest's page only, as every spell it watches is a priest's", function()
      local _, fireMage = addon.Load()
      addon.class = "MAGE"
      fireMage("ADDON_LOADED", addon.ADDON)
      fireMage("PLAYER_LOGIN")
      assert.is_nil(_G.HealWallSettings.rail.Alerts)
    end)

    it("adds a row for a known spell with a sound, edits it and removes it, saved for this spec", function()
      LogIn()
      Click(Button("+ Add a spell"))
      assert.same({ "Inner Focus · Chime · x" }, Rows())
      assert.same({ { spell = "Inner Focus", sound = "chime", combatOnly = true } }, _G.HealWallCharDB.alertsBySpec[1])

      Click(Button("+ Add a spell"))
      assert.same({ "Inner Focus · Chime · x", "Mind Blast · Chime · x" }, Rows())
      assert.same({ "Inner Focus", "Prayer of Mending" }, Choices(1))   -- known spells, none another row watches
      assert.same({ "None", "Chime", "Raid warning", "Ready check", "Alarm" }, Choices(2))

      Pick(1, "Prayer of Mending")
      Pick(2, "Raid warning")
      local box = Shown(addon.FramesOn(Page(), "CheckButton"))[1]
      box:SetChecked(false)   -- the game flips it before its OnClick
      Click(box)
      assert.same({ "Prayer of Mending · Raid warning · -", "Mind Blast · Chime · x" }, Rows())
      assert.same({ spell = "Prayer of Mending", sound = "raidWarning", combatOnly = false },
        _G.HealWallCharDB.alertsBySpec[1][1])

      Pick(4, "None")
      assert.is_nil(_G.HealWallCharDB.alertsBySpec[1][2].sound)
      assert.equal("Mind Blast · None · x", Rows()[2])

      Click(Button("x"))
      assert.same({ "Mind Blast · None · x" }, Rows())
      assert.equal(1, #_G.HealWallCharDB.alertsBySpec[1])
      assert.same({}, _G.HealWallCharDB.alertsBySpec[2])
    end)

    it("stops offering to add once every known spell is listed", function()
      LogIn()
      for _ = 1, 3 do Click(Button("+ Add a spell")) end
      assert.equal(3, #Rows())
      assert.has_error(function() Button("+ Add a spell") end)
    end)

    it("holds up to 7 spells, so the test button stays inside the window", function()
      LogIn()
      for _, spellID in ipairs({ 401946, 402174, 17, 10060, 6346, 586, 15286 }) do
        table.insert(addon.spells, { "Spell", "", spellID })
      end
      for _ = 1, 7 do Click(Button("+ Add a spell")) end
      assert.equal(7, #Rows())
      assert.has_error(function() Button("+ Add a spell") end)

      -- The Spec card, the spells' card and the Show card, each 10 apart, with the note under
      local page = Page()
      local cards = {}
      for _, frame in ipairs(addon.FramesOn(page, "Frame")) do
        if rawget(frame, "chip") then cards[#cards + 1] = frame end
      end
      assert.equal(3, #cards)
      local used = 10 + 10 + 8 + 40   -- the gaps, the note's and its three lines'
      for _, card in ipairs(cards) do used = used + card:GetHeight() end
      assert.is_true(used <= 610 - 54 - 26 - 14 - 10, used)
    end)

    it("edits the spec in use until switched, each spec keeping its own list", function()
      LogIn({ { { spell = "Prayer of Mending", sound = "chime", combatOnly = true } }, {} })
      assert.same({ "Prayer of Mending · Chime · x" }, Rows())
      Choose(2)
      assert.same({}, Rows())
      Click(Button("+ Add a spell"))
      assert.same({ { spell = "Inner Focus", sound = "chime", combatOnly = true } }, _G.HealWallCharDB.alertsBySpec[2])
      Choose(1)
      assert.same({ "Prayer of Mending · Chime · x" }, Rows())

      SwitchSpec(2)
      assert.equal("Shadow · in use", addon.FramesOn(Page(), "Button")[2].text)
      assert.same({ "Inner Focus · Chime · x" }, Rows())
    end)

    it("shows a test alert for the first row with its sound, or Prayer of Mending with a chime", function()
      LogIn()
      Click(Button("Show a test alert"))
      assert.equal("Prayer of Mending ready", Alert())
      assert.same({ { CHIME, "Master" } }, addon.played)

      Wait(3)
      Click(Button("+ Add a spell"))
      Pick(2, "Raid warning")
      Click(Button("Show a test alert"))
      assert.equal("Inner Focus ready", Alert())
      assert.same({ RAID_WARNING, "Master" }, addon.played[2])
    end)
  end)
end)
