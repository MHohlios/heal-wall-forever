-- The missing buffs' icons, tiles and button, around the game's combat and secrecy rules
local addon = require("spec.helpers.addon")

describe("missing buffs", function()
  local fire, units
  local PRIEST_SPELLS = {
    { "Power Word: Fortitude", "Rank 1", 1243 }, { "Power Word: Fortitude", "Rank 2", 1244 },
    { "Divine Spirit", "Rank 1", 14752 }, { "Shadow Protection", "Rank 1", 976 }, { "Inner Fire", "Rank 1", 588 },
  }
  local FORTITUDE, SPIRIT, SHADOW, INNER_FIRE = 1244, 14752, 976, 588

  -- Each frame the game runs every shown frame's OnUpdate
  local function NextFrame()
    for _, frame in ipairs(addon.frames) do
      if frame.scripts.OnUpdate and frame:IsShown() then frame.scripts.OnUpdate(frame) end
    end
  end

  local function Wait(seconds)
    addon.now = addon.now + seconds
    for timer in pairs(addon.timers) do
      if timer.due <= addon.now then
        addon.timers[timer] = nil
        timer.callback()
      end
    end
    NextFrame()
  end

  -- Puts a unit on a bar, as its group header does
  local function Seat(bar, unit)
    bar.scripts.OnAttributeChanged(bar, "unit", unit)
  end

  local function Bar(index, column)
    return _G["HealWall" .. (column or "MyGroup")]:GetAttribute("child" .. index)
  end

  local function Button() return _G.HealWallNextBuff end
  local function BattleButton() return _G.HealWallBattleBuff end

  local function StubUnits()
    _G.UnitName = function(unit) return units[unit] and units[unit].name or "Fikus" end
    _G.UnitClass = function(unit) return "", units[unit] and units[unit].class or addon.class, 5 end
    _G.UnitExists = function(unit) return units[unit] ~= nil end
    _G.UnitIsVisible = function(unit) return units[unit] ~= nil and not units[unit].unseen end
    _G.UnitIsUnit = function(unit, other) return unit == other end
    _G.UnitIsConnected = function(unit) return not units[unit].offline end
    _G.UnitIsDead = function(unit) return units[unit].dead or false end
    _G.UnitIsGhost = function(unit) return units[unit].ghost or false end
    _G.UnitHealthMax = function() return 1000 end
    for _, name in ipairs({ "UnitHealth", "UnitPower", "UnitPowerMax", "UnitInRange" }) do
      _G[name] = function() return 0 end
    end
    _G.RAID_CLASS_COLORS = {}
    _G.Enum.PowerType = { Mana = 0 }
  end

  local function LogIn(class, spells)
    local _
    _, fire = addon.Load()
    addon.class = class or "PRIEST"
    addon.spells = spells or PRIEST_SPELLS
    units = { player = { name = "Fikus", class = addon.class } }
    StubUnits()
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")
  end

  -- Logs in with these players on my group's bars after mine, and lets the first scan run
  local function Join(members)
    LogIn()
    Seat(Bar(1), "player")
    for index, member in ipairs(members or {}) do
      units["party" .. index] = member
      Seat(Bar(index + 1), "party" .. index)
    end
    NextFrame()
  end

  local function AurasChanged(bar)
    bar.scripts.OnEvent(bar, "UNIT_AURA")
  end

  -- Gives a unit auras that never run out
  local function Buff(unit, ...)
    addon.auras[unit] = addon.auras[unit] or {}
    for _, spellID in ipairs({ ... }) do addon.auras[unit][spellID] = 0 end
  end

  -- The icons on a bar, left to right
  local function Icons(bar)
    local icons = {}
    if not bar.missingIcons:IsShown() then return icons end
    for _, shown in ipairs(bar.missingIcons.Icons) do
      if shown.icon:IsShown() then icons[#icons + 1] = shown.icon.texture end
    end
    return icons
  end

  -- The tiles under the button, the one about to be cast in brackets
  local function Tiles()
    local tiles = {}
    for _, tile in ipairs(Button().Tiles) do
      if tile:IsShown() then
        local text = tile.Icon.texture .. tile.Count.text
        tiles[#tiles + 1] = tile.Border.color[2] == 0.82 and "[" .. text .. "]" or text
      end
    end
    return tiles
  end

  -- What the button says and what a click would cast
  local function Shown()
    local button = Button()
    if not button:IsShown() then return nil end
    return button.Name.text .. ", " .. button.Detail.text, button:GetAttribute("spell"), button:GetAttribute("unit")
  end

  -- The frame that runs the missing buffs' refresh on the next frame
  local function Updater()
    for _, frame in ipairs(addon.frames) do
      if frame.events.UNIT_SPELLCAST_SENT then return frame end
    end
  end

  -- Runs the missing buffs' refresh alone, if it was asked for
  local function Refresh()
    local updater = Updater()
    if updater:IsShown() then updater.scripts.OnUpdate(updater) end
  end

  -- Lets time pass, as Wait does, refreshing the missing buffs alone
  local function WaitForRefresh(seconds)
    addon.now = addon.now + seconds
    for timer in pairs(addon.timers) do
      if timer.due <= addon.now then
        addon.timers[timer] = nil
        timer.callback()
      end
    end
    Refresh()
  end

  -- The widget writes run makes, on every frame, texture and font string but the updater
  local WRITES = {
    "SetTexture", "SetColorTexture", "SetText", "SetFormattedText", "SetTextColor", "SetAttribute", "SetShown",
    "Show", "Hide", "SetAlpha", "SetDesaturated",
  }
  local function Writes(run)
    local writes, updater = {}, Updater()
    for _, frame in ipairs(addon.frames) do
      for _, method in ipairs(frame ~= updater and WRITES or {}) do
        local original = frame[method]
        rawset(frame, method, function(...)
          writes[#writes + 1] = method
          return original(...)
        end)
      end
    end
    run()
    return writes
  end

  -- The kilobytes run allocates, the collector stopped. The game's aura tables are its own,
  -- so the aura reader here gives one table back each time.
  local function Allocated(run)
    local aura = {}
    _G.C_UnitAuras.GetUnitAuraBySpellID = function(unit, spellID)
      local expiration = addon.auras[unit] and addon.auras[unit][spellID]
      if not expiration then return nil end
      aura.expirationTime = expiration
      return aura
    end
    run()   -- once first, for anything built once and kept
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    run()
    local allocated = collectgarbage("count") - before
    collectgarbage("restart")
    return allocated
  end

  it("shows my own missing buffs alone, and casts the highest rank of the first on me", function()
    Join()
    assert.same({ "icon1244", "icon14752", "icon976", "icon588" }, Icons(Bar(1)))
    assert.same({ "Fortitude, on you", FORTITUDE, "player" }, { Shown() })
    assert.same({ "[icon1244×1]", "icon14752×1", "icon976×1", "icon588×1" }, Tiles())
  end)

  it("goes through my group by buff, then hides once nobody misses anything", function()
    Join({ { name = "Yolo", class = "WARRIOR" }, { name = "Mossy", class = "DRUID" } })
    assert.same({ "[icon1244×3]", "icon14752×2", "icon976×3", "icon588×1" }, Tiles())
    assert.same({ "icon1244", "icon976" }, Icons(Bar(2)))

    Buff("player", FORTITUDE, SPIRIT, SHADOW, INNER_FIRE)
    AurasChanged(Bar(1))
    assert.same({ "Fortitude, on you", FORTITUDE, "player" }, { Shown() })   -- until the next frame
    NextFrame()
    assert.same({ "Fortitude, on Yolo", FORTITUDE, "party1" }, { Shown() })

    Buff("party1", FORTITUDE, SHADOW)
    Buff("party2", FORTITUDE, SHADOW)
    AurasChanged(Bar(2))
    AurasChanged(Bar(3))
    NextFrame()
    assert.same({ "Spirit, on Mossy", SPIRIT, "party2" }, { Shown() })
    assert.same({ "[icon14752×1]" }, Tiles())

    Buff("party2", SPIRIT)
    AurasChanged(Bar(3))
    NextFrame()
    assert.is_nil(Shown())
    assert.is_nil(Button():GetAttribute("spell"))   -- a key still clicks a hidden button
    assert.same({}, Icons(Bar(3)))
    assert.is_nil(next(addon.timers))   -- nothing left to poll
  end)

  it("follows people in and out of range twice a second, grey when only someone far is left", function()
    Join({ { name = "Yolo", class = "WARRIOR" }, { name = "Mossy", class = "DRUID" } })
    Buff("player", FORTITUDE, SPIRIT, SHADOW, INNER_FIRE)
    Buff("party2", SPIRIT, SHADOW)
    Buff("party1", SHADOW)
    Wait(0.5)
    assert.same({ "Fortitude, on Yolo", FORTITUDE, "party1" }, { Shown() })

    addon.outOfRange.party1 = true
    Wait(0.5)
    assert.same({ "Fortitude, on Mossy", FORTITUDE, "party2" }, { Shown() })
    assert.same({ "[icon1244×2]" }, Tiles())

    Buff("party2", FORTITUDE)
    Wait(0.5)
    assert.same({ "Fortitude, Yolo: too far", nil, "party1" }, { Shown() })
    assert.is_true(Button().Icon.desaturated)
    assert.same({ "icon1244×1" }, Tiles())

    addon.outOfRange.party1 = nil
    Wait(0.5)
    assert.same({ "Fortitude, on Yolo", FORTITUDE, "party1" }, { Shown() })
    assert.is_false(Button().Icon.desaturated)
  end)

  it("still reads everyone who misses something twice a second while others change nonstop", function()
    Join({ { name = "Yolo", class = "WARRIOR" }, { name = "Mossy", class = "DRUID" } })
    units.party1.unseen = true   -- no event says so
    for _ = 1, 6 do
      AurasChanged(Bar(3))
      Wait(0.1)
    end
    assert.same({}, Icons(Bar(2)))
    assert.same({ "[icon1244×2]", "icon14752×2", "icon976×2", "icon588×1" }, Tiles())
  end)

  it("casts Inner Fire, which has no range, on me", function()
    Join()
    _G.C_Spell.IsSpellInRange = function() return nil end
    Buff("player", FORTITUDE, SPIRIT, SHADOW)
    Wait(0.5)
    assert.same({ "Inner Fire, on you", INNER_FIRE, "player" }, { Shown() })
  end)

  it("leaves out dead, ghost, offline and unseen players, and pets", function()
    Join({
      { name = "Yolo", class = "WARRIOR", dead = true }, { name = "Mossy", class = "DRUID", ghost = true },
      { name = "Holly", class = "PRIEST", offline = true }, { name = "Frostina", class = "MAGE", unseen = true },
    })
    assert.same({ "[icon1244×1]", "icon14752×1", "icon976×1", "icon588×1" }, Tiles())
    for index = 2, 5 do assert.same({}, Icons(Bar(index))) end
    assert.is_nil(Bar(1, "MyGroupPets").missingIcons)

    units.party1.dead = false   -- resurrected
    Bar(2).scripts.OnEvent(Bar(2), "UNIT_HEALTH")
    units.party4.unseen = false   -- and Frostina comes closer
    Bar(5).scripts.OnEvent(Bar(5), "UNIT_IN_RANGE_UPDATE")
    NextFrame()
    assert.same({ "[icon1244×3]", "icon14752×2", "icon976×3", "icon588×1" }, Tiles())
  end)

  it("drops a player who leaves", function()
    Join({ { name = "Yolo", class = "WARRIOR" } })
    Seat(Bar(2), nil)
    NextFrame()
    assert.same({ "[icon1244×1]", "icon14752×1", "icon976×1", "icon588×1" }, Tiles())
  end)

  it("buffs me, then my group, then the raid's others, with smaller icons on their bars", function()
    Join()
    units.raid1 = { name = "Tanky", class = "WARRIOR" }
    units.raid2 = { name = "Yolo", class = "WARRIOR" }
    Seat(Bar(1), "raid2")   -- a tank, listed above me
    Seat(Bar(2), "player")
    Seat(Bar(1, "Compact1"), "raid1")
    NextFrame()
    assert.equal("Fortitude, on you", (Shown()))
    assert.equal("player", Button().Tiles[1]:GetAttribute("unit"))   -- Fortitude's tile too
    Buff("player", FORTITUDE)
    Wait(0.5)
    assert.equal("Fortitude, on Yolo", (Shown()))
    Buff("raid2", FORTITUDE)
    Wait(0.5)
    assert.equal("Fortitude, on Tanky", (Shown()))
    assert.same({ "icon1244", "icon976" }, Icons(Bar(1, "Compact1")))
    assert.equal(7, Bar(1, "Compact1").missingIcons.height)
  end)

  it("checks again when a buff drops under 2 minutes, and not before", function()
    Join()
    Buff("player", SPIRIT, SHADOW, INNER_FIRE)
    addon.auras.player[FORTITUDE] = addon.now + 1800
    AurasChanged(Bar(1))
    NextFrame()
    assert.is_nil(Shown())
    local timer = next(addon.timers)
    assert.equal(addon.now + 1680, timer.due)
    Wait(1680)
    assert.is_nil(Shown())   -- exactly 2 minutes left
    Wait(0.1)
    assert.equal("Fortitude, on you", (Shown()))
  end)

  describe("after a cast fails", function()
    local function Click() Button().scripts.PreClick(Button(), "LeftButton", true) end

    local function CastEvent(event, spellID, castGUID)
      fire(event, "player", castGUID or "Cast-1", spellID)
      NextFrame()
    end

    local function Sent(castGUID)
      fire("UNIT_SPELLCAST_SENT", "player", "Yolo", castGUID, FORTITUDE)
    end

    before_each(function()
      Join({ { name = "Yolo", class = "WARRIOR" }, { name = "Mossy", class = "DRUID" } })
      Buff("player", FORTITUDE, SPIRIT, SHADOW, INNER_FIRE)
      Wait(0.5)
      assert.equal("Fortitude, on Yolo", (Shown()))
    end)

    it("tries the others for a few seconds, then comes back", function()
      Click()
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE)
      assert.equal("Fortitude, on Mossy", (Shown()))
      Wait(5)
      assert.equal("Fortitude, on Yolo", (Shown()))
    end)

    it("ignores failures that aren't this button's", function()
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE)   -- nothing clicked
      assert.equal("Fortitude, on Yolo", (Shown()))
      Click()
      CastEvent("UNIT_SPELLCAST_FAILED", 139)
      assert.equal("Fortitude, on Yolo", (Shown()))
      CastEvent("UNIT_SPELLCAST_SUCCEEDED", FORTITUDE)
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE)   -- a later cast, from a bar
      assert.equal("Fortitude, on Yolo", (Shown()))
    end)

    it("blames only the button's own cast, once", function()
      Click()
      Sent("Cast-1")
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE, "Cast-2")   -- from an action bar
      assert.equal("Fortitude, on Yolo", (Shown()))
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE, "Cast-1")
      assert.equal("Fortitude, on Mossy", (Shown()))
      Wait(4)
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE, "Cast-3")   -- a later one, from a bar
      Wait(1)
      assert.equal("Fortitude, on Yolo", (Shown()))
    end)

    local function Release() Button().scripts.PreClick(Button(), "LeftButton", false) end

    it("blames whoever a release cast on, not whom the press was for", function()
      Click()
      Buff("party1", FORTITUDE)   -- someone else buffs Yolo while the mouse is held
      Wait(0.5)
      assert.equal("Fortitude, on Mossy", (Shown()))
      Release()
      Sent("Cast-1")
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE)
      addon.auras.party1 = nil   -- both need it again
      Wait(0.5)
      assert.equal("Fortitude, on Yolo", (Shown()))
      addon.outOfRange.party1 = true
      Buff("party2", SHADOW)
      units.party3 = { name = "Holly", class = "PRIEST" }
      Seat(Bar(4), "party3")
      Wait(0.5)   -- range is read again twice a second
      assert.equal("Fortitude, on Holly", (Shown()))   -- Mossy waits behind her
    end)

    it("blames whoever the press cast on when the button moves before the release", function()
      Click()
      Sent("Cast-1")
      addon.outOfRange.party1 = true
      Wait(0.5)
      assert.equal("Fortitude, on Mossy", (Shown()))
      Release()
      addon.outOfRange.party1 = nil
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE)
      assert.equal("Fortitude, on Mossy", (Shown()))   -- Yolo waits behind
    end)

    it("blames whoever a release cast on after a press on the grey button", function()
      addon.outOfRange.party1, addon.outOfRange.party2 = true, true
      Wait(0.5)
      assert.equal("Fortitude, Yolo: too far", (Shown()))
      Click()
      addon.outOfRange = {}
      Wait(0.5)
      assert.equal("Fortitude, on Yolo", (Shown()))
      Release()
      Sent("Cast-1")
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE)
      assert.equal("Fortitude, on Mossy", (Shown()))
    end)

    it("forgets a click that cast nothing, before a cast from elsewhere fails", function()
      Click()
      Wait(1)
      Sent("Cast-2")
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE, "Cast-2")
      assert.equal("Fortitude, on Yolo", (Shown()))
    end)

    it("leaves nothing to blame when the press already failed before the release", function()
      Click()
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE)
      Release()
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE, "Cast-2")   -- from an action bar
      assert.equal("Fortitude, on Mossy", (Shown()))
    end)

    it("doesn't blame the player for a click during the global cooldown", function()
      addon.onCooldown = true
      Click()
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE)
      assert.equal("Fortitude, on Yolo", (Shown()))
    end)

    it("ignores a failure whose spell is secret, even the button's own", function()
      Click()
      _G.issecretvalue = function(value) return value == FORTITUDE end
      CastEvent("UNIT_SPELLCAST_FAILED", FORTITUDE)
      assert.equal("Fortitude, on Yolo", (Shown()))
    end)
  end)

  describe("a tile", function()
    -- The shown tile for a buff, by the spell its icon shows
    local function Tile(spellID)
      for _, tile in ipairs(Button().Tiles) do
        if tile:IsShown() and tile.Icon.texture == "icon" .. spellID then return tile end
      end
    end

    local function Casts(spellID)
      local tile = Tile(spellID)
      return tile:GetAttribute("unit"), tile:GetAttribute("spell")
    end

    local function Hover(spellID)
      local tile = Tile(spellID)
      tile.scripts.OnEnter(tile)
      return GameTooltip.lines
    end

    it("shows the drag ring on entering it straight from outside the display", function()
      local ring, tile = _G.HealWallDragRing, Tile(FORTITUDE)
      ring.Columns[1].mouseOver = true
      tile.scripts.OnEnter(tile)
      assert.equal(1, ring.alpha)
      assert.is_function(ring.scripts.OnUpdate)
    end)

    before_each(function()
      Join({ { name = "Yolo", class = "WARRIOR" }, { name = "Mossy", class = "DRUID" } })
      Buff("player", FORTITUDE, SPIRIT, SHADOW, INNER_FIRE)
      Wait(0.5)
    end)

    it("casts its own buff on the first who misses it, on release whatever the key-down setting", function()
      assert.equal("Fortitude, on Yolo", (Shown()))
      assert.same({ "party2", SPIRIT }, { Casts(SPIRIT) })
      assert.same({ "party1", SHADOW }, { Casts(SHADOW) })
      local tile = Tile(SPIRIT)
      assert.same({ "AnyUp" }, tile.clicks)
      assert.is_false(tile:GetAttribute("useOnKeyDown"))
      assert.equal("spell", tile:GetAttribute("type"))
    end)

    it("casts on me first, then puts someone whose cast from a tile failed behind the others", function()
      addon.auras.player = nil
      AurasChanged(Bar(1))
      Wait(0.5)
      assert.same({ "player", FORTITUDE }, { Casts(FORTITUDE) })

      Buff("player", FORTITUDE)
      Wait(0.5)
      assert.same({ "party1", FORTITUDE }, { Casts(FORTITUDE) })
      local tile = Tile(FORTITUDE)
      tile.scripts.PreClick(tile, "LeftButton", false)
      fire("UNIT_SPELLCAST_FAILED", "player", "Cast-1", FORTITUDE)
      NextFrame()
      assert.same({ "party2", FORTITUDE }, { Casts(FORTITUDE) })
      assert.equal("Fortitude, on Mossy", (Shown()))   -- the button waits on Yolo too
    end)

    it("fades and casts nothing with nobody in range, saying who is too far", function()
      addon.outOfRange.party2 = true
      Wait(0.5)
      assert.same({ "party2" }, { Casts(SPIRIT) })
      assert.is_true(Tile(SPIRIT).Icon.desaturated)
      assert.same({ "Divine Spirit: Mossy is too far", "Nothing to cast in range" }, Hover(SPIRIT))
      assert.same({ "[icon1244×2]", "icon14752×1", "icon976×2" }, Tiles())   -- Fortitude still gold
    end)

    it("names whom it casts on in its tooltip, following them while hovered", function()
      assert.same({ "Divine Spirit on Mossy", "Click: cast it now" }, Hover(SPIRIT))
      addon.auras.player = nil
      AurasChanged(Bar(1))
      Wait(0.5)
      assert.same({ "Divine Spirit on you", "Click: cast it now" }, GameTooltip.lines)
    end)

    it("is never armed in combat or while auras are secret", function()
      addon.inCombat, addon.secretAuras = true, true
      fire("PLAYER_REGEN_DISABLED")
      addon.outOfRange.party2 = true
      Wait(0.5)   -- an error here means a blocked action
      assert.same({ "party2", SPIRIT }, { Casts(SPIRIT) })

      addon.inCombat = false
      fire("PLAYER_REGEN_ENABLED")
      Wait(0.5)
      assert.is_false(Button():IsShown())   -- and the tiles on it
      assert.same({ "party2", SPIRIT }, { Casts(SPIRIT) })

      addon.secretAuras = false
      fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 0)
      NextFrame()
      assert.same({ "party2" }, { Casts(SPIRIT) })
    end)
  end)

  describe("Prayers", function()
    local PRAYER, SACRED = 21564, 17029

    local function FortitudeTile()
      for _, tile in ipairs(Button().Tiles) do
        if tile:IsShown() and tile.Icon.texture == "icon" .. FORTITUDE then return tile end
      end
    end

    local function HasBadge() return FortitudeTile().Badge:IsShown() end

    local function Hover()
      local tile = FortitudeTile()
      tile.scripts.OnEnter(tile)
      return GameTooltip.lines
    end

    local function BagsChanged()
      fire("BAG_UPDATE_DELAYED")
      NextFrame()
    end

    -- Me, buffed already, and three in my party missing Fortitude alone
    before_each(function()
      LogIn("PRIEST", {
        { "Power Word: Fortitude", "Rank 2", FORTITUDE }, { "Prayer of Fortitude", "Rank 2", PRAYER },
        { "Divine Spirit", "Rank 1", SPIRIT },
      })
      addon.bags[SACRED] = 14
      addon.manaCosts[FORTITUDE], addon.manaCosts[PRAYER] = 1695, 3400
      Seat(Bar(1), "player")
      Buff("player", FORTITUDE, SPIRIT)
      for index, name in ipairs({ "Yolo", "Brak", "Tosh" }) do
        units["party" .. index] = { name = name, class = "WARRIOR" }
        Seat(Bar(index + 1), "party" .. index)
        Buff("party" .. index, SPIRIT)
      end
      NextFrame()
    end)

    it("casts the Prayer on me once 3 need it, with a G on its tile", function()
      assert.same({ "Prayer of Fortitude, 3 need it", PRAYER, "player" }, { Shown() })
      assert.same({ "player", PRAYER }, { FortitudeTile():GetAttribute("unit"), FortitudeTile():GetAttribute("spell") })
      assert.is_true(HasBadge())
      assert.same({ "Prayer of Fortitude on everyone near you", "3 need it · saves 1,685 mana",
        "Uses 1 Sacred Candle (14 left)" }, Hover())
    end)

    it("counts the candles once each time the bags change", function()
      local counted, count = 0, _G.C_Item.GetItemCount
      _G.C_Item.GetItemCount = function(itemID)
        if itemID == SACRED then counted = counted + 1 end
        return count(itemID)
      end
      BagsChanged()
      Wait(0.5)
      Wait(0.5)
      Hover()
      assert.equal(1, counted)
      addon.bags[SACRED] = 0
      BagsChanged()
      Wait(0.5)
      assert.equal(2, counted)
      assert.is_false(HasBadge())
    end)

    it("allocates nothing to refresh a bar that changed nothing, the Prayer still chosen", function()
      assert.equal(0, Allocated(function()
        AurasChanged(Bar(2))
        Refresh()
      end))
      assert.is_true(HasBadge())
    end)

    it("leaves the mana saved out while the game gives no costs", function()
      addon.manaCosts = {}
      assert.equal("3 need it", Hover()[2])
    end)

    it("casts single Fortitude for 2", function()
      Buff("party3", FORTITUDE)
      AurasChanged(Bar(4))
      NextFrame()
      assert.same({ "Fortitude, on Yolo", FORTITUDE, "party1" }, { Shown() })
      assert.is_false(HasBadge())
    end)

    it("casts single Fortitude without the Prayer, or without its candle, saying why", function()
      addon.bags[SACRED] = 0
      BagsChanged()
      assert.same({ "Fortitude, on Yolo", FORTITUDE, "party1" }, { Shown() })
      assert.is_false(HasBadge())
      assert.same({ "Power Word: Fortitude on Yolo", "No Sacred Candles: one at a time", "Click: cast it now" },
        Hover())

      addon.outOfRange.party1, addon.outOfRange.party2, addon.outOfRange.party3 = true, true, true
      Wait(0.5)
      assert.same({ "Power Word: Fortitude: Yolo is too far", "No Sacred Candles: one at a time",
        "Nothing to cast in range" }, Hover())
      addon.outOfRange = {}

      addon.bags[SACRED] = 1
      BagsChanged()
      assert.equal(PRAYER, (select(2, Shown())))

      table.remove(addon.spells, 2)   -- unlearned, as on a respec
      fire("SPELLS_CHANGED")
      NextFrame()
      assert.same({ "Fortitude, on Yolo", FORTITUDE, "party1" }, { Shown() })
      assert.same({ "Power Word: Fortitude on Yolo", "Click: cast it now" }, Hover())
    end)

    it("shows only the count on a Small button", function()
      _G.HealWall.SetBuffButtonSize("small")
      NextFrame()
      assert.same({ "Prayer of Fortitude, ×3", PRAYER, "player" }, { Shown() })
    end)

    it("puts the G over the icon's corner, clear of the count", function()
      local tile = FortitudeTile()
      assert.same({ "BOTTOMRIGHT", tile.Icon, 1, -1 }, tile.Badge.anchor)
      assert.same({ "LEFT", tile.Icon, "RIGHT", 1, 0 }, tile.Count.anchor)
    end)

    it("casts single Fortitude while I lack the mana for the Prayer, saying why", function()
      addon.tooLittleMana[PRAYER] = true
      Wait(0.5)
      assert.same({ "Fortitude, on Yolo", FORTITUDE, "party1" }, { Shown() })
      assert.is_false(HasBadge())
      assert.same({ "Power Word: Fortitude on Yolo", "Not enough mana for the Prayer: one at a time",
        "Click: cast it now" }, Hover())

      addon.tooLittleMana = {}
      Wait(0.5)
      assert.equal(PRAYER, (select(2, Shown())))
    end)

    it("casts single Fortitude for a few seconds after the Prayer fails, blaming nobody", function()
      local tile = FortitudeTile()
      tile.scripts.PreClick(tile, "LeftButton", false)
      fire("UNIT_SPELLCAST_FAILED", "player", "Cast-1", PRAYER)
      NextFrame()
      assert.same({ "Fortitude, on Yolo", FORTITUDE, "party1" }, { Shown() })
      assert.equal("The Prayer just failed: one at a time", Hover()[2])

      Wait(5)
      assert.same({ "Prayer of Fortitude, 3 need it", PRAYER, "player" }, { Shown() })
    end)

    it("names both candles when the known Prayers use both", function()
      addon.spells[2] = { "Prayer of Fortitude", "Rank 1", 21562 }
      addon.spells[#addon.spells + 1] = { "Prayer of Spirit", "Rank 1", 27681 }
      addon.bags[17028] = 3
      fire("SPELLS_CHANGED")
      addon.OpenSettingsPage("Buffs")
      local texts = {}
      for _, frame in ipairs(addon.frames) do texts[rawget(frame, "text") or ""] = true end
      assert.is_true(texts["Prayers use Holy and Sacred Candles. You have 3 and 14."])
    end)

    it("counts the whole raid the client sees, beyond the single buff's range too", function()
      addon.outOfRange.party1, addon.outOfRange.party2, addon.outOfRange.party3 = true, true, true
      units.raid1 = { name = "Tanky", class = "WARRIOR" }
      Seat(Bar(1, "Compact1"), "raid1")   -- another group
      Wait(0.5)
      assert.same({ "Prayer of Fortitude, 4 need it", PRAYER, "player" }, { Shown() })

      units.party2.unseen, units.party3.unseen = true, true
      for index = 3, 4 do AurasChanged(Bar(index)) end
      NextFrame()
      assert.same({ "Fortitude, on Tanky", FORTITUDE, "raid1" }, { Shown() })
    end)

    it("casts single buffs once set to Never, saved for this character", function()
      local page = addon.OpenSettingsPage("Buffs")
      local segments = {}
      for _, frame in ipairs(addon.FramesOn(page, "Button")) do segments[frame.text] = frame end
      assert.is_true(segments["3+ need it"].fill:IsShown())
      local texts = {}
      for _, frame in ipairs(addon.frames) do texts[rawget(frame, "text") or ""] = true end
      assert.is_true(texts["Prayers use a Sacred Candle. You have 14."])

      segments.Never.scripts.OnClick(segments.Never)
      NextFrame()
      assert.equal("never", _G.HealWallCharDB.prayerWhen)
      assert.same({ "Fortitude, on Yolo", FORTITUDE, "party1" }, { Shown() })
    end)

    it("arms nothing in combat, choosing again once it ends", function()
      addon.inCombat, addon.secretAuras = true, true
      fire("PLAYER_REGEN_DISABLED")
      addon.bags[SACRED] = 0
      BagsChanged()   -- an error here means a blocked action
      Wait(0.5)
      assert.equal(PRAYER, Button():GetAttribute("spell"))

      addon.inCombat, addon.secretAuras = false, false
      fire("PLAYER_REGEN_ENABLED")
      NextFrame()
      assert.same({ "Fortitude, on Yolo", FORTITUDE, "party1" }, { Shown() })
    end)
  end)

  describe("in a raid", function()
    local PRAYER, SACRED = 21564, 17029

    -- Each compact column's tiles, in column order: G1, G2 and G4 to G8 while I'm in group 3
    local function GroupRows()
      local rows, byHolder = {}, {}
      for _, frame in ipairs(addon.frames) do
        local holder = rawget(frame, "parent")
        if rawget(frame, "style") and holder ~= Button() then
          if not byHolder[holder] then
            byHolder[holder] = {}
            rows[#rows + 1] = byHolder[holder]
          end
          table.insert(byHolder[holder], frame)
        end
      end
      return rows
    end

    -- A group's tiles as Tiles() gives them, with a G for a Prayer
    local function GroupTiles(column)
      local tiles = {}
      for _, tile in ipairs(GroupRows()[column]) do
        if tile:IsShown() then
          local text = tile.Icon.texture .. tile.Count.text .. (tile.Badge:IsShown() and "G" or "")
          tiles[#tiles + 1] = tile.Border.color[2] == 0.82 and "[" .. text .. "]" or text
        end
      end
      return tiles
    end

    local function GroupTile(column, index) return GroupRows()[column][index] end

    local function Label(text)
      for _, frame in ipairs(addon.frames) do
        if rawget(frame, "text") == text then return frame end
      end
    end

    -- Seats these members on a compact column's bars, each { unit, class }
    local function SeatGroup(column, members)
      for index, member in ipairs(members) do
        units[member[1]] = { name = member[1], class = member[2] }
        Seat(Bar(index, "Compact" .. column), member[1])
      end
    end

    -- I'm in group 3, buffed. Two warriors in G1, a mage in G2 and a warrior in G4.
    before_each(function()
      Join()
      addon.raidGroup = 3
      fire("GROUP_ROSTER_UPDATE")
      Buff("player", FORTITUDE, SPIRIT, SHADOW, INNER_FIRE)
      AurasChanged(Bar(1))
      SeatGroup(1, { { "raid1", "WARRIOR" }, { "raid2", "WARRIOR" } })
      SeatGroup(2, { { "raid4", "MAGE" } })
      SeatGroup(3, { { "raid5", "WARRIOR" } })
      NextFrame()
    end)

    it("gives each other group tiles counting it alone, casting on its next member", function()
      assert.same({ "[icon12442]", "icon9762" }, GroupTiles(1))
      assert.same({ "[icon12441]", "icon147521", "icon9761" }, GroupTiles(2))
      assert.same({ "[icon12441]", "icon9761" }, GroupTiles(3))
      assert.same({}, GroupTiles(4))   -- an empty group
      local fortitude = GroupTile(1, 1)
      assert.same({ "raid1", FORTITUDE }, { fortitude:GetAttribute("unit"), fortitude:GetAttribute("spell") })
      assert.equal("raid4", GroupTile(2, 2):GetAttribute("unit"))

      addon.outOfRange.raid1 = true
      Wait(0.5)
      assert.equal("raid2", GroupTile(1, 1):GetAttribute("unit"))
      Buff("raid2", FORTITUDE)
      Wait(0.5)
      assert.same({ "icon12441", "[icon9762]" }, GroupTiles(1))   -- nobody in range needs Fortitude
      assert.is_nil(GroupTile(1, 1):GetAttribute("spell"))
    end)

    it("keeps my group's tiles under the button, counting my group alone", function()
      assert.same({ "Fortitude, on raid1", FORTITUDE, "raid1" }, { Shown() })
      assert.same({}, Tiles())
      addon.auras.player = nil
      AurasChanged(Bar(1))
      NextFrame()
      assert.same({ "[icon1244×1]", "icon14752×1", "icon976×1", "icon588×1" }, Tiles())
    end)

    it("never gives a group a tile for Inner Fire, even with my bar in its column", function()
      addon.auras.player = nil
      Seat(Bar(3, "Compact1"), "player")   -- as the roster has me before the columns follow
      NextFrame()   -- an error here means a tile past the group's three
      assert.same({ "[icon12443]", "icon147521", "icon9763" }, GroupTiles(1))
    end)

    it("fits each group's tiles beside its label, inside the compact column", function()
      for _, side in ipairs({ "right", "left" }) do
        _G.HealWall.SetRaidSide(side)
        local holder = GroupTile(1, 1).parent
        local last = GroupTile(1, 3)   -- Fortitude, Spirit and Shadow Protection; Inner Fire is mine alone
        assert.equal(3, #GroupRows()[1])
        local point, bar, barPoint, labelToTile, labelMiddle = unpack(holder.anchor)
        -- The label's left, whichever side, and its middle: the 2 above the bar and half the label's 10
        assert.same({ "LEFT", Bar(1, "Compact1"), "TOPLEFT" }, { point, bar, barPoint })
        assert.equal(2 + 10 / 2, labelMiddle)
        assert.is_true(labelToTile >= 12)   -- past "G8"
        assert.is_true(labelToTile + last.anchor[4] + last.width <= 66)
        assert.is_true(last.height <= 10)
      end
    end)

    it("builds a secure row for each other group, anchored to a bar, as the game requires", function()
      assert.equal(21, #GroupRows())   -- seven compact columns, seven big and seven small
      for _, row in ipairs(GroupRows()) do
        assert.is_not_true(rawget(row[1].parent.anchor[2], "isRegion"))
      end
    end)

    it("casts a group's Prayer when enough in that group need it", function()
      addon.spells[#addon.spells + 1] = { "Prayer of Fortitude", "Rank 2", PRAYER }
      addon.bags[SACRED] = 5
      fire("SPELLS_CHANGED")
      SeatGroup(1, { { "raid1", "WARRIOR" }, { "raid2", "WARRIOR" }, { "raid6", "ROGUE" } })
      NextFrame()
      assert.same({ "[icon12443G]", "icon9763" }, GroupTiles(1))
      assert.same({ "player", PRAYER }, { GroupTile(1, 1):GetAttribute("unit"), GroupTile(1, 1):GetAttribute("spell") })
      assert.same({ "[icon12441]", "icon147521", "icon9761" }, GroupTiles(2))   -- one alone
      assert.same({ "Prayer of Fortitude, 5 need it", PRAYER, "player" }, { Shown() })

      _G.HealWall.SetPrayerWhen("four")
      NextFrame()
      assert.same({ "[icon12443]", "icon9763" }, GroupTiles(1))
    end)

    it("shows the drag ring on entering a group's tile straight from outside the display", function()
      local ring, tile = _G.HealWallDragRing, GroupTile(1, 1)
      ring.Columns[3].mouseOver = true   -- the first compact column's
      tile.scripts.OnEnter(tile)
      assert.equal(1, ring.alpha)
      assert.is_function(ring.scripts.OnUpdate)
    end)

    describe("My raid groups", function()
      local function Toggles()
        local toggles = {}
        for _, frame in ipairs(addon.FramesOn(addon.OpenSettingsPage("Buffs"), "Button")) do
          if frame.lit then toggles[frame.text] = frame end
        end
        return toggles
      end

      -- The numbers lit, and whether All is
      local function Lit()
        local toggles, lit = Toggles(), {}
        for group = 1, 8 do
          if toggles[tostring(group)].lit:IsShown() then lit[#lit + 1] = group end
        end
        return lit, toggles.All.lit:IsShown()
      end

      local function Click(text)
        local toggle = Toggles()[text]
        toggle.scripts.OnClick(toggle)
        NextFrame()
      end

      it("buffs every group by default, my own always", function()
        assert.is_nil(_G.HealWallCharDB.raidGroups)
        assert.same({ { 1, 2, 3, 4, 5, 6, 7, 8 }, true }, { Lit() })
        assert.is_false(Toggles()["3"].mouseEnabled)   -- mine
        assert.is_true(Toggles()["1"].mouseEnabled)
        local texts = {}
        for _, frame in ipairs(addon.frames) do texts[rawget(frame, "text") or ""] = true end
        for _, text in ipairs({ "MY RAID GROUPS", "Only Fikus", "I buff",
          "Your own group is always included. Click a number to add or remove a group." }) do
          assert.is_true(texts[text], text)
        end
      end)

      it("drops a group clicked off, saved for this character, fading its label", function()
        Click("1")
        assert.same({ [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true },
          _G.HealWallCharDB.raidGroups)
        assert.same({ { 2, 3, 4, 5, 6, 7, 8 }, false }, { Lit() })
        assert.same({}, GroupTiles(1))
        assert.equal(0.45, Label("G1").alpha)
        assert.equal(1, Label("G2").alpha)
        assert.equal("Fortitude, on raid4", (Shown()))   -- the button ignores G1

        Click("1")
        assert.is_nil(_G.HealWallCharDB.raidGroups)   -- all eight again
        assert.equal(1, Label("G1").alpha)
        assert.equal("Fortitude, on raid1", (Shown()))
      end)

      it("goes back to All from a few groups", function()
        Click("1")
        Click("2")
        Click("All")
        assert.is_nil(_G.HealWallCharDB.raidGroups)
        assert.same({ { 1, 2, 3, 4, 5, 6, 7, 8 }, true }, { Lit() })
      end)

      it("keeps buffing my own group when it isn't chosen, and ignores the others", function()
        _G.HealWall.SetRaidGroups({ [4] = true })
        NextFrame()
        assert.same({ { 3, 4 }, false }, { Lit() })
        assert.same({}, GroupTiles(1))
        assert.same({}, GroupTiles(2))
        assert.same({ "[icon12441]", "icon9761" }, GroupTiles(3))
        assert.equal("Fortitude, on raid5", (Shown()))
        addon.auras.player = nil
        AurasChanged(Bar(1))
        NextFrame()
        assert.equal("Fortitude, on you", (Shown()))

        Buff("player", FORTITUDE, SPIRIT, SHADOW, INNER_FIRE)
        Buff("raid5", FORTITUDE, SHADOW)
        AurasChanged(Bar(1))
        AurasChanged(Bar(1, "Compact3"))
        NextFrame()
        assert.is_nil(Shown())   -- G1 and G2 still miss buffs, but aren't mine
      end)

      it("counts another group's big column as that group's, not mine, in the big layout", function()
        addon.members = 25
        _G.HealWall.SetRaidLayout("bigRaidLayout", "all")
        -- The game empties the compact columns and seats G1 in its big column
        for column, count in ipairs({ 2, 1, 1 }) do
          for index = 1, count do Seat(Bar(index, "Compact" .. column), nil) end
        end
        Seat(Bar(1, "Big1"), "raid1")
        Seat(Bar(2, "Big1"), "raid2")
        _G.HealWall.SetRaidGroups({ [4] = true })
        NextFrame()
        assert.same({}, GroupTiles(8))   -- G1's big column's
        assert.is_nil(Shown())   -- G1 misses buffs, but isn't mine

        _G.HealWall.SetRaidGroups(nil)
        NextFrame()
        assert.same({ "[icon12442]", "icon9762" }, GroupTiles(8))
        assert.equal("Fortitude, on raid1", (Shown()))
      end)
    end)

    it("leaves the tiles alone in combat, following a move once it ends", function()
      addon.inCombat, addon.secretAuras = true, true
      fire("PLAYER_REGEN_DISABLED")
      addon.raidGroup = 1
      fire("GROUP_ROSTER_UPDATE")
      _G.HealWall.SetRaidGroups({ [4] = true })
      Wait(0.5)   -- an error here means a blocked action

      addon.inCombat, addon.secretAuras = false, false
      fire("PLAYER_REGEN_ENABLED")
      NextFrame()
      assert.equal("2", _G.HealWallCompact1:GetAttribute("groupFilter"))
      assert.equal(0.45, Label("G2").alpha)
      assert.equal(1, Label("G4").alpha)
      assert.same({}, GroupTiles(1))
    end)
  end)

  it("shows no group tiles outside a raid, whatever the raid groups chosen", function()
    Join()
    _G.HealWall.SetRaidGroups({ [5] = true })
    units.raid1 = { name = "Tanky", class = "WARRIOR" }
    Seat(Bar(1, "Compact1"), "raid1")
    NextFrame()
    assert.same({ "[icon1244×2]", "icon14752×1", "icon976×2", "icon588×1" }, Tiles())
    for _, tile in ipairs(addon.frames) do
      if rawget(tile, "style") and tile.parent ~= Button() then assert.is_false(tile:IsShown()) end
    end
  end)

  it("marks my group on the open Buffs page as I join a raid in group 1, and unmarks it as I leave", function()
    Join()
    _G.HealWall.SetRaidGroups({ [4] = true })
    local page = addon.OpenSettingsPage("Buffs")
    local one
    for _, frame in ipairs(addon.FramesOn(page, "Button")) do
      if frame.lit and frame.text == "1" then one = frame end
    end
    assert.is_false(one.lit:IsShown())

    addon.raidGroup = 1   -- the party's group, so my column stays as it is
    fire("GROUP_ROSTER_UPDATE")
    assert.same({ true, false }, { one.lit:IsShown(), one.mouseEnabled })

    addon.raidGroup = nil
    fire("GROUP_ROSTER_UPDATE")
    assert.same({ false, true }, { one.lit:IsShown(), one.mouseEnabled })
  end)

  describe("while auras are secret", function()
    it("hides everything in combat without touching the button, and shows it again after", function()
      Join({ { name = "Yolo", class = "WARRIOR" } })
      local drivers = addon.drivers[Button().parent]
      assert.equal("[combat] hide; show", drivers.visibility)   -- the game hides it, and
      assert.equal("[combat] click; spell", addon.drivers[Button()].type)   -- a key casts only Inner Fire

      addon.inCombat, addon.secretAuras = true, true
      fire("PLAYER_REGEN_DISABLED")
      NextFrame()
      assert.same({}, Icons(Bar(1)))
      assert.same({}, Icons(Bar(2)))
      AurasChanged(Bar(2))
      fire("SPELLS_CHANGED")
      fire("GROUP_ROSTER_UPDATE")
      Button().scripts.PreClick(Button(), "LeftButton", true)
      Wait(10)   -- an error here means a blocked action or a secret read
      assert.is_nil(next(addon.timers))

      Buff("player", FORTITUDE, SPIRIT, SHADOW, INNER_FIRE)
      addon.inCombat, addon.secretAuras = false, false
      fire("PLAYER_REGEN_ENABLED")
      NextFrame()
      assert.equal("Fortitude, on Yolo", (Shown()))
      assert.same({ "icon1244", "icon976" }, Icons(Bar(2)))
    end)

    it("hides the icons and leaves the button alone in combat even if auras could be read", function()
      Join()
      addon.inCombat = true
      fire("PLAYER_REGEN_DISABLED")
      NextFrame()
      assert.same({}, Icons(Bar(1)))
    end)

    it("hides and disarms the button out of combat too, until the game lifts the restriction", function()
      Join()
      addon.secretAuras = true
      fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 1)
      NextFrame()
      assert.is_nil(Shown())
      assert.is_nil(Button():GetAttribute("spell"))
      assert.same({}, Icons(Bar(1)))

      addon.secretAuras = false
      fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 0)
      NextFrame()
      assert.equal("Fortitude, on you", (Shown()))
    end)
  end)

  describe("cheaply", function()
    local PARTY = { { name = "Yolo", class = "WARRIOR" }, { name = "Mossy", class = "DRUID" } }

    it("never wakes in combat, and reads every bar again once combat ends", function()
      Join(PARTY)
      addon.inCombat, addon.secretAuras = true, true
      fire("PLAYER_REGEN_DISABLED")
      NextFrame()
      Buff("player", FORTITUDE, SPIRIT, SHADOW, INNER_FIRE)
      Buff("party1", FORTITUDE)
      AurasChanged(Bar(1))
      AurasChanged(Bar(2))
      Bar(3).scripts.OnEvent(Bar(3), "UNIT_IN_RANGE_UPDATE")
      assert.is_false(Updater():IsShown())

      addon.inCombat, addon.secretAuras = false, false
      fire("PLAYER_REGEN_ENABLED")
      NextFrame()
      assert.same({}, Icons(Bar(1)))
      assert.same({ "icon976" }, Icons(Bar(2)))
      assert.same({ "Fortitude, on Mossy", FORTITUDE, "party2" }, { Shown() })
    end)

    it("never wakes while auras are secret out of combat, and reads every bar once they aren't", function()
      Join(PARTY)
      addon.secretAuras = true
      fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 1)
      NextFrame()
      Buff("party1", FORTITUDE)
      AurasChanged(Bar(2))
      assert.is_false(Updater():IsShown())

      addon.secretAuras = false
      fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 0)
      NextFrame()
      assert.same({ "icon976" }, Icons(Bar(2)))
    end)

    it("writes no widget again when nothing it shows changed", function()
      Join(PARTY)
      Buff("party2", SPIRIT)
      AurasChanged(Bar(3))
      Refresh()
      assert.same({}, Writes(function()
        AurasChanged(Bar(2))
        Refresh()
        WaitForRefresh(0.5)   -- the range poll
      end))
      assert.same({ "icon1244", "icon976" }, Icons(Bar(3)))
      assert.same({ "[icon1244×3]", "icon14752×1", "icon976×3", "icon588×1" }, Tiles())
    end)

    it("allocates nothing to refresh a bar that changed nothing", function()
      Join(PARTY)
      Buff("party2", SPIRIT)
      assert.equal(0, Allocated(function()
        AurasChanged(Bar(3))
        Refresh()
      end))
      assert.same({ "icon1244", "icon976" }, Icons(Bar(3)))
    end)

    it("checks a buff due now a moment later, as an animation of no length may never finish", function()
      Join()
      Buff("player", SPIRIT, SHADOW, INNER_FIRE)
      addon.auras.player[FORTITUDE] = addon.now + 120   -- just enough left to count
      AurasChanged(Bar(1))
      Refresh()
      assert.same({}, Icons(Bar(1)))
      local timer = next(addon.timers)
      assert.equal(addon.now + 0.01, timer.due)
      WaitForRefresh(0.01)
      assert.same({ "icon1244" }, Icons(Bar(1)))
    end)

    it("allocates nothing to poll range twice a second while nothing changes", function()
      Join(PARTY)
      Buff("party2", SPIRIT)
      assert.equal(0, Allocated(function()
        WaitForRefresh(0.5)
        WaitForRefresh(0.5)
      end))
      assert.same({ "[icon1244×3]", "icon14752×1", "icon976×3", "icon588×1" }, Tiles())
    end)
  end)

  -- How many times a press casts, as the game's SecureActionButton_OnClick decides for each
  -- part of it the button registered for. Only a mouse click may come as a secure one.
  local function Casts(parts, isSecureMouse)
    local useOnKeyDown = not isSecureMouse and Button():GetAttribute("useOnKeyDown")
    local count = 0
    for _, part in ipairs(parts) do
      for _, registered in ipairs(Button().clicks) do
        if registered == part and (part == "AnyDown") == useOnKeyDown then count = count + 1 end
      end
    end
    return count
  end

  it("casts once for a key, a wheel notch, which has no release, and a mouse click", function()
    Join()
    assert.is_boolean(Button():GetAttribute("useOnKeyDown"))   -- so the game's setting isn't used
    assert.equal(1, Casts({ "AnyDown", "AnyUp" }))
    assert.equal(1, Casts({ "AnyDown" }))
    assert.equal(1, Casts({ "AnyDown", "AnyUp" }, true))
  end)

  it("names its key binding", function()
    Join()
    local bindings = assert(io.open("Bindings.xml")):read("*a")
    local command = bindings:match('name="(.-)"')
    assert.equal("CLICK HealWallNextBuff:LeftButton", command)
    assert.equal("Cast next missing buff", _G["BINDING_NAME_" .. command])
  end)

  it("sits above the consumables over the display, which keeps room for both on screen", function()
    Join()
    -- The tiles hang 2 under the button, and sit 2 over the consumables, 28 up
    assert.same({ "BOTTOMLEFT", _G.HealWallFrame, "TOPLEFT", 0, 49 }, Button().parent.anchor)
    assert.equal(130, Button().parent.width)
    assert.same({ 0, 70, 83, 0 }, _G.HealWallFrame.clampInsets)
  end)

  it("keeps the icons inside the lit edge, clear of the debuff icons and the bar's other spots", function()
    Join()
    for bar, box in pairs({ [Bar(1)] = { 18, 5, 13 }, [Bar(1, "Compact1")] = { 3, 3, 7 } }) do
      local x, y, size = unpack(box)
      local row = bar.missingIcons
      assert.same({ "BOTTOMLEFT", x, y }, row.anchor)
      assert.equal(size, row.height)
      local debuffsLeft = bar.parts.width - 2 - bar.AuraAreas.Debuffs.width
      assert.is_true(x + row.width <= debuffsLeft)
    end
    -- Under the player's name, 10 pixels tall from 4 down, on the shorter health bar of a
    -- class with mana, and drawn under the debuff's name, which they meet
    local bar = Bar(1)
    assert.equal(36, bar.Health.height)
    assert.is_true(5 + bar.missingIcons.height <= bar.Health.height - 14)
    local debuffName = bar.Auras.slots.debuffName.button
    assert.is_true(bar.missingIcons:GetFrameLevel() < debuffName:GetFrameLevel())
    assert.is_true(bar.missingIcons:GetFrameLevel() > bar.Auras.slots.loudBossOrRole.button:GetFrameLevel())
  end)

  describe("the Buffs page", function()
    -- The page's checkboxes that show, by the buff each is for: those out of combat, then
    -- those in combat too, which are made after them. OpenPage opens the page first.
    local function ShownChecks(page)
      local checkboxes, inCombat = {}, {}
      for _, check in ipairs(addon.FramesOn(page, "CheckButton")) do
        if check:IsShown() and check.parent:IsShown() then
          local name = check.label.text:match("|t (.*)")
          if checkboxes[name] then inCombat[name] = check else checkboxes[name] = check end
        end
      end
      return checkboxes, inCombat
    end

    local function OpenPage() return ShownChecks(addon.OpenSettingsPage("Buffs")) end

    local function Click(checkbox)
      checkbox:SetChecked(not checkbox:GetChecked())
      checkbox.scripts.OnClick(checkbox)
      NextFrame()
    end

    it("stops watching an unticked buff, and shows nothing with all unticked", function()
      Join()
      local checkboxes = OpenPage()
      assert.is_true(checkboxes["Power Word: Fortitude"]:GetChecked())
      Click(checkboxes["Power Word: Fortitude"])
      assert.equal("Spirit, on you", (Shown()))
      assert.same({ "icon14752", "icon976", "icon588" }, Icons(Bar(1)))

      for _, name in ipairs({ "Divine Spirit", "Shadow Protection", "Inner Fire" }) do Click(checkboxes[name]) end
      assert.is_nil(Shown())
      assert.same({}, Icons(Bar(1)))
      assert.is_false(OpenPage()["Inner Fire"]:GetChecked())

      Click(checkboxes["Inner Fire"])
      assert.equal("Inner Fire, on you", (Shown()))
      assert.same({ ["Power Word: Fortitude"] = true, ["Divine Spirit"] = true, ["Shadow Protection"] = true },
        _G.HealWallCharDB.ignoredBuffs)
    end)

    it("lists only known buffs, adding one as it's learned while the page is open", function()
      LogIn("PRIEST", { { "Power Word: Fortitude", "Rank 1", 1243 } })
      Seat(Bar(1), "player")
      NextFrame()
      assert.same({ "icon1243" }, Icons(Bar(1)))
      assert.is_nil(OpenPage()["Inner Fire"])
      -- The "In combat too" card, the page's fifth, and the note under the page
      local page = _G.HealWallSettings.pages.Buffs
      local cards = {}
      for _, frame in ipairs(addon.FramesOn(page, "Frame")) do
        if frame.chip then cards[#cards + 1] = frame end
      end
      local heading = cards[5]
      local note
      for _, frame in ipairs(addon.frames) do
        if (rawget(frame, "text") or ""):find("^Untick") then note = frame end
      end
      assert.is_false(heading:IsShown())
      assert.is_nil(note.text:find("In combat too"))

      addon.spells[#addon.spells + 1] = { "Inner Fire", "Rank 1", 588 }
      fire("SPELLS_CHANGED")
      NextFrame()
      assert.same({ "icon1243", "icon588" }, Icons(Bar(1)))
      local checkboxes, inCombat = ShownChecks(page)
      assert.is_not_nil(checkboxes["Inner Fire"])
      assert.is_not_nil(inCombat["Inner Fire"])
      assert.is_not_nil(note.text:find("In combat too"))
      assert.is_true(heading:IsShown())
    end)

    it("ticks Inner Fire in combat too by default, even in a save that unticked it out of combat", function()
      LogIn()
      _G.HealWallCharDB.ignoredBuffs = { ["Inner Fire"] = true }   -- saved before battle buffs
      local checkboxes, inCombat = OpenPage()
      assert.is_false(checkboxes["Inner Fire"]:GetChecked())
      assert.equal("Inner Fire", next(inCombat))
      assert.is_nil(next(inCombat, "Inner Fire"))   -- the only one
      assert.is_true(inCombat["Inner Fire"]:GetChecked())
      assert.equal("[combat] show; hide", addon.drivers[BattleButton().parent].visibility)
    end)

    it("turns the Inner Fire button off and on, saved for this character", function()
      Join()
      local _, inCombat = OpenPage()
      Click(inCombat["Inner Fire"])
      assert.same({ ["Inner Fire"] = true }, _G.HealWallCharDB.ignoredBattleBuffs)
      assert.equal("hide", addon.drivers[BattleButton().parent].visibility)
      assert.equal("[combat] nil; spell", addon.drivers[Button()].type)
      assert.is_nil(BattleButton():GetAttribute("spell"))
      assert.equal("Fortitude, on you", (Shown()))   -- out of combat nothing changes

      Click(inCombat["Inner Fire"])
      assert.same({}, _G.HealWallCharDB.ignoredBattleBuffs)
      assert.equal("[combat] show; hide", addon.drivers[BattleButton().parent].visibility)
      assert.equal("[combat] click; spell", addon.drivers[Button()].type)
    end)

    it("waits for combat to end to turn the Inner Fire button off", function()
      Join()
      local _, inCombat = OpenPage()
      addon.inCombat = true
      Click(inCombat["Inner Fire"])   -- an error here means a blocked action
      assert.equal("[combat] show; hide", addon.drivers[BattleButton().parent].visibility)
      addon.inCombat = false
      fire("PLAYER_REGEN_ENABLED")
      assert.equal("hide", addon.drivers[BattleButton().parent].visibility)
    end)
    it("chooses the button's size for all characters, Large until changed", function()
      Join()
      local page = addon.OpenSettingsPage("Buffs")
      local segments = {}
      for _, frame in ipairs(addon.FramesOn(page, "Button")) do segments[frame.text] = frame end
      local large, small = segments.Large, segments.Small
      assert.same({ true, false }, { large.fill:IsShown(), small.fill:IsShown() })
      local texts = {}
      for _, frame in ipairs(addon.frames) do texts[rawget(frame, "text") or ""] = true end
      for _, text in ipairs({ "BUTTON", "All characters", "Buff button size", "Small is an icon only" }) do
        assert.is_true(texts[text], text)
      end

      small.scripts.OnClick(small)
      assert.equal("small", _G.HealWallDB.buffButtonSize)
      assert.same({ false, true }, { large.fill:IsShown(), small.fill:IsShown() })
      assert.equal(26, Button().parent.width)
    end)
  end)

  describe("in combat", function()
    local function Holder() return BattleButton().parent end

    it("puts an Inner Fire button in the button's place, red and casting the highest rank on me", function()
      LogIn("PRIEST", { { "Inner Fire", "Rank 1", 588 }, { "Inner Fire", "Rank 2", 7128 } })
      assert.equal("[combat] show; hide", addon.drivers[Holder()].visibility)
      assert.equal(Button().parent, Holder().allPoints)
      local button = BattleButton()
      assert.same({ "spell", 7128, "player" },
        { button:GetAttribute("type"), button:GetAttribute("spell"), button:GetAttribute("unit") })
      assert.same({ "Inner Fire", "missing: click to cast", "icon588" },
        { button.Name.text, button.Detail.text, button.Icon.texture })
      assert.same({ 1, 0.23, 0.19 }, button.Border.color)
    end)

    it("covers the button with the time left while Inner Fire is up", function()
      Join()
      local container
      for _, frame in ipairs(addon.frames) do
        if rawget(frame, "slots") and frame.slots.battleBuff then container = frame end
      end
      local slot = container.slots.battleBuff
      assert.equal("HELPFUL|PLAYER", slot.filter)
      assert.is_true(slot.options.candidateFilters.includeSpellIDs[10952])
      assert.equal("player", container.unit)
      assert.equal(Holder(), container.parent)
      local cover = slot.button
      assert.equal(BattleButton(), cover.allPoints)
      assert.is_true(cover:GetFrameLevel() > BattleButton():GetFrameLevel())
      assert.equal("Inner Fire", cover.Name.text)
      assert.equal(cover.Detail, cover.durationText.text)
      assert.equal("up · 7:42", cover.durationText.options.textFormatter:FormatNumber(462.9))
      assert.equal("up · 0:05", cover.durationText.options.textFormatter:FormatNumber(5))
      assert.same({ 0.33, 0.33, 0.33 }, cover.Border.color)
      assert.is_true(container.enabled)
    end)

    it("lets the key click the Inner Fire button, which casts on that click's release", function()
      Join()
      assert.equal("[combat] click; spell", addon.drivers[Button()].type)
      assert.equal(BattleButton(), Button():GetAttribute("clickbutton"))
      -- The game's click type sends a release alone, which casts once
      assert.is_false(BattleButton():GetAttribute("useOnKeyDown"))
      assert.same({ "AnyUp" }, BattleButton().clicks)
      -- on me, even if the next-buff button last named someone who has since left
      assert.equal("[combat] player; nil", addon.drivers[Button()]["*unit1"])
    end)

    it("changes nothing as combat starts and ends", function()
      Join()
      addon.inCombat, addon.secretAuras = true, true
      fire("PLAYER_REGEN_DISABLED")
      fire("SPELLS_CHANGED")   -- an error here means a blocked action
      NextFrame()
      addon.inCombat, addon.secretAuras = false, false
      fire("PLAYER_REGEN_ENABLED")
      NextFrame()
      assert.equal(588, BattleButton():GetAttribute("spell"))
    end)

    it("stays off until Inner Fire is learned", function()
      LogIn("PRIEST", { { "Power Word: Fortitude", "Rank 1", 1243 } })
      assert.equal("hide", addon.drivers[Holder()].visibility)
      assert.equal("[combat] nil; spell", addon.drivers[Button()].type)

      addon.spells[#addon.spells + 1] = { "Inner Fire", "Rank 1", 588 }
      fire("SPELLS_CHANGED")
      assert.equal("[combat] show; hide", addon.drivers[Holder()].visibility)
      assert.equal(588, BattleButton():GetAttribute("spell"))
    end)
  end)

  describe("the button's size", function()
    local function Holder() return Button().parent end
    local function Cover()
      for _, frame in ipairs(addon.frames) do
        if rawget(frame, "slots") and frame.slots.battleBuff then return frame.slots.battleBuff.button end
      end
    end
    local function Hover()
      _G.GameTooltip.lines = nil
      Button().scripts.OnEnter(Button())
      return _G.GameTooltip.lines
    end

    it("comes Large, as wide as a bar with its text inside, as before", function()
      Join()
      assert.equal("large", _G.HealWallDB.buffButtonSize)
      assert.same({ 130, 34 }, { Holder().width, Holder().height })
      for _, face in ipairs({ Button(), BattleButton(), Cover() }) do
        assert.same({ 26, 26 }, { face.Icon.width, face.Icon.height })
        assert.same({ "LEFT", 4, 0 }, face.Icon.anchor)
        assert.same({ face.Icon, "TOPRIGHT", 5, -2 }, face.Name.points.TOPLEFT)
        assert.same({ face.Icon, "BOTTOMRIGHT", 5, 2 }, face.Detail.points.BOTTOMLEFT)
        assert.same({ -2, 0 }, face.Detail.points.RIGHT)
        assert.is_true(face.Name:IsShown())
      end
      assert.equal("Fortitude, on you", (Shown()))
      assert.is_nil(Hover())
      assert.is_true(BattleButton().Detail:IsShown())
      assert.is_false(BattleButton().Glow:IsShown())
      assert.equal("up · 7:42", Cover().durationText.options.textFormatter:FormatNumber(462.9))
      assert.same({ 0, 70, 83, 0 }, _G.HealWallFrame.clampInsets)
    end)

    it("shrinks Small to one icon named for its target, keeping its bottom and tiles in place", function()
      Join({ { name = "Yolo", class = "WARRIOR" } })
      Buff("player", FORTITUDE, SPIRIT, SHADOW, INNER_FIRE)
      AurasChanged(Bar(1))
      _G.HealWall.SetBuffButtonSize("small")
      NextFrame()
      assert.same({ 26, 26 }, { Holder().width, Holder().height })
      assert.same({ "BOTTOMLEFT", _G.HealWallFrame, "TOPLEFT", 0, 49 }, Holder().anchor)
      assert.same({ "TOPLEFT", Button(), "BOTTOMLEFT", 0, -2 }, Button().Tiles[1].anchor)
      assert.same({ 0, 70, 75, 0 }, _G.HealWallFrame.clampInsets)
      assert.same({ 2, -2 }, Button().Icon.points.TOPLEFT)
      assert.same({ -2, 2 }, Button().Icon.points.BOTTOMRIGHT)
      assert.same({ "LEFT", Button(), "RIGHT", 4, 0 }, Button().Detail.anchor)
      assert.is_false(Button().Name:IsShown())
      assert.equal("Yolo", Button().Detail.text)
      assert.same({ "Power Word: Fortitude" }, Hover())

      addon.outOfRange.party1 = true
      Wait(0.5)
      assert.equal("Yolo: too far", Button().Detail.text)

      _G.HealWall.SetBuffButtonSize("large")
      NextFrame()
      assert.same({ 130, 34 }, { Holder().width, Holder().height })
      assert.same({ "LEFT", 4, 0 }, Button().Icon.anchor)
      assert.is_true(Button().Name:IsShown())
      assert.equal("Fortitude, Yolo: too far", (Shown()))
      assert.same({ 0, 70, 83, 0 }, _G.HealWallFrame.clampInsets)
    end)

    it("makes the Inner Fire button and its cover Small too, glowing red or with the time left", function()
      Join()
      _G.HealWall.SetBuffButtonSize("small")
      local button, cover = BattleButton(), Cover()
      for _, face in ipairs({ button, cover }) do
        assert.same({ "LEFT", face, "RIGHT", 4, 0 }, face.Detail.anchor)
        assert.is_false(face.Name:IsShown())
      end
      assert.same({ 2, -2 }, cover.Icon.points.TOPLEFT)
      assert.same({ 0, 0 }, cover.Border.points.TOPLEFT)
      assert.is_false(button.Detail:IsShown())
      -- The glow fills the button's edge, inside its box, so the cover, the button's size,
      -- hides it while Inner Fire is up and the screen's clamp keeps it on screen
      assert.is_true(button.Glow:IsShown())
      assert.is_nil(rawget(button.Glow, "anchor"))   -- only SetAllPoints, to the button
      assert.same({ 3, -3 }, button.Border.points.TOPLEFT)
      assert.same({ 5, -5 }, button.Icon.points.TOPLEFT)
      assert.equal(button, cover.allPoints)
      assert.same({ 0, 70, 75, 0 }, _G.HealWallFrame.clampInsets)
      assert.equal(cover.Detail, cover.durationText.text)
      assert.equal("7:42", cover.durationText.options.textFormatter:FormatNumber(462.9))
      -- Clicks and the key work as before
      assert.equal("[combat] click; spell", addon.drivers[Button()].type)
      assert.same({ "spell", 588, "player" },
        { button:GetAttribute("type"), button:GetAttribute("spell"), button:GetAttribute("unit") })
    end)

    it("waits for combat to end to change size", function()
      Join()
      addon.inCombat, addon.secretAuras = true, true
      fire("PLAYER_REGEN_DISABLED")
      _G.HealWall.SetBuffButtonSize("small")   -- an error here means a blocked action
      NextFrame()
      assert.equal("small", _G.HealWallDB.buffButtonSize)
      assert.same({ 130, 34 }, { Holder().width, Holder().height })
      assert.is_true(BattleButton().Name:IsShown())

      addon.inCombat, addon.secretAuras = false, false
      fire("PLAYER_REGEN_ENABLED")
      NextFrame()
      assert.same({ 26, 26 }, { Holder().width, Holder().height })
      assert.equal("Fikus", Button().Detail.text)
      assert.same({ 0, 70, 75, 0 }, _G.HealWallFrame.clampInsets)
    end)

    it("lays out the cover once the game lets HealWall at it, after auras stop being secret", function()
      Join()
      addon.secretAuras = true
      fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 1)
      _G.HealWall.SetBuffButtonSize("small")   -- an error here means a denied cover
      NextFrame()
      assert.same({ 26, 26 }, { Holder().width, Holder().height })
      assert.same({ 0, 70, 75, 0 }, _G.HealWallFrame.clampInsets)
      assert.equal("up · 7:42", Cover().durationText.options.textFormatter:FormatNumber(462.9))

      addon.inCombat = true
      fire("PLAYER_REGEN_DISABLED")
      addon.secretAuras = false
      fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 0)   -- in combat: waits for it to end
      assert.equal("up · 7:42", Cover().durationText.options.textFormatter:FormatNumber(462.9))
      addon.inCombat = false
      fire("PLAYER_REGEN_ENABLED")
      assert.equal("7:42", Cover().durationText.options.textFormatter:FormatNumber(462.9))
      assert.is_false(Cover().Name:IsShown())
    end)

    it("starts Small when saved so", function()
      local _
      _, fire = addon.Load()
      addon.class, addon.spells = "PRIEST", PRIEST_SPELLS
      units = { player = { name = "Fikus", class = "PRIEST" } }
      StubUnits()
      _G.HealWallDB = { buffButtonSize = "small" }
      fire("ADDON_LOADED", addon.ADDON)
      fire("PLAYER_LOGIN")
      assert.same({ 26, 26 }, { Holder().width, Holder().height })
      assert.same({ 0, 70, 75, 0 }, _G.HealWallFrame.clampInsets)
    end)
  end)

  it("gives other classes no button, icons or page", function()
    _G.HealWallNextBuff, _G.HealWallBattleBuff = nil, nil
    LogIn("MAGE", {})
    Seat(Bar(1), "player")
    fire("SPELLS_CHANGED")
    NextFrame()
    assert.is_nil(_G.HealWallNextBuff)
    assert.is_nil(_G.HealWallBattleBuff)
    assert.is_nil(Bar(1).missingIcons)
    assert.is_nil(_G.HealWallSettings.pages.Buffs)
    assert.is_nil(_G.HealWallSettings.rail.Buffs)
  end)
end)
