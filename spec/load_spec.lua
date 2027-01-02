local addon = require("spec.helpers.addon")

describe("loading the addon", function()
  it("lists only files that exist", function()
    local files = addon.TocFiles()
    assert.is_true(#files > 0)
    for _, file in ipairs(files) do
      local handle = io.open(file)
      assert.is_truthy(handle, file .. " is in the TOC but missing")
      handle:close()
    end
  end)

  it("creates both saved tables on its own ADDON_LOADED", function()
    local _, fire = addon.Load()
    fire("ADDON_LOADED", "SomeOtherAddon")
    assert.is_nil(_G.HealWallDB)

    fire("ADDON_LOADED", addon.ADDON)
    assert.same(
      {
        version = 1, locked = false, scale = 1, x = 40, y = 600, clickTooltip = true, minimapAngle = 225,
        raidSide = "right", buffButtonSize = "large", clickTooltipPlace = "beside",
        smallRaidLayout = "mine", bigRaidLayout = "mine",   -- my group big in every raid
        curableDebuffLook = "edge",
      },
      _G.HealWallDB)
    assert.same({ version = 1, prayerWhen = "three" }, _G.HealWallCharDB)   -- Prayers from 3 who need one
  end)

  it("keeps values already saved from an earlier session", function()
    local _, fire = addon.Load()
    -- Through _G, since busted gives each spec file its own globals
    _G.HealWallDB = { version = 2, locked = true }
    _G.HealWallCharDB = { bindings = { "Flash Heal" } }

    fire("ADDON_LOADED", addon.ADDON)
    assert.same(
      {
        version = 2, locked = true, scale = 1, x = 40, y = 600, clickTooltip = true, minimapAngle = 225,
        -- saved before these choices existed, so the raid groups stay on the right, the
        -- buff button stays large, the click tooltip stays beside the frame and my group
        -- alone stays big in a raid, and curable debuffs light the edge
        raidSide = "right", buffButtonSize = "large", clickTooltipPlace = "beside",
        smallRaidLayout = "mine", bigRaidLayout = "mine", curableDebuffLook = "edge",
      },
      _G.HealWallDB)
    assert.same({ version = 1, prayerWhen = "three", bindings = { "Flash Heal" } }, _G.HealWallCharDB)
  end)
end)

describe("logging in", function()
  local fire

  -- A first login: builds the display and the settings window, Clicks page included. With a raid
  -- group, I log in to a raid in that group.
  local function LogIn(class, raidGroup)
    local _
    _, fire = addon.Load()
    addon.class = class or addon.class
    addon.raidGroup = raidGroup
    addon.spells = {
      { "Flash Heal", "Rank 1", 2061 }, { "Flash Heal", "Rank 2", 9472 }, { "Renew", "Rank 1", 139 },
      { "Cure Disease", "", 528 }, { "Dispel Magic", "Rank 1", 527 },
    }
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")
  end

  local function FirstBar()
    return _G.HealWallMyGroup:GetAttribute("child1")
  end

  local function Click(button) button.scripts.OnClick(button) end

  local function ClickReset()
    for _, frame in ipairs(addon.frames) do
      local text = rawget(frame, "text")
      if text and text:find("^Reset ") then Click(frame) end
    end
  end

  -- Opens the Clicks page, clicks the reset button and answers Yes
  local function ResetToStarterSet()
    addon.OpenSettingsPage("Clicks")
    ClickReset()
    Click(addon.Question().yes)
  end

  local COLUMNS = { "MyGroup", "Compact1", "Compact2", "Compact3", "Compact4", "Compact5", "Compact6", "Compact7" }
  -- The other groups' columns in the big raid layout
  local BIG_COLUMNS = { "Big1", "Big2", "Big3", "Big4", "Big5", "Big6", "Big7" }
  -- My group's and the other groups' columns in the small raid layout
  local SMALL_COLUMNS = { "MyGroupSmall", "Small1", "Small2", "Small3", "Small4", "Small5", "Small6", "Small7" }

  local function SortedKeys(map)
    local keys = {}
    for key in pairs(map) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
  end

  it("builds and enables every bar's aura container", function()
    LogIn()
    for _, column in ipairs(COLUMNS) do
      for index = 1, 5 do
        assert.is_true(_G["HealWall" .. column]:GetAttribute("child" .. index).Auras.enabled)
      end
    end
    local auras = FirstBar().Auras
    assert.equal("HARMFUL|RAID", auras.groups.curableDebuffs.filter)
    assert.same({
      "curableEdge", "debuffName", "loudBossOrRole", "loudCrowdControl", "loudPriority", "prayerOfMending", "renew",
      "uncurableCrowdControl", "uncurableCrowdControlName", "uncurablePriority", "weakenedSoul", "wholeBar",
    }, SortedKeys(auras.slots))
  end)

  local function FirstPetBar()
    return _G.HealWallMyGroupPets:GetAttribute("child1")
  end

  it("builds every pet bar under its group, with Prayer of Mending and one debuff icon", function()
    LogIn()
    for _, column in ipairs(COLUMNS) do
      local pets = _G["HealWall" .. column .. "Pets"]
      assert.equal("SecureGroupPetHeaderTemplate", pets.template)
      assert.same({ "TOPLEFT", _G["HealWall" .. column], "BOTTOMLEFT", 0, -2 }, pets.anchor)
      assert.equal(1, pets:GetAttribute("startingIndex"))
      for index = 1, 5 do
        local bar = pets:GetAttribute("child" .. index)
        assert.is_true(bar.isPet)
        assert.is_true(bar.Auras.enabled)
      end
    end
    local auras = FirstPetBar().Auras
    assert.equal("HARMFUL|RAID", auras.groups.curableDebuffs.filter)
    assert.equal(1, auras.groups.curableDebuffs.options.maxFrameCount)
    assert.same({ "prayerOfMending" }, SortedKeys(auras.slots))
    local formatter = auras.slots.prayerOfMending.button.applicationCountOptions.formatter
    assert.equal("1", formatter:FormatNumber(1))
  end)

  local function GroupFilters()
    local filters = {}
    for _, column in ipairs(COLUMNS) do
      local players, pets = _G["HealWall" .. column], _G["HealWall" .. column .. "Pets"]
      assert.equal(players:GetAttribute("groupFilter"), pets:GetAttribute("groupFilter"))
      filters[#filters + 1] = players:GetAttribute("groupFilter")
    end
    return filters
  end

  -- The font string showing text, and the bar it sits above
  local function Label(text)
    for _, frame in ipairs(addon.frames) do
      if rawget(frame, "text") == text then return frame, frame.anchor[2] end
    end
  end

  it("shows my party, or me alone, in my group's column at the bigger size", function()
    LogIn()
    assert.same({ "1", "2", "3", "4", "5", "6", "7", "8" }, GroupFilters())
    local mine = _G.HealWallMyGroup
    assert.is_true(mine:GetAttribute("showParty") and mine:GetAttribute("showSolo"))
    assert.equal("self:SetWidth(130) self:SetHeight(40)", mine:GetAttribute("initialConfigFunction"))
    for index = 1, 7 do
      local compact = _G["HealWallCompact" .. index]
      assert.is_false(compact:GetAttribute("showParty") or compact:GetAttribute("showSolo"))
    end
    assert.is_nil(Label("Group 1 (you)"))
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 0, 0 }, mine.anchor)   -- no room for a label
  end)

  it("finds my raid group from the roster, big on the left, the other groups compact", function()
    LogIn(nil, 3)
    assert.same({ "3", "1", "2", "4", "5", "6", "7", "8" }, GroupFilters())
    local _, above = Label("Group 3 (you)")
    assert.equal(_G.HealWallMyGroup:GetAttribute("child1"), above)
    _, above = Label("G4")
    assert.equal(_G.HealWallCompact3:GetAttribute("child1"), above)

    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 0, -14 }, _G.HealWallMyGroup.anchor)
    -- Each compact column starts 8 pixels past my 130-wide column, then 66 wide and 3 apart
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 138, -12 }, _G.HealWallCompact1.anchor)
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 207, -12 }, _G.HealWallCompact2.anchor)
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 276, -12 }, _G.HealWallCompact3.anchor)
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 345, -12 }, _G.HealWallCompact4.anchor)
    -- The second row under the first, in the same places
    assert.equal(_G.HealWallCompact1, _G.HealWallCompact5.anchor[2])
    assert.equal(_G.HealWallCompact3, _G.HealWallCompact7.anchor[2])
  end)

  it("follows me to another group, after combat when moved in combat, creating no frames", function()
    LogIn(nil, 3)
    local built = #addon.frames

    addon.inCombat = true
    addon.raidGroup = 6
    fire("GROUP_ROSTER_UPDATE")
    assert.same({ "3", "1", "2", "4", "5", "6", "7", "8" }, GroupFilters())

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.same({ "6", "1", "2", "3", "4", "5", "7", "8" }, GroupFilters())
    assert.is_not_nil(Label("Group 6 (you)"))
    assert.is_not_nil(Label("G3"))
    assert.equal(built, #addon.frames)

    addon.raidGroup = 2   -- out of combat, at once
    fire("GROUP_ROSTER_UPDATE")
    assert.same({ "2", "1", "3", "4", "5", "6", "7", "8" }, GroupFilters())

    addon.inCombat = true
    addon.raidGroup = nil   -- the raid becomes a party
    fire("GROUP_ROSTER_UPDATE")
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 0, -14 }, _G.HealWallMyGroup.anchor)
    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.same({ "1", "2", "3", "4", "5", "6", "7", "8" }, GroupFilters())
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 0, 0 }, _G.HealWallMyGroup.anchor)
    assert.is_nil(Label("Group 2 (you)"))
  end)

  it("keeps the layout while the game keeps my raid index secret", function()
    LogIn(nil, 3)
    local secret = {}
    addon.raidIndex = secret
    _G.issecretvalue = function(value) return value == secret end
    addon.raidGroup = 6
    fire("GROUP_ROSTER_UPDATE")
    assert.same({ "3", "1", "2", "4", "5", "6", "7", "8" }, GroupFilters())
  end)

  it("keeps the layout while the roster has no group for me", function()
    LogIn(nil, 3)
    _G.GetRaidRosterInfo = function() return nil end
    fire("GROUP_ROSTER_UPDATE")
    assert.same({ "3", "1", "2", "4", "5", "6", "7", "8" }, GroupFilters())
    assert.is_not_nil(Label("Group 3 (you)"))
  end)

  -- A compact player's bar's debuff marks
  local COMPACT_MARKS = {
    "compactCurableEdge", "compactLoudBossOrRole", "compactLoudCrowdControl", "compactLoudPriority",
    "compactUncurableCrowdControl", "compactUncurablePriority",
  }
  local PRIEST_SQUARES = { "prayerOfMendingMark", "renewMark", "shieldMark", "weakenedSoulMark" }
  local function CompactSpots(squares)
    local spots = { unpack(COMPACT_MARKS) }
    for _, square in ipairs(squares) do spots[#spots + 1] = square end
    spots[#spots + 1] = "wholeBar"   -- sorted last
    return spots
  end

  it("builds compact bars with one small debuff and a priest's squares, no cure label", function()
    LogIn()
    local bar = _G.HealWallCompact1:GetAttribute("child1")
    local auras = bar.Auras
    assert.same(CompactSpots(PRIEST_SQUARES), SortedKeys(auras.slots))
    assert.equal("HELPFUL|PLAYER", auras.slots.renewMark.filter)
    assert.equal("HELPFUL", auras.slots.prayerOfMendingMark.filter)
    assert.equal("HELPFUL", auras.slots.shieldMark.filter)
    assert.equal("HARMFUL|PLAYER", auras.slots.weakenedSoulMark.filter)
    local debuffs = auras.groups.curableDebuffs
    assert.equal(1, debuffs.options.maxFrameCount)
    assert.equal(8, debuffs.options.layout.elementWidth)
    assert.is_nil(rawget(debuffs.button, "dispelTextOptions"))
    assert.same({ 6, 6 }, { bar.Aggro.width, bar.Aggro.height })
    assert.same({ 0.2, 0.75, 0.45, 0.5 }, bar.MyHeals.color)

    local pet = _G.HealWallCompact1Pets:GetAttribute("child1")
    assert.same({ "prayerOfMendingMark" }, SortedKeys(pet.Auras.slots))
    assert.equal(8, pet.Auras.groups.curableDebuffs.options.layout.elementWidth)
  end)

  local function CompactBar()
    return _G.HealWallCompact1:GetAttribute("child1")
  end

  -- Every aura button a bar's container built
  local function AuraButtons(bar)
    local buttons = { bar.Auras.groups.curableDebuffs.button }
    for _, slot in pairs(bar.Auras.slots) do buttons[#buttons + 1] = slot.button end
    return buttons
  end

  local function Rgb(color)
    local function Byte(value) return math.floor(value * 255 + 0.5) end
    local r, g, b = color:GetRGBA()
    return { Byte(r), Byte(g), Byte(b) }
  end

  it("has the game paint every dispel type texture in HealWall's bright colors", function()
    LogIn()
    local painted = 0
    for _, bar in ipairs({ FirstBar(), FirstPetBar(), CompactBar() }) do
      for _, button in ipairs(AuraButtons(bar)) do
        for _, texture in ipairs(rawget(button, "textures") or {}) do
          local options = rawget(texture, "dispelTypeOptions")
          if options then
            painted = painted + 1
            local colors = options.customDispelColorMap
            assert.same({ 0x2e, 0x8b, 0xff }, Rgb(colors.Magic))
            assert.same({ 0xff, 0xa3, 0x1a }, Rgb(colors.Disease))
            assert.same({ 0xb0, 0x4c, 0xff }, Rgb(colors.Curse))
            assert.same({ 0x3d, 0xdc, 0x3d }, Rgb(colors.Poison))
          end
        end
      end
    end
    -- Icon borders on all three; on the big and compact bars, the four sides of the curable
    -- edge and the three Loud ones, and the Whole-bar fill
    assert.equal(3 + 2 * (4 * 4 + 1), painted)
  end)

  -- An edge's colored band and black keyline, its overlay textures: each side's thickness,
  -- and how far in the keyline starts
  local function Edge(button)
    local edge = { band = {}, keyline = {}, keylineInset = {} }
    for _, line in ipairs(button.textures) do
      local thickness = rawget(line, "height") or line.width
      if line.layer == "OVERLAY" and rawget(line, "dispelTypeOptions") then
        edge.band[#edge.band + 1] = thickness
      elseif line.layer == "OVERLAY" then
        assert.same({ 0, 0, 0 }, line.color)
        edge.keyline[#edge.keyline + 1] = thickness
        local _, offset = next(line.points)
        assert.equal(math.abs(offset[1]), math.abs(offset[2]))
        edge.keylineInset[#edge.keylineInset + 1] = math.abs(offset[1])
      end
    end
    return edge
  end

  local function Sides(value) return { value, value, value, value } end

  it("lights a bar's edge in the newest curable debuff's color, with a black keyline inside", function()
    LogIn()
    for bar, band in pairs({ [FirstBar()] = 3, [CompactBar()] = 2 }) do
      local slot = bar.Auras.slots[bar.parts.isCompact and "compactCurableEdge" or "curableEdge"]
      assert.equal("HARMFUL|RAID", slot.filter)
      assert.equal(_G.AuraContainerSortDirection.Reverse, slot.options.sortDirection)
      assert.same({ band = Sides(band), keyline = Sides(1), keylineInset = Sides(band) }, Edge(slot.button))
      assert.is_false(slot.button.clicksEnabled)
    end
  end)

  it("runs every edge round the health bar, leaving the mana strip below it showing", function()
    LogIn()
    for _, bar in ipairs({ FirstBar(), CompactBar() }) do
      for _, key in ipairs({ "curableEdge", "compactCurableEdge", "loudCrowdControl", "loudBossOrRole" }) do
        local slot = bar.Auras.slots[key]
        if slot then assert.equal(bar.Health, slot.button.allPoints, key) end
      end
      assert.same({ "TOPRIGHT", bar.Health, "BOTTOMRIGHT" }, bar.Mana.anchor)
    end
  end)

  it("keeps a compact bar's name and status inside its lit edge", function()
    LogIn()
    local bar = CompactBar()
    assert.same({ 3, -3 }, bar.Name.points.TOPLEFT)
    assert.same({ 3, 3 }, bar.Status.points.BOTTOMLEFT)
  end)

  it("puts a priest's Shield square before Renew and Weakened Soul before the debuff, labels short of them", function()
    LogIn()
    local bar = CompactBar()
    local areas, slots = bar.AuraAreas, bar.Auras.slots
    assert.same({ 6, 6 }, { areas.Shield.width, areas.Shield.height })
    assert.same({ areas.Renew, "LEFT", -1, 0 }, areas.Shield.points.RIGHT)
    assert.same({ 6, 6 }, { areas.WeakenedSoul.width, areas.WeakenedSoul.height })
    assert.same({ areas.Debuffs, "BOTTOMLEFT", -1, 0 }, areas.WeakenedSoul.points.BOTTOMRIGHT)
    assert.equal(areas.Shield, slots.shieldMark.button.allPoints)
    assert.equal(areas.WeakenedSoul, slots.weakenedSoulMark.button.allPoints)
    assert.same({ 0.9, 0.94, 1 }, slots.shieldMark.button.textures[2].color)
    assert.same({ areas.WeakenedSoul, "LEFT", -1, 0 }, bar.Status.points.RIGHT)
    -- The name stops 1 pixel before the Shield square: 66 less the 3-pixel edge, 2 + 7 + 1 +
    -- 6 + 1 + 6 of squares and the gap
    assert.equal(39, bar.nameRoom)
  end)

  it("leaves a non-priest's compact bar without the squares, its name 7 pixels longer", function()
    LogIn("MAGE")
    local bar = CompactBar()
    assert.is_nil(bar.AuraAreas.Shield)
    assert.is_nil(bar.AuraAreas.WeakenedSoul)
    assert.same(CompactSpots({}), SortedKeys(bar.Auras.slots))
    assert.equal(46, bar.nameRoom)
    assert.same({ bar.AuraAreas.Debuffs, "LEFT", -1, 0 }, bar.Status.points.RIGHT)
  end)

  it("starts a big bar's name 4 pixels down, inside its lit edge, with the lines under it moved down too", function()
    LogIn()
    local bar = FirstBar()
    local mending = bar.AuraAreas.PrayerOfMending
    assert.same({ 0, -2 }, mending.points.TOP)   -- the Mending icon's top, 2 pixels down
    assert.same({ mending, "TOPRIGHT", 2, -2 }, bar.Name.points.TOPLEFT)
    assert.same({ mending, "TOPRIGHT", 2, -12 }, bar.AuraAreas.DebuffName.points.TOPLEFT)
    assert.same({ mending, "BOTTOMRIGHT", 2, -6 }, bar.Status.points.BOTTOMLEFT)
  end)

  it("makes a Loud debuff's edge thicker, with the keyline too", function()
    LogIn()
    for _, key in ipairs({ "loudCrowdControl", "loudBossOrRole" }) do
      local button = FirstBar().Auras.slots[key].button
      assert.same({ band = Sides(4), keyline = Sides(1), keylineInset = Sides(4) }, Edge(button))
      assert.is_false(button.clicksEnabled)
    end
  end)

  it("draws the edges over the health and heals, under the aggro corner and the aura icons", function()
    LogIn()
    for _, bar in ipairs({ FirstBar(), CompactBar() }) do
      local slots = bar.Auras.slots
      local curableEdge = (slots.curableEdge or slots.compactCurableEdge).button
      local layers = { bar.Health, slots.wholeBar.button, bar.MyHeals, curableEdge, bar.Aggro,
        bar.Auras.groups.curableDebuffs.button }
      if not bar.parts.isCompact then table.insert(layers, 5, slots.loudCrowdControl.button) end
      for index = 2, #layers do
        assert.is_true(layers[index - 1]:GetFrameLevel() < layers[index]:GetFrameLevel(), "layer " .. index)
      end
    end
  end)

  -- A living, connected member in range, with 1000 maximum health
  local function StubMember()
    _G.UnitName = function() return "Tankname" end
    _G.UnitExists = function() return true end
    _G.RAID_CLASS_COLORS = {}
    _G.UnitIsUnit = function() return false end
    _G.issecretvalue = function() return false end
    for _, name in ipairs({ "UnitHealth", "UnitPower", "UnitPowerMax", "UnitIsDead", "UnitIsGhost", "UnitInRange" }) do
      _G[name] = function() return false end
    end
    _G.UnitHealthMax = function() return 1000 end
    _G.UnitIsConnected = function() return true end
  end

  describe("debuff marks", function()
    local GREY, MAGENTA = { 0x9a, 0xa0, 0xa6 }, { 0x8a, 0x1f, 0x5c }

    local function Bytes(color)
      local bytes = {}
      for index = 1, 3 do bytes[index] = math.floor(color[index] * 255 + 0.5) end
      return bytes
    end

    -- A plain-colored edge's band: each side's thickness, all in one color
    local function PlainEdge(frame, color)
      local band = {}
      for index = 1, 4 do
        local line = frame.textures[index]
        assert.same(color, Bytes(line.color))
        band[index] = rawget(line, "height") or line.width
      end
      assert.same({ 0, 0, 0 }, frame.textures[5].color)   -- its keyline
      return band
    end

    local function Level(frame) return frame:GetFrameLevel() end

    it("greys crowd control and priority debuffs I can't cure, as wide as the curable edge", function()
      LogIn()
      for bar, band in pairs({ [FirstBar()] = 3, [CompactBar()] = 2 }) do
        local prefix = bar.parts.isCompact and "compactU" or "u"
        local crowdControl, priority = bar.Auras.slots[prefix .. "ncurableCrowdControl"],
          bar.Auras.slots[prefix .. "ncurablePriority"]
        assert.equal("HARMFUL|CROWD_CONTROL|!RAID", crowdControl.filter)
        assert.equal("HARMFUL|!RAID|!CROWD_CONTROL", priority.filter)
        assert.is_true(priority.options.candidateFilters.isPriorityAura)
        for _, slot in ipairs({ crowdControl, priority }) do
          assert.same(Sides(band), PlainEdge(slot.button, GREY))
          assert.equal(bar.Health, slot.button.allPoints)
          assert.is_false(slot.button.clicksEnabled)
        end
      end
    end)

    it("shows a grey crowd control debuff's icon in a grey border on big bars, after the curable ones", function()
      LogIn()
      local bar = FirstBar()
      local groups = bar.Auras.groups
      local group = groups.uncurableCrowdControlIcon
      assert.equal(_G.HealWall.AURA_RULES.uncurableCrowdControl.filter, group.filter)
      assert.equal(1, group.options.maxFrameCount)
      assert.same({ elementWidth = 14, elementHeight = 14, groupSpacing = 2 }, group.options.layout)
      local textures = group.button.textures
      assert.same(GREY, Bytes(textures[1].color))
      assert.same({ 2, -2 }, textures[2].points.TOPLEFT)
      assert.is_table(group.button.durationText)
      -- A grey priority debuff is its edge alone, and the curable icons keep all their places
      assert.is_nil(groups.uncurablePriorityIcon)
      assert.equal(_G.HealWall.MAX_DEBUFFS, groups.curableDebuffs.options.maxFrameCount)
      -- The debuff row area holds 4 icons and the grey name ends where it starts, while the
      -- status text keeps the 3 curable icons' room
      assert.equal(46, bar.AuraAreas.Debuffs.width)
      local icon, spacing = _G.HealWall.DEBUFF_ICON, _G.HealWall.DEBUFF_SPACING
      local row = (_G.HealWall.MAX_DEBUFFS + 1) * icon + _G.HealWall.MAX_DEBUFFS * spacing
      assert.same({ row, icon }, { bar.AuraAreas.DebuffRow.width, bar.AuraAreas.DebuffRow.height })
      local count = 0
      for _ in pairs(groups) do count = count + 1 end
      assert.equal(2, count)
      -- Compact bars keep their one debuff icon: the grey mark is the edge alone
      assert.is_nil(CompactBar().Auras.groups.uncurableCrowdControlIcon)
      assert.equal(8, #CompactBar().Auras.slots.compactUncurableCrowdControl.button.textures)
    end)

    it("names a grey crowd control debuff on a big bar's status line, over a Whole-bar color, and no other", function()
      LogIn()
      local bar = FirstBar()
      local area = bar.AuraAreas.UncurableName
      assert.same(bar.Status.points.BOTTOMLEFT, area.points.BOTTOMLEFT)
      assert.same({ bar.AuraAreas.DebuffRow, "LEFT", -2, 0 }, area.points.RIGHT)
      local curable = bar.Auras.slots.curableEdge.button
      local slot = bar.Auras.slots.uncurableCrowdControlName
      assert.equal(_G.HealWall.AURA_RULES.uncurableCrowdControl.filter, slot.filter)
      assert.equal(area, slot.button.allPoints)
      assert.is_true(Level(curable) < Level(slot.button))
      assert.is_true(Level(slot.button) < Level(bar.Auras.groups.curableDebuffs.button))
      assert.is_nil(bar.Auras.slots.uncurablePriorityName)
    end)

    it("ranks the marks: curable Loud, then curable, then mind control, then grey", function()
      LogIn()
      for _, bar in ipairs({ FirstBar(), CompactBar() }) do
        local slots, compact = bar.Auras.slots, bar.parts.isCompact and "compact" or ""
        local function Slot(key)
          return slots[compact == "" and key:sub(1, 1):lower() .. key:sub(2) or compact .. key].button
        end
        local grey, charm, curable, loud = Slot("UncurableCrowdControl"), bar.Charm, Slot("CurableEdge"),
          Slot("LoudCrowdControl")
        assert.is_true(Level(bar.Health) < Level(grey))
        assert.is_true(Level(grey) < Level(charm))
        assert.is_true(Level(charm) < Level(bar.MyHeals))
        assert.is_true(Level(bar.MyHeals) < Level(curable))
        assert.is_true(Level(curable) < Level(loud))
        assert.is_true(Level(loud) < Level(bar.Aggro))
        for _, key in ipairs({ "LoudBossOrRole", "LoudPriority" }) do assert.equal(Level(loud), Level(Slot(key))) end
        assert.equal(Level(grey), Level(Slot("UncurablePriority")))
        -- Each covers the one under it: an edge at least as wide
        local greyBand, charmBand = PlainEdge(grey, GREY)[1], PlainEdge(charm, MAGENTA)[1]
        local curableBand, loudBand = Edge(curable).band[1], Edge(loud).band[1]
        assert.is_true(greyBand <= charmBand and charmBand <= curableBand and curableBand < loudBand)
      end
    end)

    it("makes the Loud spots Loud on compact bars too: 3 pixels, with the big bars' one pulse", function()
      LogIn()
      local big, compact = FirstBar().Auras.slots, CompactBar().Auras.slots
      for _, key in ipairs({ "LoudCrowdControl", "LoudBossOrRole", "LoudPriority" }) do
        local slot = compact["compact" .. key]
        local bigSlot = big[key:sub(1, 1):lower() .. key:sub(2)]
        assert.equal(bigSlot.filter, slot.filter)
        assert.same(bigSlot.options.candidateFilters, slot.options.candidateFilters)
        assert.same({ band = Sides(3), keyline = Sides(1), keylineInset = Sides(3) }, Edge(slot.button))
        local pulses, bigPulses = slot.button.shownAnimations, bigSlot.button.shownAnimations
        assert.equal(1, #pulses)
        assert.same({ 0.25, 0.25 }, { pulses[1].animations[1].duration, pulses[1].animations[2].duration })
        assert.equal(#bigPulses[1].animations, #pulses[1].animations)
      end
      assert.is_nil(rawget(compact.compactCurableEdge.button, "shownAnimations"))   -- Quiet doesn't pulse
      assert.equal(1, CompactBar().Auras.groups.curableDebuffs.options.maxFrameCount)
    end)

    describe("shown as the whole bar", function()
      local function Look(bar)
        local slots = bar.Auras.slots
        local edge = slots[bar.parts.isCompact and "compactCurableEdge" or "curableEdge"].button
        local fill = slots.wholeBar.button.textures[1]
        local look = { edge = edge.textures[1].alpha, keyline = edge.textures[5].alpha, fill = fill.alpha }
        return look, fill, slots.wholeBar.button
      end

      local function Choose(text)
        for _, button in ipairs(addon.FramesOn(addon.OpenSettingsPage("Frame"), "Button")) do
          if rawget(button, "text") == text then return button.scripts.OnClick(button) end
        end
        error("no " .. text .. " button")
      end

      it("lights the edge until Whole bar is chosen, then colors the health fill instead", function()
        LogIn()
        for _, bar in ipairs({ FirstBar(), CompactBar() }) do
          local look, fill = Look(bar)
          assert.same({ edge = 1, keyline = 1, fill = 0 }, look)
          assert.equal(bar.Health:GetStatusBarTexture(), fill.allPoints)
          assert.is_table(fill.dispelTypeOptions.customDispelColorMap)
        end

        Choose("Whole bar")
        assert.equal("bar", _G.HealWallDB.curableDebuffLook)
        for _, bar in ipairs({ FirstBar(), CompactBar() }) do
          local look, fill, wholeBar = Look(bar)
          assert.same({ edge = 0, keyline = 0, fill = 1 }, look)
          -- The fill is the only thing drawn, and it follows the health fill alone: no cover
          -- hides a grey or mind-control edge, or the heals on the way next to the health
          assert.equal(1, #wholeBar.textures)
          assert.equal(bar.Health:GetStatusBarTexture(), fill.allPoints)
          -- The grey and mind-control edges frame it, and the heals, at 96% as at any other
          -- health, are drawn over those edges, which reach in from the bar's end
          local greyKey = bar.parts.isCompact and "compactUncurableCrowdControl" or "uncurableCrowdControl"
          local grey = bar.Auras.slots[greyKey]
          assert.is_true(Level(bar.Health) < Level(wholeBar))
          assert.is_true(Level(wholeBar) < Level(grey.button))
          assert.is_true(Level(wholeBar) < Level(bar.Charm))
          assert.is_true(Level(bar.Charm) < Level(bar.MyHeals))
          assert.is_true(Level(grey.button) < Level(bar.MyHeals))
          assert.is_true(Level(bar.OthersHeals) == Level(bar.MyHeals))
          -- The labels, Loud edges, aggro corner and other marks stay over the color
          assert.is_true(Level(wholeBar) < Level(bar.Labels))
          assert.is_true(Level(wholeBar) < Level(bar.Aggro))
          assert.is_true(Level(wholeBar) < Level(bar.Auras))
        end

        Choose("Edge")
        assert.same({ edge = 1, keyline = 1, fill = 0 }, (Look(FirstBar())))
      end)

      it("waits for combat to end to change the look", function()
        LogIn()
        addon.inCombat = true
        Choose("Whole bar")
        assert.equal("bar", _G.HealWallDB.curableDebuffLook)
        assert.equal(0, (Look(FirstBar())).fill)
        addon.inCombat = false
        fire("PLAYER_REGEN_ENABLED")
        assert.equal(1, (Look(FirstBar())).fill)
      end)

      it("builds bars in the saved look", function()
        local _
        _, fire = addon.Load()
        fire("ADDON_LOADED", addon.ADDON)
        _G.HealWallDB.curableDebuffLook = "bar"
        fire("PLAYER_LOGIN")
        assert.same({ edge = 0, keyline = 0, fill = 1 }, (Look(FirstBar())))
        assert.same({ edge = 0, keyline = 0, fill = 1 }, (Look(CompactBar())))
      end)
    end)

    describe("mind control", function()
      before_each(function()
        LogIn()
        StubMember()
      end)

      it("draws a magenta edge and an MC tag where the status goes, the tag over a Whole-bar color", function()
        for bar, band in pairs({ [FirstBar()] = 3, [CompactBar()] = 2 }) do
          local charm, tagFrame = bar.Charm, bar.CharmTag
          assert.same(Sides(band), PlainEdge(charm, MAGENTA))
          assert.same({ 0, 0 }, { charm.alpha, tagFrame.alpha })
          assert.equal(bar.Health, charm.allPoints)
          local curable = bar.Auras.slots[bar.parts.isCompact and "compactCurableEdge" or "curableEdge"].button
          assert.is_true(Level(charm) < Level(curable) and Level(curable) < Level(tagFrame))
          local tag
          for _, frame in ipairs(addon.frames) do
            local points = rawget(frame, "points")
            if rawget(frame, "text") == "MC" and points.BOTTOMLEFT[1] == bar.Status then tag = frame end
          end
          assert.same({ bar.Status, "BOTTOMLEFT", 2, 1 }, tag.points.BOTTOMLEFT)
          assert.same(MAGENTA, Bytes(tagFrame.textures[1].color))
        end
      end)

      it("hands the game's charm answer straight to SetAlphaFromBoolean, even a secret one", function()
        local bar = FirstBar()
        local secret = {}
        addon.charmed.party1 = secret
        bar.scripts.OnAttributeChanged(bar, "unit", "party1")
        assert.equal(secret, bar.Charm.alphaFromBoolean[1])
        assert.same({ 1, 0 }, { bar.Charm.alphaFromBoolean[2], bar.Charm.alphaFromBoolean[3] })
        assert.same(bar.Charm.alphaFromBoolean, bar.CharmTag.alphaFromBoolean)
        assert.equal(0, bar.Charm.alpha)   -- never set by HealWall from the answer

        addon.charmed.party1 = nil
        bar.scripts.OnEvent(bar, "UNIT_FLAGS", "party1")
        assert.same({ false, 1, 0 }, bar.Charm.alphaFromBoolean)
        assert.same({ false, 1, 0 }, bar.CharmTag.alphaFromBoolean)
      end)

      it("follows UNIT_FLAGS, UNIT_FACTION and the roster on players' bars, with no charm on pets", function()
        local bar, pet = CompactBar(), FirstPetBar()
        bar.scripts.OnAttributeChanged(bar, "unit", "raid7")
        pet.scripts.OnAttributeChanged(pet, "unit", "partypet1")
        assert.same({ "raid7" }, bar.unitEvents.UNIT_FLAGS)
        assert.same({ "raid7" }, bar.unitEvents.UNIT_FACTION)
        assert.is_nil(pet.unitEvents.UNIT_FACTION)

        for _, event in ipairs({ "UNIT_FLAGS", "UNIT_FACTION" }) do
          addon.charmed.raid7 = true
          bar.scripts.OnEvent(bar, event, "raid7")
          assert.is_true(bar.Charm.alphaFromBoolean[1], event)
          addon.charmed.raid7 = nil
          bar.scripts.OnEvent(bar, event, "raid7")
          assert.is_false(bar.Charm.alphaFromBoolean[1], event)
        end

        addon.charmed.raid7 = true
        fire("GROUP_ROSTER_UPDATE")
        assert.is_true(bar.Charm.alphaFromBoolean[1])
        pet.scripts.OnEvent(pet, "UNIT_FLAGS", "partypet1")
        assert.is_nil(rawget(pet, "Charm"))
      end)
    end)
  end)

  it("borders debuff icons 2 pixels on big bars and 1 on compact ones", function()
    LogIn()
    for bar, border in pairs({ [FirstBar()] = 2, [CompactBar()] = 1 }) do
      local icon = bar.Auras.groups.curableDebuffs.button.textures[2]
      assert.same({ border, -border }, icon.points.TOPLEFT)
      assert.same({ -border, border }, icon.points.BOTTOMRIGHT)
    end
  end)

  it("names a pet with its owner, in the owner's muted class color softened", function()
    LogIn()
    local units = {
      party2 = { name = "Huntard", class = "HUNTER" },
      partypet2 = { name = "Wolfie", class = "WARRIOR" },
    }
    _G.UnitName = function(unit) return units[unit] and units[unit].name end
    _G.UnitExists = function(unit) return units[unit] ~= nil end
    _G.UnitClass = function(unit) return "", units[unit] and units[unit].class end
    _G.RAID_CLASS_COLORS = { HUNTER = { r = 0.8, g = 0.5, b = 0.2 } }
    _G.UnitIsUnit = function() return false end
    _G.issecretvalue = function() return false end
    for _, name in ipairs({ "UnitHealth", "UnitHealthMax", "UnitIsDead", "UnitIsGhost", "UnitInRange" }) do
      _G[name] = function() return false end
    end
    _G.UnitIsConnected = function() return true end

    local bar = FirstPetBar()
    bar.scripts.OnAttributeChanged(bar, "unit", "partypet2")
    assert.equal("Wolfie", bar.Name.text)
    assert.equal("(Huntard)", bar.Owner.text)
    assert.near(0.5483333333, bar.healthColor.r, 1e-9)
    assert.near(0.2883333333, bar.healthColor.b, 1e-9)
    assert.is_false(bar.showsMana)

    -- The owner leaves while the headers are hidden, so the bar keeps the stale token
    units.party2 = nil
    _G.HealWall.RefreshBar(bar)
    assert.equal("", bar.Owner.text)
  end)

  it("draws solid health and mana bars", function()
    LogIn()
    for _, bar in ipairs({ FirstBar(), FirstPetBar() }) do
      assert.equal("Interface\\Buttons\\WHITE8x8", bar.Health.texture)
      assert.equal("Interface\\Buttons\\WHITE8x8", bar.Mana.texture)
    end
  end)

  it("draws my incoming heals, then other healers', past the health, under the labels", function()
    LogIn()
    local calculator = addon.healPrediction
    assert.equal(_G.Enum.UnitIncomingHealClampMode.MissingHealth, calculator.settings.clampMode)
    assert.equal(1.05, calculator.settings.overflow)

    for _, bar in ipairs({ FirstBar(), FirstPetBar() }) do
      assert.same({ "BOTTOMLEFT", bar.Health:GetStatusBarTexture(), "BOTTOMRIGHT" }, bar.MyHeals.anchor)
      assert.same({ "BOTTOMLEFT", bar.MyHeals:GetStatusBarTexture(), "BOTTOMRIGHT" }, bar.OthersHeals.anchor)
      assert.same({ 0.2, 0.75, 0.45, 0.5 }, bar.MyHeals.color)
      assert.same({ 0.15, 0.55, 0.35, 0.4 }, bar.OthersHeals.color)
      -- Over the health bar, and under the labels
      for _, heals in ipairs({ bar.MyHeals, bar.OthersHeals }) do
        assert.is_true(bar.Health:GetFrameLevel() < heals:GetFrameLevel())
        assert.is_true(heals:GetFrameLevel() < bar.Labels:GetFrameLevel())
      end
    end

    StubMember()
    local bar = FirstBar()
    addon.incomingHeals.party1 = { 300, 120 }
    bar.scripts.OnAttributeChanged(bar, "unit", "party1")
    assert.is_true(bar.events.UNIT_HEAL_PREDICTION)
    assert.same({ 0, 1000 }, bar.MyHeals.range)
    assert.equal(300, bar.MyHeals.value)
    assert.same({ 0, 1000 }, bar.OthersHeals.range)
    assert.equal(120, bar.OthersHeals.value)

    addon.incomingHeals.party1 = { 0, 450 }
    bar.scripts.OnEvent(bar, "UNIT_HEAL_PREDICTION", "party1")
    assert.equal(0, bar.MyHeals.value)
    assert.equal(450, bar.OthersHeals.value)

    addon.incomingHeals.party1 = { 0, 50 }   -- the heal landed, so less now fits
    bar.scripts.OnEvent(bar, "UNIT_HEALTH", "party1")
    assert.equal(50, bar.OthersHeals.value)
  end)

  -- How much of the aggro corner the game fills, from the status bar's range and value
  local function CornerFill(bar)
    local min, max = bar.Aggro.range[1], bar.Aggro.range[2]
    return math.max(0, math.min(1, (bar.Aggro.value - min) / (max - min)))
  end

  it("fills the aggro corner only while a monster is attacking, on player and pet bars", function()
    LogIn()
    StubMember()
    for unit, bar in pairs({ party1 = FirstBar(), partypet1 = FirstPetBar() }) do
      bar.scripts.OnAttributeChanged(bar, "unit", unit)
      assert.is_true(bar.events.UNIT_THREAT_SITUATION_UPDATE)
      assert.equal(0, CornerFill(bar))

      for status, fill in pairs({ [0] = 0, [1] = 0, [2] = 1, [3] = 1 }) do
        addon.threat[unit] = status
        bar.scripts.OnEvent(bar, "UNIT_THREAT_SITUATION_UPDATE", unit)
        assert.equal(fill, CornerFill(bar), unit .. " at status " .. status)
      end

      addon.threat[unit] = nil
      bar.scripts.OnEvent(bar, "UNIT_THREAT_SITUATION_UPDATE", unit)
      assert.equal(0, CornerFill(bar))
    end
  end)

  it("shows the new unit's aggro when a bar changes hands", function()
    LogIn()
    StubMember()
    local bar = FirstBar()
    addon.threat.party1 = 3
    bar.scripts.OnAttributeChanged(bar, "unit", "party1")
    assert.equal(1, CornerFill(bar))

    bar.scripts.OnAttributeChanged(bar, "unit", "party2")
    assert.equal(0, CornerFill(bar))
  end)

  it("hands a secret threat status to the aggro corner untouched", function()
    LogIn()
    StubMember()
    local secret = {}   -- comparing or doing arithmetic on it is an error, as in the game
    _G.issecretvalue = function(value) return value == secret end
    addon.threat.party1 = secret

    local bar = FirstBar()
    bar.scripts.OnAttributeChanged(bar, "unit", "party1")
    assert.equal(secret, bar.Aggro.value)
  end)

  describe("the role letter", function()
    -- The stand-in measures 5 pixels a character: "Yolo" is 20, a letter 5
    local BIG_ROOM, COMPACT_ROOM = 92, 39

    local function Seat(bar, unit)
      bar.scripts.OnAttributeChanged(bar, "unit", unit)
      return bar.Role.text, bar.Name.width
    end

    before_each(function()
      LogIn()
      StubMember()
      _G.UnitName = function() return "Yolo" end
    end)

    it("shows a dim T after a tank's name and an H after a healer's, big and compact", function()
      addon.roles.party1, addon.roles.party2 = "TANK", "HEALER"
      for _, bar in ipairs({ FirstBar(), CompactBar() }) do
        assert.same({ "T", 20 }, { Seat(bar, "party1") })
        assert.same({ "BOTTOMLEFT", bar.Name, "BOTTOMRIGHT", bar.parts.isCompact and 2 or 4, 0 }, bar.Role.anchor)
        assert.same({ 1, 1, 1, 0.55 }, bar.Role.textColor)
        assert.same({ "H", 20 }, { Seat(bar, "party2") })
      end
    end)

    it("shows nothing for DPS or no role, leaving the name all its room", function()
      addon.roles.party1, addon.roles.party2 = "DAMAGER", "NONE"
      for bar, room in pairs({ [FirstBar()] = BIG_ROOM, [CompactBar()] = COMPACT_ROOM }) do
        assert.same({ nil, room }, { Seat(bar, "party1") })
        assert.same({ nil, room }, { Seat(bar, "party2") })
      end
    end)

    it("puts no letter on a pet's bar", function()
      addon.roles.partypet1 = "TANK"
      local pet = FirstPetBar()
      pet.scripts.OnAttributeChanged(pet, "unit", "partypet1")
      assert.is_nil(rawget(pet, "Role"))
      assert.is_nil(pet.role)
    end)

    it("cuts a long name short of the letter, which stays whole", function()
      _G.UnitName = function() return string.rep("W", 30) end
      addon.roles.party1 = "TANK"
      assert.same({ "T", BIG_ROOM - 9 }, { Seat(FirstBar(), "party1") })
      assert.same({ "T", COMPACT_ROOM - 7 }, { Seat(CompactBar(), "party1") })
    end)

    it("shows nothing for a secret role, and leaves a secret name unmeasured", function()
      local secret = {}
      _G.issecretvalue = function(value) return value == secret end
      addon.roles.party1 = secret
      local bar = FirstBar()
      assert.same({ nil, BIG_ROOM }, { Seat(bar, "party1") })
      assert.is_nil(bar.role)

      _G.UnitName = function() return secret end
      bar.Name.GetUnboundedStringWidth = function() error("measured a secret name") end
      addon.roles.party2 = "HEALER"
      assert.same({ "H", BIG_ROOM - 9 }, { Seat(bar, "party2") })
    end)

    it("moves the letter after a tank's new name", function()
      addon.roles.party1 = "TANK"
      local bar = FirstBar()
      Seat(bar, "party1")
      _G.UnitName = function() return "Yolotank" end
      bar.scripts.OnEvent(bar, "UNIT_NAME_UPDATE", "party1")
      assert.same({ "T", 40 }, { bar.Role.text, bar.Name.width })
    end)

    it("counts the raid leader's Main Tank as a tank", function()
      LogIn(nil, 1)
      StubMember()
      addon.roles.raid5 = "DAMAGER"
      addon.raidRoles[5] = "MAINTANK"
      assert.same({ "T", 40 }, { Seat(FirstBar(), "raid5") })
      assert.equal("TANK", FirstBar().role)
    end)

    it("follows role changes on every bar, once for the display", function()
      local bar, compact = FirstBar(), CompactBar()
      Seat(bar, "party1")
      Seat(compact, "party2")
      assert.is_nil(bar.events.PLAYER_ROLES_ASSIGNED)
      addon.roles.party1, addon.roles.party2 = "HEALER", "TANK"
      fire("PLAYER_ROLES_ASSIGNED")
      assert.same({ "H", "T" }, { bar.Role.text, compact.Role.text })

      addon.roles.party1 = nil   -- as a new member taking the slot
      fire("GROUP_ROSTER_UPDATE")
      assert.is_nil(bar.Role.text)
    end)
  end)

  describe("on each combat event", function()
    local bar, vitals, calls

    -- Counts each call to these methods on a bar's widgets, from here on
    local function CountCalls()
      calls = {}
      local widgets = { Health = bar.Health, MyHeals = bar.MyHeals, OthersHeals = bar.OthersHeals,
        Mana = bar.Mana, Status = bar.Status, Name = bar.Name, Charm = bar.Charm }
      for widgetName, widget in pairs(widgets) do
        local methods = { "SetMinMaxValues", "SetValue", "SetStatusBarColor", "SetText", "SetAlphaFromBoolean" }
        for _, method in ipairs(methods) do
          local original = widget[method]
          widget[method] = function(...)
            local key = widgetName .. ":" .. method
            calls[key] = (calls[key] or 0) + 1
            return original(...)
          end
        end
      end
      local buffsChanged = _G.HealWall.BuffsChanged
      _G.HealWall.BuffsChanged = function(...)
        calls.BuffsChanged = (calls.BuffsChanged or 0) + 1
        return buffsChanged(...)
      end
    end

    local function Fire(event) bar.scripts.OnEvent(bar, event, "party1") end

    before_each(function()
      LogIn()
      StubMember()
      vitals = { connected = true, dead = false, ghost = false }
      _G.UnitIsConnected = function() return vitals.connected end
      _G.UnitIsDead = function() return vitals.dead end
      _G.UnitIsGhost = function() return vitals.ghost end
      _G.UnitHealth = function() return 600 end
      _G.UnitPower = function() return 300 end
      _G.UnitPowerMax = function() return 900 end
      bar = FirstBar()
      bar.scripts.OnAttributeChanged(bar, "unit", "party1")
      CountCalls()
    end)

    it("sets only the health and heal values on a health change", function()
      addon.incomingHeals.party1 = { 100, 50 }
      Fire("UNIT_HEALTH")
      assert.same({ ["Health:SetValue"] = 1, ["MyHeals:SetValue"] = 1, ["OthersHeals:SetValue"] = 1 }, calls)
      assert.equal(600, bar.Health.value)
      assert.equal(100, bar.MyHeals.value)
    end)

    it("sets the health and heal ranges on a maximum health change", function()
      _G.UnitHealthMax = function() return 1500 end
      Fire("UNIT_MAXHEALTH")
      for _, widget in ipairs({ "Health", "MyHeals", "OthersHeals" }) do
        assert.equal(1, calls[widget .. ":SetMinMaxValues"])
        assert.equal(1, calls[widget .. ":SetValue"])
        assert.same({ 0, 1500 }, bar[widget].range)
      end
      assert.is_nil(calls["Health:SetStatusBarColor"])
      assert.is_nil(calls["Status:SetText"])
    end)

    it("sets only the mana value on a power change, and its range too on a maximum change", function()
      Fire("UNIT_POWER_UPDATE")
      assert.same({ ["Mana:SetValue"] = 1 }, calls)

      calls = {}
      _G.UnitPowerMax = function() return 1200 end
      Fire("UNIT_MAXPOWER")
      assert.same({ ["Mana:SetMinMaxValues"] = 1, ["Mana:SetValue"] = 1 }, calls)
      assert.same({ 0, 1200 }, bar.Mana.range)
    end)

    for _, case in ipairs({
      { what = "dying", event = "UNIT_HEALTH", vital = "dead", value = true, label = "Dead" },
      { what = "releasing", event = "UNIT_HEALTH", vital = "ghost", value = true, label = "Ghost" },
      { what = "going offline", event = "UNIT_CONNECTION", vital = "connected", value = false, label = "Offline" },
    }) do
      it("repaints grey with a label on " .. case.what .. ", and in color when it ends", function()
        vitals[case.vital] = case.value
        Fire(case.event)
        assert.same({ 0.5, 0.5, 0.5 }, bar.Health.color)
        assert.same({ 0.5, 0.5, 0.5 }, bar.Mana.color)
        assert.equal(case.label, bar.Status.text)
        assert.equal(1, calls.BuffsChanged)

        vitals[case.vital] = not case.value
        Fire(case.event)
        assert.same({ 0.184, 0.384, 0.722 }, bar.Mana.color)
        assert.equal("", bar.Status.text)
        assert.equal(2, calls.BuffsChanged)
      end)
    end

    it("checks only the status on a connection change that changes nothing, and the charm too on flags", function()
      Fire("UNIT_CONNECTION")
      assert.same({}, calls)
      Fire("UNIT_FLAGS")
      assert.same({ ["Charm:SetAlphaFromBoolean"] = 1 }, calls)
    end)

    it("reads a replacement pet's name, health and status on a name update, not its auras", function()
      local pet = FirstPetBar()
      vitals.dead = true
      pet.scripts.OnAttributeChanged(pet, "unit", "partypet1")
      assert.equal("Dead", pet.Status.text)

      local updateAllAuras = spy.on(pet.Auras, "UpdateAllAuras")
      _G.UnitName = function() return "New pet" end
      _G.UnitHealth = function() return 800 end
      _G.UnitHealthMax = function() return 2000 end
      vitals.dead = false
      pet.scripts.OnEvent(pet, "UNIT_NAME_UPDATE", "partypet1")
      assert.equal("New pet", pet.Name.text)
      assert.equal(800, pet.Health.value)
      assert.same({ 0, 2000 }, pet.Health.range)
      assert.same({ 0, 2000 }, pet.MyHeals.range)
      assert.equal("", pet.Status.text)
      assert.is_nil(pet.status)
      assert.spy(updateAllAuras).was_not_called()
    end)

    it("registers power events only while the bar's unit shows mana", function()
      assert.is_true(bar.events.UNIT_POWER_UPDATE)
      assert.is_true(bar.events.UNIT_MAXPOWER)

      addon.class = "WARRIOR"   -- someone without mana takes the slot
      bar.scripts.OnAttributeChanged(bar, "unit", "party2")
      assert.is_nil(bar.events.UNIT_POWER_UPDATE)
      assert.is_nil(bar.events.UNIT_MAXPOWER)
      assert.is_true(bar.events.UNIT_HEALTH)

      addon.class = "PRIEST"
      bar.scripts.OnAttributeChanged(bar, "unit", "party3")
      assert.is_true(bar.events.UNIT_POWER_UPDATE)
      assert.is_true(bar.events.UNIT_MAXPOWER)
    end)

    it("registers no power events on a pet's bar", function()
      local pet = FirstPetBar()
      pet.scripts.OnAttributeChanged(pet, "unit", "partypet1")
      assert.is_true(pet.events.UNIT_HEALTH)
      assert.is_nil(pet.events.UNIT_POWER_UPDATE)
      assert.is_nil(pet.events.UNIT_MAXPOWER)
    end)
  end)

  it("binds the same clicks and cure labels onto pet bars, following a spec change", function()
    LogIn()
    local bar = FirstPetBar()
    local icon = bar.Auras.groups.curableDebuffs.button
    assert.equal(9472, bar:GetAttribute("spell1"))
    assert.equal("target", bar:GetAttribute("ctrl-type1"))
    assert.equal("togglemenu", bar:GetAttribute("ctrl-type2"))
    assert.same({ Disease = "5", Magic = "S5" }, icon.dispelTextOptions.customDispelTextMap)

    _G.HealWall.SeparateClicks()
    addon.specGroup = 2
    fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Renew" })
    _G.HealWall.SetBinding("shift-5", nil)
    _G.HealWall.SetBinding("alt-4", { action = "spell", spell = "Dispel Magic" })
    assert.equal(139, bar:GetAttribute("spell1"))
    assert.equal("A4", icon.dispelTextOptions.customDispelTextMap.Magic)
  end)

  it("shows Prayer of Mending's charges down to the last one", function()
    LogIn()
    local formatter = FirstBar().Auras.slots.prayerOfMending.button.applicationCountOptions.formatter
    assert.equal("5", formatter:FormatNumber(5))
    assert.equal("1", formatter:FormatNumber(1))
    assert.equal("", formatter:FormatNumber(0))
  end)

  it("gives other classes no Priest auras", function()
    LogIn("MAGE")
    assert.same({
      "curableEdge", "debuffName", "loudBossOrRole", "loudCrowdControl", "loudPriority", "uncurableCrowdControl",
      "uncurableCrowdControlName", "uncurablePriority", "wholeBar",
    }, SortedKeys(FirstBar().Auras.slots))
  end)

  it("labels debuff icons with each cure's click, changing after combat like the bindings", function()
    LogIn()
    local icon = FirstBar().Auras.groups.curableDebuffs.button
    assert.same({ Disease = "5", Magic = "S5" }, icon.dispelTextOptions.customDispelTextMap)

    addon.inCombat = true
    _G.HealWall.SetBinding("shift-5", nil)
    _G.HealWall.SetBinding("alt-4", { action = "spell", spell = "Dispel Magic" })
    assert.equal("S5", icon.dispelTextOptions.customDispelTextMap.Magic)

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.equal("A4", icon.dispelTextOptions.customDispelTextMap.Magic)
  end)

  it("binds the starter set onto every bar", function()
    LogIn()
    assert.equal("spell", FirstBar():GetAttribute("type1"))
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
    assert.equal(2061, FirstBar():GetAttribute("shift-spell1"))
    assert.equal(139, FirstBar():GetAttribute("spell4"))
    assert.equal("target", _G.HealWallCompact7:GetAttribute("child5"):GetAttribute("ctrl-type1"))
    assert.equal(9472, _G.HealWallCompact7Pets:GetAttribute("child5"):GetAttribute("spell1"))
    assert.equal("togglemenu", FirstBar():GetAttribute("ctrl-type2"))
    assert.is_nil(FirstBar():GetAttribute("alt-type3"))
  end)

  it("keeps a cure the game doesn't call helpful, and leaves out offensive spells", function()
    local _
    _, fire = addon.Load()
    addon.spells = { { "Renew", "Rank 1", 139 }, { "Dispel Magic", "Rank 1", 527 }, { "Smite", "Rank 1", 585 } }
    _G.C_Spell.IsSpellHelpful = function(spellID) return spellID == 139 end
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")

    local book = _G.HealWall.Spellbook()
    assert.same({ "Renew", "Dispel Magic" }, book.names)
    assert.same({ action = "spell", spell = "Dispel Magic" }, _G.HealWall.ActiveBindings()["shift-5"])
    assert.equal(527, FirstBar():GetAttribute("shift-spell5"))

    _G.HealWall.SetBinding("shift-5", nil)
    assert.same({ "Dispel Magic" }, _G.HealWall.UncoveredCures(book, _G.HealWall.ActiveBindings()))
  end)

  it("moves Latest rank up when a new rank is trained", function()
    LogIn()
    addon.spells[#addon.spells + 1] = { "Flash Heal", "Rank 3", 9473 }
    fire("SPELLS_CHANGED")
    assert.equal(9473, FirstBar():GetAttribute("spell1"))
  end)

  it("rereads rank text that loads after login", function()
    LogIn()
    addon.spells[1][2], addon.spells[2][2] = "", ""
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Flash Heal", rank = 2 })
    fire("SPELLS_CHANGED")
    assert.same({}, _G.HealWall.ChoosableRanks(_G.HealWall.Spellbook(), "Flash Heal"))

    addon.spells[1][2], addon.spells[2][2] = "Rank 1", "Rank 2"
    fire("SPELL_TEXT_UPDATE")
    assert.same({ 2, 1 }, _G.HealWall.ChoosableRanks(_G.HealWall.Spellbook(), "Flash Heal"))
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
  end)

  it("applies a change made in combat when combat ends, and says so once", function()
    LogIn()
    addon.inCombat = true
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Renew" })
    _G.HealWall.SetBinding("4", nil)
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
    assert.same({ "HealWall: binding changes apply when combat ends." }, addon.printed)

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.equal(139, FirstBar():GetAttribute("spell1"))
    assert.is_nil(FirstBar():GetAttribute("type4"))
  end)

  it("resets to the starter set once confirmed, applying it after combat", function()
    LogIn()
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Renew" })
    _G.HealWall.SetBinding("alt-3", { action = "target" })

    addon.inCombat = true
    ResetToStarterSet()
    assert.same(_G.HealWall.StarterBindings(_G.HealWall.Spellbook()), _G.HealWall.ActiveBindings())
    assert.equal(139, FirstBar():GetAttribute("spell1"))

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
    assert.is_nil(FirstBar():GetAttribute("alt-type3"))
  end)

  it("leaves the bindings alone when reset before the spellbook has been read", function()
    LogIn()
    _G.HealWallCharDB.bindings = { ["alt-3"] = { action = "target" } }
    addon.spells = {}
    fire("SPELLS_CHANGED")

    ResetToStarterSet()
    assert.same({ ["alt-3"] = { action = "target" } }, _G.HealWall.ActiveBindings())
  end)

  it("shares bindings saved before specs, whichever spec is active at login", function()
    local _
    _, fire = addon.Load()
    addon.spells = { { "Renew", "Rank 1", 139 } }
    addon.specGroup = 2
    _G.HealWallCharDB = { bindings = { ["alt-3"] = { action = "spell", spell = "Renew" } } }
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")

    assert.same({
      version = 1, prayerWhen = "three", clicksPerSpec = false,
      bindings = { ["alt-3"] = { action = "spell", spell = "Renew" } },
    }, _G.HealWallCharDB)
    assert.equal(139, FirstBar():GetAttribute("alt-spell3"))
    assert.is_nil(FirstBar():GetAttribute("type1"))
  end)

  local function SwitchSpec(group)
    addon.specGroup = group
    fire("ACTIVE_TALENT_GROUP_CHANGED", group, 3 - group)
  end

  -- Separate clicks, on the other spec with its own: Dispel Magic on Alt + Button 4
  local function SwitchToOtherSpec()
    _G.HealWall.SeparateClicks()
    SwitchSpec(2)
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Renew" })
    _G.HealWall.SetBinding("shift-5", nil)
    _G.HealWall.SetBinding("alt-4", { action = "spell", spell = "Dispel Magic" })
  end

  it("switches to each spec's own clicks and cure labels when the spec changes", function()
    LogIn()
    local icon = FirstBar().Auras.groups.curableDebuffs.button
    SwitchToOtherSpec()
    assert.equal(139, FirstBar():GetAttribute("spell1"))
    assert.equal("A4", icon.dispelTextOptions.customDispelTextMap.Magic)

    addon.specGroup = 1
    fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
    assert.is_nil(FirstBar():GetAttribute("alt-type4"))
    assert.equal("S5", icon.dispelTextOptions.customDispelTextMap.Magic)

    addon.specGroup = 2
    fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
    assert.equal(139, FirstBar():GetAttribute("spell1"))
    assert.equal("A4", icon.dispelTextOptions.customDispelTextMap.Magic)
  end)

  it("changes spec while no settings page was built", function()
    local _
    _, fire = addon.Load()
    fire("ADDON_LOADED", addon.ADDON)
    _G.UISpecialFrames = nil   -- stops the login before the settings window is built
    pcall(fire, "PLAYER_LOGIN")
    _G.HealWallSettings:Hide()
    assert.has_no.errors(function() SwitchSpec(2) end)
  end)

  it("keeps shared clicks, and changes to them, through a spec change", function()
    LogIn()
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Renew" })
    SwitchSpec(2)
    assert.equal(139, FirstBar():GetAttribute("spell1"))

    _G.HealWall.SetBinding("1", { action = "target" })
    SwitchSpec(1)
    assert.equal("target", FirstBar():GetAttribute("type1"))
  end)

  it("lists the actions in the spell picker, then a Spells header over the spells and their icons", function()
    LogIn()
    local spellPicker = addon.DropdownsOn(addon.OpenSettingsPage("Clicks"))[1]
    assert.equal("Flash Heal", spellPicker.label.text)   -- Left's starter spell
    assert.equal("icon9472", spellPicker.icon.texture)

    Click(spellPicker)
    assert.same({
      { "None", false, true }, { "Target", false, true }, { "Focus", false, true }, { "Menu", false, true },
      { "", false, false }, { "SPELLS", false, false },
      { "Flash Heal", true, true }, { "Renew", false, true },
      { "Cure Disease", false, true }, { "Dispel Magic", false, true },
    }, addon.ListShowing())
    local icons = {}
    for index = 7, 10 do icons[#icons + 1] = _G.HealWallDropdownList.items[index].icon.texture end
    assert.same({ "icon9472", "icon139", "icon528", "icon527" }, icons)
  end)

  it("saves the rank picked, offering Latest then the spell's ranks, and hides it for an action", function()
    LogIn()
    local pickers = addon.DropdownsOn(addon.OpenSettingsPage("Clicks"))
    local spellPicker, rankPicker = pickers[1], pickers[2]
    assert.equal("Latest", rankPicker.label.text)

    Click(rankPicker)
    assert.same({
      { "Latest", true, true }, { "", false, false }, { "Rank 2", false, true }, { "Rank 1", false, true },
    }, addon.ListShowing())
    Click(_G.HealWallDropdownList.items[4])
    assert.same({ action = "spell", spell = "Flash Heal", rank = 1 }, _G.HealWall.ActiveBindings()["1"])
    assert.equal(2061, FirstBar():GetAttribute("spell1"))
    assert.equal("Rank 1", rankPicker.label.text)

    Click(spellPicker)
    Click(_G.HealWallDropdownList.items[2])
    assert.same({ action = "target" }, _G.HealWall.ActiveBindings()["1"])
    assert.equal("Target", spellPicker.label.text)
    assert.is_false(rankPicker:IsShown())
  end)

  it("still names a saved spell and rank the spellbook doesn't list", function()
    LogIn()
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Flash Heal", rank = 2 })
    table.remove(addon.spells, 2)
    table.remove(addon.spells, 1)
    fire("SPELLS_CHANGED")
    local pickers = addon.DropdownsOn(addon.OpenSettingsPage("Clicks"))
    assert.same({ "Flash Heal", "Rank 2" }, { pickers[1].label.text, pickers[2].label.text })
  end)

  it("offers Focus after Target, setting the hovered player as focus with that click", function()
    LogIn()
    local spellPicker = addon.DropdownsOn(addon.OpenSettingsPage("Clicks"))[1]
    Click(spellPicker)
    Click(_G.HealWallDropdownList.items[3])
    assert.same({ action = "focus" }, _G.HealWall.ActiveBindings()["1"])
    assert.equal("focus", FirstBar():GetAttribute("type1"))
    assert.is_nil(FirstBar():GetAttribute("spell1"))
    assert.equal("target", FirstBar():GetAttribute("ctrl-type1"))
    assert.equal("togglemenu", FirstBar():GetAttribute("ctrl-type2"))
  end)

  it("does nothing on a shared click whose spell the active spec doesn't know", function()
    LogIn()
    local renew = table.remove(addon.spells, 3)
    SwitchSpec(2)
    assert.is_nil(FirstBar():GetAttribute("type4"))

    table.insert(addon.spells, renew)
    SwitchSpec(1)
    assert.equal(139, FirstBar():GetAttribute("spell4"))
  end)

  it("resets only the active spec", function()
    LogIn()
    _G.HealWall.SetBinding("alt-3", { action = "target" })
    SwitchToOtherSpec()

    ResetToStarterSet()
    assert.same(_G.HealWall.StarterBindings(_G.HealWall.Spellbook()), _G.HealWallCharDB.bindingsBySpec[2])
    assert.equal(9472, FirstBar():GetAttribute("spell1"))
    assert.equal("target", _G.HealWallCharDB.bindingsBySpec[1]["alt-3"].action)
  end)

  describe("the settings window", function()
    local HOLY, DISCIPLINE = { 20, 31, 0 }, { 31, 20, 0 }
    local perSpec, markers

    local function Window() return _G.HealWallSettings end

    -- Logs in as a Holy Priest with Discipline as the other spec, and opens the Clicks page
    local function OpenPanel()
      LogIn()
      addon.points = { HOLY, DISCIPLINE }
      local page = addon.OpenSettingsPage("Clicks")
      perSpec = addon.FramesOn(page, "CheckButton")[1]
      -- The spec marks, a switch on the Specs card
      markers = {}
      for _, button in ipairs(addon.FramesOn(page, "Button")) do
        if button.parent.parent == perSpec.parent then markers[#markers + 1] = button end
      end
    end

    -- The page's buttons by their text, such as a switch's choices
    local function ButtonsOn(page)
      local buttons = {}
      for _, button in ipairs(addon.FramesOn(page, "Button")) do buttons[rawget(button, "text") or ""] = button end
      return buttons
    end

    local function Shows(text)
      for _, frame in ipairs(addon.frames) do
        if rawget(frame, "text") == text then return true end
      end
      return false
    end

    it("opens on the Frame page, closes with Escape, and changes page from the list", function()
      LogIn()
      assert.is_false(Window():IsShown())
      assert.same({ "HealWallSettings" }, _G.UISpecialFrames)

      _G.SlashCmdList.HEALWALL("")
      assert.is_true(Window():IsShown())
      assert.is_true(Window().pages.Frame:IsShown())
      for _, name in ipairs({ "Clicks", "Buffs", "Consumables" }) do
        assert.is_false(Window().pages[name]:IsShown(), name)
      end
      assert.is_true(Window().rail.Frame.marker:IsShown())

      Click(Window().rail.Buffs)
      assert.is_true(Window().pages.Buffs:IsShown())
      assert.is_false(Window().pages.Frame:IsShown())
      assert.is_true(Window().rail.Buffs.marker:IsShown())
      assert.is_false(Window().rail.Frame.marker:IsShown())

      _G.SlashCmdList.HEALWALL("")   -- a second time closes it
      assert.is_false(Window():IsShown())
      _G.SlashCmdList.HEALWALL("")
      assert.is_true(Window().pages.Frame:IsShown())
    end)

    it("names the character and the spec in use, following spec changes", function()
      OpenPanel()
      assert.is_true(Shows("Fikus · Holy"))
      SwitchSpec(2)
      assert.is_true(Shows("Fikus · Discipline"))
    end)

    it("says in the footer whether changes apply now or once combat ends", function()
      LogIn()
      addon.OpenSettingsPage("Frame")
      assert.is_true(Shows("Out of combat · changes apply now"))
      fire("PLAYER_REGEN_DISABLED")
      assert.is_true(Shows("In combat · changes apply when combat ends"))
      fire("PLAYER_REGEN_ENABLED")
      assert.is_true(Shows("Out of combat · changes apply now"))
    end)

    it("keeps the place it's dragged to for every character, after a reload too", function()
      LogIn()
      local window = Window()
      assert.same({ "CENTER" }, window.anchor)
      local header
      for _, frame in ipairs(addon.frames) do
        if frame.parent == window and rawget(frame, "scripts").OnDragStart then header = frame end
      end
      header.scripts.OnDragStart(header)
      assert.is_true(window.moving)
      window.left, window.top = 300, 700
      header.scripts.OnDragStop(header)
      assert.is_false(window.moving)
      assert.same({ 300, 700 }, { _G.HealWallDB.settingsLeft, _G.HealWallDB.settingsTop })

      local saved = _G.HealWallDB
      local _
      _, fire = addon.Load()
      _G.HealWallDB = saved
      fire("ADDON_LOADED", addon.ADDON)
      fire("PLAYER_LOGIN")
      assert.same({ "TOPLEFT", _G.UIParent, "BOTTOMLEFT", 300, 700 }, Window().anchor)
    end)

    it("opens from the button on its page in the game's AddOns options, closing the options", function()
      LogIn()
      local open
      for _, frame in ipairs(addon.frames) do
        if frame.parent == addon.panel and rawget(frame, "text") == "Open HealWall settings" then open = frame end
      end
      _G.SettingsPanel:Show()
      Click(open)
      assert.is_false(_G.SettingsPanel:IsShown())
      assert.is_true(Window():IsShown())
      assert.is_true(Window().pages.Frame:IsShown())

      Click(open)   -- opens, never closes
      assert.is_true(Window():IsShown())
    end)

    it("keeps a scale change made in combat through spell, spec and lock changes until combat ends", function()
      LogIn()
      local scale = addon.FramesOn(addon.OpenSettingsPage("Frame"), "Slider")[1]
      addon.inCombat = true
      scale:SetValue(1.5)
      fire("SPELLS_CHANGED")
      fire("SPELL_TEXT_UPDATE")
      _G.HealWallMinimapButton.scripts.OnClick(_G.HealWallMinimapButton, "RightButton")
      assert.equal(1.5, scale.value)
      addon.inCombat = false
      fire("PLAYER_REGEN_ENABLED")
      assert.equal(1.5, _G.HealWallDB.scale)
    end)

    -- The game flips a checkbox before its OnClick
    local function ClickPerSpec()
      perSpec:SetChecked(not perSpec:GetChecked())
      perSpec.scripts.OnClick(perSpec)
    end

    local function QuestionLines() return select(2, addon.Question()) end

    it("heads each card with whose settings it changes", function()
      OpenPanel()
      local cards = 0
      for _, frame in ipairs(addon.frames) do
        if rawget(frame, "chip") then cards = cards + 1 end
      end
      assert.equal(12, cards)
      for _, text in ipairs({ "LAYOUT", "BEHAVIOUR", "SPECS", "MOUSE BUTTONS", "BUTTON",
        "OUT OF COMBAT", "IN COMBAT TOO", "SPEC", "REMIND ME", "WHEN A SPELL IS READY", "SHOW", "All characters",
        "Only Fikus" }) do
        assert.is_true(Shows(text), text)
      end
      assert.is_false(Shows("MY RAID GROUPS"))
      assert.is_false(Shows("GROUP BUFFS"))
    end)

    it("puts Use a Prayer when atop the Buffs page's Out of combat card, right under Button", function()
      OpenPanel()
      -- Button, Out of combat and In combat too
      local cards = {}
      for _, frame in ipairs(addon.FramesOn(addon.OpenSettingsPage("Buffs"), "Frame")) do
        if rawget(frame, "chip") then cards[#cards + 1] = frame end
      end
      assert.equal(3, #cards)
      assert.same({ cards[1], "BOTTOMLEFT", 0, -10 }, cards[2].points.TOPLEFT)
      local switch
      for _, frame in ipairs(addon.FramesOn(cards[2], "Frame")) do
        if frame.ShowChosen then switch = frame end
      end
      assert.is_truthy(switch)
    end)

    it("chooses the raid groups' side with a switch, right of my group until changed", function()
      LogIn()
      local page = addon.OpenSettingsPage("Frame")
      assert.is_true(Shows("Other raid groups go"))
      local buttons = ButtonsOn(page)
      local left, right = buttons.Left, buttons.Right
      assert.same({ false, true }, { left.fill:IsShown(), right.fill:IsShown() })

      Click(left)
      assert.equal("left", _G.HealWallDB.raidSide)
      assert.same({ true, false }, { left.fill:IsShown(), right.fill:IsShown() })
      assert.equal(-74, _G.HealWallCompact1.anchor[4])
    end)

    it("chooses each raid size's layout with a switch, my group big until changed", function()
      LogIn()
      local page = addon.OpenSettingsPage("Frame")
      assert.is_true(Shows("Raids of 10 or fewer") and Shows("Bigger raids"))
      local myGroupBig, allSmall = {}, {}   -- the small raids' switch's, then the bigger raids'
      for _, button in ipairs(addon.FramesOn(page, "Button")) do
        local text = rawget(button, "text")
        if text == "My group big" then myGroupBig[#myGroupBig + 1] = button end
        if text == "All small" then allSmall[#allSmall + 1] = button end
      end
      local buttons = ButtonsOn(page)
      local both, all = buttons["Both big"], buttons["All big"]
      local function Chosen()
        return {
          myGroupBig[1].fill:IsShown(), both.fill:IsShown(), allSmall[1].fill:IsShown(),
          myGroupBig[2].fill:IsShown(), all.fill:IsShown(), allSmall[2].fill:IsShown(),
        }
      end
      assert.same({ true, false, false, true, false, false }, Chosen())

      Click(both)
      assert.same({ "both", "mine" }, { _G.HealWallDB.smallRaidLayout, _G.HealWallDB.bigRaidLayout })
      Click(all)
      assert.same({ "both", "all" }, { _G.HealWallDB.smallRaidLayout, _G.HealWallDB.bigRaidLayout })
      assert.same({ false, true, false, false, true, false }, Chosen())
      Click(myGroupBig[1])
      assert.same({ "mine", "all" }, { _G.HealWallDB.smallRaidLayout, _G.HealWallDB.bigRaidLayout })
      Click(allSmall[1])
      Click(allSmall[2])
      assert.same({ "small", "small" }, { _G.HealWallDB.smallRaidLayout, _G.HealWallDB.bigRaidLayout })
      assert.same({ false, false, true, false, false, true }, Chosen())

      -- The saved choices show again when the page opens anew
      LogIn()
      _G.HealWallDB.smallRaidLayout, _G.HealWallDB.bigRaidLayout = "small", "small"
      page = addon.OpenSettingsPage("Frame")
      allSmall = {}
      for _, button in ipairs(addon.FramesOn(page, "Button")) do
        if rawget(button, "text") == "All small" then allSmall[#allSmall + 1] = button end
      end
      assert.same({ true, true }, { allSmall[1].fill:IsShown(), allSmall[2].fill:IsShown() })
    end)

    it("chooses where the click tooltip goes, beside the frame until changed, dim while it's off", function()
      LogIn()
      local page = addon.OpenSettingsPage("Frame")
      assert.is_true(Shows("Tooltip goes"))
      local buttons = ButtonsOn(page)
      local beside, default = buttons["Beside the frame"], buttons["Where tooltips go"]
      assert.same({ true, false }, { beside.fill:IsShown(), default.fill:IsShown() })
      local switch = beside.parent
      assert.equal(1, switch.alpha)

      Click(default)
      assert.equal("default", _G.HealWallDB.clickTooltipPlace)
      assert.same({ false, true }, { beside.fill:IsShown(), default.fill:IsShown() })

      local showTooltip = addon.FramesOn(page, "CheckButton")[2]
      showTooltip:SetChecked(false)
      showTooltip.scripts.OnClick(showTooltip)
      assert.is_false(_G.HealWallDB.clickTooltip)
      assert.equal(0.4, switch.alpha)
    end)

    it("shows no specs while clicks are shared", function()
      OpenPanel()
      assert.is_true(perSpec.parent:IsShown())
      assert.is_false(perSpec:GetChecked())
      assert.is_true(Shows("These clicks work in both of your specs."))
      assert.is_true(Shows("Reset to starter set"))
      assert.equal(2, #markers)
      assert.is_false(markers[1].parent:IsShown())
    end)

    it("says nothing about specs to a character with one, until it gets its second", function()
      OpenPanel()
      addon.specCount = 1
      fire("PLAYER_TALENT_UPDATE")
      assert.is_false(perSpec.parent:IsShown())

      addon.specCount = 2
      fire("PLAYER_TALENT_UPDATE")
      assert.is_true(perSpec.parent:IsShown())
      assert.is_true(Shows("These clicks work in both of your specs."))
    end)

    it("marks the spec in use once ticked, following spec and talent changes", function()
      OpenPanel()
      ClickPerSpec()
      assert.is_true(perSpec:GetChecked())
      assert.is_true(markers[1].parent:IsShown())
      for _, marker in ipairs(markers) do assert.is_nil(marker.scripts.OnClick) end
      assert.equal("Holy · in use", markers[1].text)
      assert.equal("Discipline", markers[2].text)
      assert.same({ true, false }, { markers[1].fill:IsShown(), markers[2].fill:IsShown() })
      assert.is_true(Shows("These clicks are only for Holy. Switch to Discipline to change its clicks."))
      assert.is_true(Shows("Reset Holy to starter set"))

      SwitchSpec(2)
      assert.equal("Holy", markers[1].text)
      assert.equal("Discipline · in use", markers[2].text)
      assert.same({ false, true }, { markers[1].fill:IsShown(), markers[2].fill:IsShown() })
      assert.is_true(Shows("These clicks are only for Discipline. Switch to Holy to change its clicks."))
      assert.is_true(Shows("Reset Discipline to starter set"))

      addon.points[2] = HOLY
      fire("PLAYER_TALENT_UPDATE")
      assert.equal("Holy (spec 1)", markers[1].text)
      assert.is_true(Shows("These clicks are only for Holy (spec 2). Switch to Holy (spec 1) to change its clicks."))
    end)

    it("changes only the active spec's clicks once ticked", function()
      OpenPanel()
      ClickPerSpec()
      _G.HealWall.SetBinding("1", { action = "target" })
      assert.equal("target", FirstBar():GetAttribute("type1"))
      SwitchSpec(2)
      assert.equal(9472, FirstBar():GetAttribute("spell1"))
    end)

    it("asks before sharing the active spec's clicks, and leaves the box ticked until Yes", function()
      OpenPanel()
      ClickPerSpec()
      SwitchSpec(2)
      _G.HealWall.SetBinding("1", { action = "target" })

      ClickPerSpec()
      assert.same({ "Use your Discipline clicks in both specs?", "Your Holy clicks will be replaced." },
        QuestionLines())
      assert.is_true(perSpec:GetChecked())
      assert.is_true(_G.HealWallCharDB.clicksPerSpec)
      assert.equal("Flash Heal", _G.HealWallCharDB.bindingsBySpec[1]["1"].spell)

      Click(addon.Question().no)
      assert.is_true(perSpec:GetChecked())
      assert.is_true(_G.HealWallCharDB.clicksPerSpec)
      ClickPerSpec()
      local question = addon.Question()
      question.scripts.OnKeyDown(question, "ESCAPE")
      assert.is_true(_G.HealWallCharDB.clicksPerSpec)
      assert.equal("Flash Heal", _G.HealWallCharDB.bindingsBySpec[1]["1"].spell)

      ClickPerSpec()
      Click(addon.Question().yes)
      assert.is_false(perSpec:GetChecked())
      assert.is_true(Shows("These clicks work in both of your specs."))
      SwitchSpec(1)
      assert.equal("target", FirstBar():GetAttribute("type1"))
    end)

    it("names the clicks a reset replaces, and resets only on Yes or Enter", function()
      OpenPanel()
      _G.HealWall.SetBinding("alt-3", { action = "target" })
      ClickReset()
      assert.same({ "Replace this character's clicks with the starter set?" }, QuestionLines())
      Click(addon.Question().no)
      assert.equal("target", _G.HealWall.ActiveBindings()["alt-3"].action)

      ClickPerSpec()
      ClickReset()
      assert.same({ "Replace your Holy clicks with the starter set?" }, QuestionLines())
      local question = addon.Question()
      question.scripts.OnKeyDown(question, "ESCAPE")
      assert.equal("target", _G.HealWall.ActiveBindings()["alt-3"].action)

      ClickReset()
      question.scripts.OnKeyDown(question, "ENTER")
      assert.is_nil(addon.Question())
      assert.same(_G.HealWall.StarterBindings(_G.HealWall.Spellbook()), _G.HealWall.ActiveBindings())
    end)

    it("closes its question when the spec changes, whichever event says so first", function()
      OpenPanel()
      ClickPerSpec()
      ClickPerSpec()
      fire("SPELLS_CHANGED")
      assert.is_table(addon.Question())

      addon.specGroup = 2
      fire("SPELLS_CHANGED")
      assert.is_nil(addon.Question())
    end)
  end)

  -- Hovers the first bar, on Tankname, and returns the frames the tooltip built for it
  local function HoverFirstBar()
    StubMember()
    local bar = FirstBar()
    bar.unit = "party1"
    local built = #addon.frames
    bar.scripts.OnEnter(bar)
    return { unpack(addon.frames, built + 1) }
  end

  local function Texts(frames)
    local texts = {}
    for _, frame in ipairs(frames) do texts[#texts + 1] = rawget(frame, "text") end
    return texts
  end

  local function FindText(frames, text)
    for _, frame in ipairs(frames) do
      if rawget(frame, "text") == text then return frame end
    end
  end

  it("lists every click of the active spec beside the display when a bar is hovered", function()
    LogIn()
    _G.HealWallFrame.left, _G.HealWallFrame.right, _G.HealWallFrame.top = 40, 170, 600
    _G.HealWallMyGroup.right = 170
    _G.UIParent.width = 1920
    local tooltip = _G.HealWallClickTooltip

    local built = HoverFirstBar()
    assert.is_true(tooltip:IsShown())
    assert.is_true(FindText(addon.frames, "Tankname") ~= nil)
    assert.same({ "TOPLEFT", _G.UIParent, "BOTTOMLEFT", 176, 600 }, tooltip.anchor)
    assert.same({
      "Plain",
      "Left", "Flash Heal", "Rank 2 (latest)",
      "Button 4", "Renew", "Rank 1 (latest)",
      "Button 5", "Cure Disease", "",
      "Shift",
      "Left", "Flash Heal", "Rank 1",
      "Button 5", "Dispel Magic", "Rank 1 (latest)",
      "Ctrl",
      "Left", "Target", "",
      "Right", "Menu", "",
    }, Texts(built))
    local icons = {}
    for _, frame in ipairs(built) do icons[#icons + 1] = rawget(frame, "texture") end
    assert.same({ "icon9472", "icon139", "icon528", "icon2061", "icon527" }, icons)

    FirstBar().scripts.OnLeave(FirstBar())
    assert.is_false(tooltip:IsShown())
  end)

  it("highlights the group of the modifier held, as it changes", function()
    LogIn()
    local built = HoverFirstBar()
    local held = { 0.5, 1, 0.69 }
    assert.same(held, FindText(built, "Plain").textColor)
    assert.are_not.same(held, FindText(built, "Shift").textColor)

    addon.keys.shift = true
    fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    assert.same(held, FindText(built, "Shift").textColor)
    assert.are_not.same(held, FindText(built, "Plain").textColor)
  end)

  it("moves aside while hovered as a new column fills", function()
    LogIn()
    _G.HealWallFrame.right = 170
    _G.HealWallMyGroup.right = 170
    _G.UIParent.width = 1920
    HoverFirstBar()
    local tooltip = _G.HealWallClickTooltip
    assert.equal(176, tooltip.anchor[4])

    assert.is_nil(tooltip.scripts.OnUpdate)   -- placed once, not every frame

    _G.HealWallCompact1.right = 244
    _G.HealWallCompact1.scripts.OnSizeChanged(_G.HealWallCompact1)
    assert.equal(250, tooltip.anchor[4])
  end)

  it("shows what clicks cast now, not changes waiting for combat to end", function()
    LogIn()
    addon.inCombat = true
    _G.HealWall.SetBinding("1", { action = "spell", spell = "Renew" })
    local built = HoverFirstBar()
    assert.same({ "Plain", "Left", "Flash Heal", "Rank 2 (latest)" }, { unpack(Texts(built), 1, 4) })

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    HoverFirstBar()   -- reuses the rows built above
    assert.same({ "Plain", "Left", "Renew", "Rank 1 (latest)" }, { unpack(Texts(built), 1, 4) })
  end)

  it("shows nothing on hover with the setting off", function()
    LogIn()
    _G.HealWallDB.clickTooltip = false
    HoverFirstBar()
    assert.is_false(_G.HealWallClickTooltip:IsShown())
  end)

  it("goes where the game puts its own tooltips when chosen, following Edit Mode", function()
    LogIn()
    _G.HealWallDB.clickTooltipPlace = "default"
    local tooltip = _G.HealWallClickTooltip
    HoverFirstBar()
    assert.same({ "BOTTOMRIGHT", _G.GameTooltipDefaultContainer }, tooltip.anchor)

    addon.defaultTooltipAnchor = { "TOP", _G.UIParent, "TOP", -20, -40 }
    _G.GameTooltipDefaultContainer:SetPoint(unpack(addon.defaultTooltipAnchor))
    assert.same({ "TOPLEFT", _G.GameTooltipDefaultContainer }, tooltip.anchor)
  end)

  -- The lines under the name a hover shows, each nil while hidden
  local function InfoLines(bar)
    bar.scripts.OnEnter(bar)
    local tooltip = _G.HealWallClickTooltip
    local function TextOf(line) return line:IsShown() and line.text or nil end
    return { TextOf(tooltip.Info), TextOf(tooltip.Zone) }
  end

  it("says a party member's level, class and zone under the name, growing to fit", function()
    LogIn()
    StubMember()
    local bar = FirstBar()
    bar.unit = "party1"
    addon.levels.party1 = 60
    addon.unitMaps.party1 = 232
    assert.same({ "Level 60 Priest", "Molten Core" }, InfoLines(bar))
    local tooltip = _G.HealWallClickTooltip
    assert.same({ "TOPLEFT", 8, -40 }, tooltip.Zone.anchor)
    local withZone = tooltip.height

    addon.unitMaps.party1 = nil   -- such as out of the game's reach
    addon.levels.party1 = -1
    assert.same({ "Level ?? Priest" }, InfoLines(bar))
    assert.equal(withZone - 14, tooltip.height)
  end)

  it("takes a raid member's zone from the roster, and mine from where I am", function()
    LogIn(nil, 3)
    StubMember()
    local bar = FirstBar()
    bar.unit = "raid7"
    addon.levels.raid7 = 60
    addon.raidZones[7] = "Molten Core"
    assert.same({ "Level 60 Priest", "Molten Core" }, InfoLines(bar))

    _G.UnitIsUnit = function(unit, other) return unit == "player" and other == "player" end
    bar.scripts.OnAttributeChanged(bar, "unit", "player")
    bar.unit = "player"
    assert.same({ "Level 60 Priest", "Stormwind City" }, InfoLines(bar))
  end)

  it("ends the class line with the role in words, and adds nothing without one", function()
    LogIn()
    StubMember()
    local bar = FirstBar()
    addon.levels.party1 = 60
    for role, line in pairs({ TANK = "Level 60 Priest · Tank", HEALER = "Level 60 Priest · Healer",
      DAMAGER = "Level 60 Priest · DPS", NONE = "Level 60 Priest" }) do
      addon.roles.party1 = role
      bar.scripts.OnAttributeChanged(bar, "unit", nil)
      bar.scripts.OnAttributeChanged(bar, "unit", "party1")
      assert.same({ line }, InfoLines(bar))
    end
  end)

  it("follows a role change while hovered", function()
    LogIn()
    StubMember()
    local bar = FirstBar()
    addon.levels.party1 = 60
    addon.roles.party1 = "TANK"
    bar.scripts.OnAttributeChanged(bar, "unit", "party1")
    assert.same({ "Level 60 Priest · Tank" }, InfoLines(bar))

    addon.roles.party1 = "HEALER"
    fire("PLAYER_ROLES_ASSIGNED")
    assert.equal("Level 60 Priest · Healer", _G.HealWallClickTooltip.Info.text)

    bar.scripts.OnLeave(bar)
    addon.roles.party1 = "DAMAGER"
    fire("PLAYER_ROLES_ASSIGNED")
    assert.equal("Level 60 Priest · Healer", _G.HealWallClickTooltip.Info.text)   -- hidden, so left alone
  end)

  it("names a pet's creature family, else its type, with no zone", function()
    LogIn()
    StubMember()
    local bar = FirstPetBar()
    bar.unit = "partypet1"
    addon.levels.partypet1 = 58
    addon.creatureTypes.partypet1 = "Beast"
    addon.creatureFamilies.partypet1 = "Wolf"
    assert.same({ "Level 58 Wolf" }, InfoLines(bar))

    addon.creatureFamilies.partypet1 = nil
    assert.same({ "Level 58 Beast" }, InfoLines(bar))
  end)

  it("leaves out what the game keeps secret in combat, without error", function()
    LogIn(nil, 3)
    StubMember()
    addon.inCombat = true
    local secret = {}
    _G.issecretvalue = function(value) return value == secret end
    _G.UnitClass = function() return secret, "PRIEST", 5 end
    addon.raidZones[7] = secret
    local bar = FirstBar()
    bar.unit = "raid7"
    addon.levels.raid7 = 60
    assert.same({ "Level 60" }, InfoLines(bar))
    assert.is_true(_G.HealWallClickTooltip:IsShown())
  end)


  -- Stubs a unit's vitals, and returns the table to change them in
  local function StubVitals(vitals)
    _G.UnitHealth = function() return vitals.health end
    _G.UnitHealthMax = function() return vitals.maxHealth end
    _G.UnitPower = function() return vitals.mana end
    _G.UnitPowerMax = function() return vitals.maxMana end
    _G.UnitHealthPercent = function() return vitals.healthPercent end
    _G.UnitPowerPercent = function() return vitals.manaPercent end
    _G.UnitIsDead = function() return vitals.dead end
    _G.UnitIsGhost = function() return vitals.ghost end
    _G.UnitIsConnected = function() return not vitals.offline end
    return vitals
  end

  -- Hovers a bar whose unit has the vitals, and returns the Health and Mana rows
  local function HoverWithVitals(vitals, class)
    LogIn()
    StubMember()
    addon.class = class or "PRIEST"
    StubVitals(vitals)
    local bar = FirstBar()
    bar.scripts.OnAttributeChanged(bar, "unit", "party1")
    bar.scripts.OnEnter(bar)
    return bar, _G.HealWallClickTooltip
  end

  local function Row(vital)
    if not vital.Label:IsShown() then return nil end
    return { vital.Label.text, vital.Numbers.text, vital.Percent.text }
  end

  it("says a mana user's health and mana as numbers and a percentage, in their colors", function()
    local _, tooltip = HoverWithVitals({
      health = 3240, maxHealth = 3810, healthPercent = 85.04, mana = 2140, maxMana = 5920, manaPercent = 36.15,
    })
    assert.same({ "Health", "3,240 / 3,810", "85%" }, Row(tooltip.Health))
    assert.same({ "Mana", "2,140 / 5,920", "36%" }, Row(tooltip.Mana))
    assert.same({ 0.5, 0.85, 0.56 }, tooltip.Health.Numbers.textColor)
    assert.same({ 0.5, 0.66, 1 }, tooltip.Mana.Percent.textColor)
    assert.same({ "TOPLEFT", 8, -40 }, tooltip.Health.Label.anchor)
    assert.same({ "TOPLEFT", 8, -54 }, tooltip.Mana.Label.anchor)
  end)

  it("says only health for a class without mana, and the clicks follow without a gap", function()
    local vitals = { health = 4120, maxHealth = 6340, healthPercent = 65, mana = 0, maxMana = 0, manaPercent = 0 }
    local _, withMana = HoverWithVitals(vitals)
    local heightWithMana = withMana.height

    local _, tooltip = HoverWithVitals(vitals, "WARRIOR")
    assert.same({ "Health", "4,120 / 6,340", "65%" }, Row(tooltip.Health))
    assert.is_nil(Row(tooltip.Mana))
    assert.equal(heightWithMana - 14, tooltip.height)
  end)

  it("shows a pet's mana only when mana is its main power", function()
    LogIn()
    StubMember()
    StubVitals({ health = 900, maxHealth = 1000, healthPercent = 90, mana = 50, maxMana = 100, manaPercent = 50 })
    local bar = FirstPetBar()
    bar.unit = "partypet1"
    bar.scripts.OnEnter(bar)
    local tooltip = _G.HealWallClickTooltip
    assert.same({ "Mana", "50 / 100", "50%" }, Row(tooltip.Mana))

    addon.powerTypes.partypet1 = _G.Enum.PowerType.Focus
    bar.scripts.OnEnter(bar)
    assert.same({ "Health", "900 / 1,000", "90%" }, Row(tooltip.Health))
    assert.is_nil(Row(tooltip.Mana))
  end)

  it("says Dead, Ghost or Offline on the Health row, with no mana", function()
    local vitals = { health = 0, maxHealth = 3810, healthPercent = 0, mana = 10, maxMana = 100, manaPercent = 10 }
    local bar, tooltip = HoverWithVitals(vitals)
    vitals.dead = true
    bar.scripts.OnEnter(bar)
    assert.same({ "Health", "Dead", "" }, Row(tooltip.Health))
    assert.is_nil(Row(tooltip.Mana))

    vitals.ghost = true
    bar.scripts.OnEnter(bar)
    assert.equal("Ghost", tooltip.Health.Numbers.text)

    vitals.offline = true
    bar.scripts.OnEnter(bar)
    assert.equal("Offline", tooltip.Health.Numbers.text)
  end)

  it("passes secret health and mana straight through, without error", function()
    local secret = {}   -- comparing or doing arithmetic on it is an error, as in the game
    _G.issecretvalue = function(value) return value == secret end
    local _, tooltip = HoverWithVitals({
      health = secret, maxHealth = secret, healthPercent = secret,
      mana = secret, maxMana = secret, manaPercent = secret,
    })
    assert.same({ "%s / %s", secret, secret }, tooltip.Health.Numbers.formatted)
    assert.same({ "%.0f%%", secret }, tooltip.Health.Percent.formatted)
    assert.same({ "%s / %s", secret, secret }, tooltip.Mana.Numbers.formatted)
    assert.same({ "%.0f%%", secret }, tooltip.Mana.Percent.formatted)
    assert.is_true(tooltip:IsShown())
  end)

  it("scales the percentages to 0-100 with the game's curve", function()
    local curves = {}
    LogIn()
    StubMember()
    StubVitals({ health = 1, maxHealth = 2, healthPercent = 50, mana = 1, maxMana = 2, manaPercent = 50 })
    _G.UnitHealthPercent = function(unit, usePredicted, curve)
      curves.health = { unit, usePredicted, curve }
      return 50
    end
    _G.UnitPowerPercent = function(unit, powerType, unmodified, curve)
      curves.mana = { unit, powerType, unmodified, curve }
      return 50
    end
    local bar = FirstBar()
    bar.scripts.OnAttributeChanged(bar, "unit", "party1")
    bar.scripts.OnEnter(bar)
    assert.same({ "party1", true, _G.CurveConstants.ScaleTo100 }, curves.health)
    assert.same({ "party1", _G.Enum.PowerType.Mana, false, _G.CurveConstants.ScaleTo100 }, curves.mana)
  end)

  it("follows the hovered unit's health and mana while shown, and stops when hidden", function()
    local vitals = { health = 3000, maxHealth = 4000, healthPercent = 75, mana = 100, maxMana = 200, manaPercent = 50 }
    local bar, tooltip = HoverWithVitals(vitals)
    for _, event in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER" }) do
      assert.is_true(tooltip.events[event])
    end

    vitals.health, vitals.healthPercent = 2000, 50
    fire("UNIT_HEALTH", "party1")
    assert.same({ "Health", "2,000 / 4,000", "50%" }, Row(tooltip.Health))

    vitals.mana, vitals.manaPercent = 150, 75
    fire("UNIT_POWER_UPDATE", "party1", "MANA")
    assert.equal("150 / 200", tooltip.Mana.Numbers.text)

    vitals.dead = true   -- dying takes the Mana row, and the clicks move up
    local height = tooltip.height
    fire("UNIT_HEALTH", "party1")
    assert.equal("Dead", tooltip.Health.Numbers.text)
    assert.equal(height - 14, tooltip.height)

    bar.scripts.OnLeave(bar)
    assert.same({}, tooltip.events)
  end)

  it("shows the rows in both placements", function()
    _G.HealWallDB = nil
    local _, tooltip = HoverWithVitals({
      health = 1, maxHealth = 2, healthPercent = 50, mana = 1, maxMana = 2, manaPercent = 50,
    })
    local besideHeight = tooltip.height
    _G.HealWallDB.clickTooltipPlace = "default"
    local bar = FirstBar()
    bar.scripts.OnEnter(bar)
    assert.same({ "BOTTOMRIGHT", _G.GameTooltipDefaultContainer }, tooltip.anchor)
    assert.same({ "Health", "1 / 2", "50%" }, Row(tooltip.Health))
    assert.same({ "Mana", "1 / 2", "50%" }, Row(tooltip.Mana))
    assert.equal(besideHeight, tooltip.height)
  end)

  it("puts the minimap button on the minimap's edge at the saved angle", function()
    local _
    _, fire = addon.Load()
    _G.HealWallDB = { minimapAngle = 90 }
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")

    local button = _G.HealWallMinimapButton
    assert.equal(_G.Minimap, button.parent)
    local point, relativeTo, relativePoint, x, y = unpack(button.anchor)
    assert.same({ "CENTER", _G.Minimap, "CENTER" }, { point, relativeTo, relativePoint })
    assert.near(0, x, 1e-9)
    assert.near(104, y, 1e-9)
  end)

  it("opens the settings from the minimap button's left click, as /healwall does", function()
    LogIn()
    local button = _G.HealWallMinimapButton
    button.scripts.OnClick(button, "RightButton")
    assert.is_false(_G.HealWallSettings:IsShown())
    button.scripts.OnClick(button, "LeftButton")
    assert.is_true(_G.HealWallSettings:IsShown())
    assert.is_true(_G.HealWallSettings.pages.Frame:IsShown())

    button.scripts.OnClick(button, "LeftButton")
    assert.is_false(_G.HealWallSettings:IsShown())
    _G.SlashCmdList.HEALWALL("")
    assert.is_true(_G.HealWallSettings:IsShown())
  end)

  it("saves the angle the minimap button is dragged to", function()
    LogIn()
    _G.Minimap.centerX, _G.Minimap.centerY = 500, 400
    _G.GetCursorPosition = function() return 500, 450 end
    local button = _G.HealWallMinimapButton
    button.scripts.OnDragStart(button)
    button.scripts.OnUpdate(button)
    button.scripts.OnDragStop(button)

    assert.near(90, _G.HealWallDB.minimapAngle, 1e-9)
    assert.near(104, button.anchor[5], 1e-9)
    assert.is_nil(button.scripts.OnUpdate)
  end)

  it("locks and unlocks the frame from the minimap button's right click", function()
    LogIn()
    local button = _G.HealWallMinimapButton
    button.scripts.OnEnter(button)
    assert.equal("Right-click: lock frame", _G.GameTooltip.lines[2])

    button.scripts.OnClick(button, "RightButton")
    assert.is_true(_G.HealWallDB.locked)
    assert.is_false(_G.HealWallDragRing:IsShown())
    assert.same({ "HealWall locked" }, addon.printed)
    assert.equal("Right-click: unlock frame", _G.GameTooltip.lines[2])

    button.scripts.OnClick(button, "RightButton")
    assert.is_false(_G.HealWallDB.locked)
    assert.is_true(_G.HealWallDragRing:IsShown())
    assert.same({ "HealWall locked", "HealWall unlocked" }, addon.printed)
    assert.equal("Right-click: lock frame", _G.GameTooltip.lines[2])
  end)

  -- Lays out my column's top-left at x 40, y 600. Each entry names a column and gives its
  -- right edge, its top, and the bottom of its players and of its pets, if any. Its left
  -- edge is its right less its bars' width, or the root's for my column. Every other
  -- column and pet row is empty. Then a header reports its new size, as the game's does
  -- after showing or hiding bars.
  local function LayOut(columns, resized)
    _G.HealWallFrame.left, _G.HealWallFrame.top = 40, 600
    _G.HealWallFrame.right, _G.HealWallFrame.bottom = 170, 556
    local names = { unpack(COLUMNS) }
    for _, name in ipairs(BIG_COLUMNS) do names[#names + 1] = name end
    for _, name in ipairs(SMALL_COLUMNS) do names[#names + 1] = name end
    for _, name in ipairs(names) do
      local players, pets = _G["HealWall" .. name], _G["HealWall" .. name .. "Pets"]
      local column = columns[name]
      players:GetAttribute("child1"):SetShown(column ~= nil)
      pets:GetAttribute("child1"):SetShown(column ~= nil and column.pets ~= nil)
      if column then
        players.right, players.top, players.bottom = column.right, column.top, column.players
        players.left = name == "MyGroup" and 40 or column.right - (name:find("^Big") and 130 or 66)
        pets.bottom = column.pets
      end
    end
    resized = resized or _G.HealWallMyGroup
    resized.scripts.OnSizeChanged(resized)
  end

  local function RingSize()
    return { _G.HealWallDragRing.width, _G.HealWallDragRing.height }
  end

  -- My party's three players: 130 wide, from the display's top, with no label
  local MY_THREE = { right = 170, top = 600, players = 476 }

  -- A raid, with only the columns the ring and tooltip depend on filled: my group under its
  -- 12-pixel label and a 2-pixel gap, the first compact column with a pet, the fourth at
  -- the first row's right end, and the fifth on the second row, under the first and its pet
  local FULL_RAID = {
    MyGroup = { right = 170, top = 586, players = 378 },
    Compact1 = { right = 244, top = 588, players = 480, pets = 468 },
    Compact4 = { right = 451, top = 588, players = 480 },
    Compact5 = { right = 244, top = 448, players = 340 },
  }

  it("rings my party 4 pixels outside its bars, its drag area ending inside the ring", function()
    LogIn()
    LayOut({ MyGroup = MY_THREE })
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -4, 4 }, _G.HealWallDragRing.anchor)
    assert.same({ 138, 132 }, RingSize())
    local area = _G.HealWallDragRing.Columns[1]
    assert.same({ "TOPLEFT", _G.HealWallMyGroup, "TOPLEFT", 0, 0 }, area.anchor)
    assert.same({ 130, 124 }, { area.width, area.height })
  end)

  it("rings a raid's two rows of compact groups beside my group, down to the lowest", function()
    LogIn(nil, 3)
    LayOut(FULL_RAID)
    assert.same({ 419, 268 }, RingSize())

    local firstRow = { MyGroup = FULL_RAID.MyGroup, Compact1 = FULL_RAID.Compact1, Compact4 = FULL_RAID.Compact4 }
    LayOut(firstRow, _G.HealWallCompact5)   -- the second row empties
    assert.same({ 419, 230 }, RingSize())
  end)

  it("puts the click tooltip beside the whole raid layout, hovering a compact bar", function()
    LogIn(nil, 3)
    LayOut(FULL_RAID)
    _G.UIParent.width = 1920
    StubMember()
    local bar = _G.HealWallCompact5:GetAttribute("child1")
    bar.unit = "raid21"
    bar.scripts.OnEnter(bar)
    assert.is_true(_G.HealWallClickTooltip:IsShown())
    assert.same({ "TOPLEFT", _G.UIParent, "BOTTOMLEFT", 457, 600 }, _G.HealWallClickTooltip.anchor)
  end)

  it("grows down to a column's pets as they come out, in combat too", function()
    LogIn()
    addon.inCombat = true
    LayOut({ MyGroup = { right = 170, top = 586, players = 450, pets = 426 } }, _G.HealWallMyGroupPets)
    assert.same({ 138, 182 }, RingSize())
  end)

  it("keeps its size while a filled pet header's rect is unresolved, then refits", function()
    LogIn()
    LayOut({ MyGroup = { right = 190, top = 586, players = 450, pets = 426 } }, _G.HealWallMyGroupPets)
    assert.same({ 158, 182 }, RingSize())

    _G.HealWallMyGroupPets.unresolved = true
    _G.HealWallMyGroupPets.bottom = 400
    assert.has_no.errors(function() _G.HealWallMyGroupPets.scripts.OnSizeChanged(_G.HealWallMyGroupPets) end)
    assert.same({ 158, 182 }, RingSize())

    _G.HealWallMyGroupPets.unresolved = nil
    _G.HealWallMyGroupPets.scripts.OnSizeChanged(_G.HealWallMyGroupPets)
    assert.same({ 158, 208 }, RingSize())
  end)

  it("places the click tooltip without error while an edge of the display is unresolved", function()
    LogIn()
    LayOut({ MyGroup = { right = 190, top = 586, players = 450, pets = 426 } }, _G.HealWallMyGroupPets)
    StubMember()
    _G.HealWallMyGroupPets.unresolved = true
    local bar = _G.HealWallMyGroup:GetAttribute("child1")
    bar.unit = "party1"
    assert.has_no.errors(function() bar.scripts.OnEnter(bar) end)
    assert.is_true(_G.HealWallClickTooltip:IsShown())
  end)

  it("takes the mouse only on its edges and behind filled columns, not the space under them", function()
    LogIn(nil, 3)
    LayOut({
      MyGroup = { right = 170, top = 586, players = 450, pets = 426 },
      Compact1 = { right = 244, top = 588, players = 566 },
    })
    local ring = _G.HealWallDragRing
    assert.is_nil(rawget(ring, "mouseEnabled"))
    for _, edge in ipairs(ring.Edges) do assert.is_true(edge.mouseEnabled) end

    local short, empty = ring.Columns[3], ring.Columns[4]   -- after my big and compact columns'
    assert.is_true(short.mouseEnabled)
    assert.same({ "TOPLEFT", _G.HealWallCompact1, "TOPLEFT", 0, 12 }, short.anchor)
    assert.same({ 66, 34 }, { short.width, short.height })   -- its label and one bar, the rightmost
    assert.same({ 138, 174 }, { ring.Columns[1].width, ring.Columns[1].height })   -- and the gap to its right
    assert.is_false(empty:IsShown())
  end)

  -- FULL_RAID mirrored: the compact columns left of my column, which stays put
  local LEFT_RAID = {
    MyGroup = FULL_RAID.MyGroup,
    Compact1 = { right = 32, top = 588, players = 480, pets = 468 },
    Compact4 = { right = -175, top = 588, players = 480 },
    Compact5 = { right = 32, top = 448, players = 340 },
  }

  it("mirrors the raid groups left of my group, the first nearest it, keeping my column", function()
    LogIn(nil, 3)
    local myAnchor = _G.HealWallMyGroup.anchor
    _G.HealWall.SetRaidSide("left")
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -74, -12 }, _G.HealWallCompact1.anchor)
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -281, -12 }, _G.HealWallCompact4.anchor)
    assert.equal(_G.HealWallCompact1, _G.HealWallCompact5.anchor[2])
    assert.same(myAnchor, _G.HealWallMyGroup.anchor)
    -- The screen keeps room for the raid groups' first row, and for the buff button above,
    -- which now lines up with my column's right edge
    assert.same({ -281, 0, 83, 0 }, _G.HealWallFrame.clampInsets)

    LayOut(LEFT_RAID)
    local ring = _G.HealWallDragRing
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -285, 4 }, ring.anchor)
    assert.same({ 419, 268 }, RingSize())
    -- Each column's drag area takes the gap on its left, but the leftmost's stops inside the ring
    assert.same({ "TOPLEFT", _G.HealWallMyGroup, "TOPLEFT", -8, 14 }, ring.Columns[1].anchor)
    assert.equal(138, ring.Columns[1].width)
    assert.same({ "TOPLEFT", _G.HealWallCompact1, "TOPLEFT", -3, 12 }, ring.Columns[3].anchor)
    assert.equal(69, ring.Columns[3].width)
    assert.same({ "TOPLEFT", _G.HealWallCompact4, "TOPLEFT", 0, 12 }, ring.Columns[6].anchor)
    assert.equal(66, ring.Columns[6].width)

    _G.HealWall.SetRaidSide("right")
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 138, -12 }, _G.HealWallCompact1.anchor)
    assert.same({ 0, 96, 83, 0 }, _G.HealWallFrame.clampInsets)
    LayOut(FULL_RAID)
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -4, 4 }, ring.anchor)
  end)

  it("keeps no room on screen for raid groups on the left outside a raid", function()
    LogIn()
    _G.HealWall.SetRaidSide("left")
    -- Only for the consumable row, 226 wide, growing left from my column's right edge
    assert.same({ -96, 0, 83, 0 }, _G.HealWallFrame.clampInsets)

    addon.raidGroup = 3
    fire("GROUP_ROSTER_UPDATE")
    assert.same({ -281, 0, 83, 0 }, _G.HealWallFrame.clampInsets)
  end)

  it("moves the raid groups to the chosen side only once combat ends", function()
    LogIn(nil, 3)
    addon.inCombat = true
    assert.has_no.errors(function() _G.HealWall.SetRaidSide("left") end)
    assert.equal("left", _G.HealWallDB.raidSide)
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 138, -12 }, _G.HealWallCompact1.anchor)

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -74, -12 }, _G.HealWallCompact1.anchor)
  end)

  -- Which columns show the raid's other groups: "compact", "big", or "mixed" while both or
  -- neither do. The game empties a header that doesn't show the raid.
  local function OtherColumnsShown()
    local function AllShowRaid(names, shows)
      for _, name in ipairs(names) do
        for _, header in ipairs({ _G["HealWall" .. name], _G["HealWall" .. name .. "Pets"] }) do
          -- A header showing nobody hides too, so the game doesn't lay it out on each event
          if header:GetAttribute("showRaid") ~= shows or header:IsShown() ~= shows then return false end
        end
      end
      return true
    end
    local others = { compact = { unpack(COLUMNS, 2) }, big = BIG_COLUMNS, small = { unpack(SMALL_COLUMNS, 2) } }
    for layout, names in pairs(others) do
      local onlyThese = AllShowRaid(names, true)
      for otherLayout, otherNames in pairs(others) do
        if otherLayout ~= layout then onlyThese = onlyThese and AllShowRaid(otherNames, false) end
      end
      if onlyThese then return layout end
    end
    return "mixed"
  end

  -- Whether each of my columns shows my raid group, my party and me alone, true, or none of
  -- them, false. In a raid a header that doesn't show the raid would still show my party.
  local function MyColumnsShown()
    local function Shows(name)
      local shows = _G["HealWall" .. name]:GetAttribute("showRaid")
      for _, header in ipairs({ _G["HealWall" .. name], _G["HealWall" .. name .. "Pets"] }) do
        for _, key in ipairs({ "showRaid", "showParty", "showPlayer", "showSolo" }) do
          if header:GetAttribute(key) ~= shows then return "mixed" end
        end
        if header:IsShown() ~= shows then return "mixed" end
      end
      return shows
    end
    return { big = Shows("MyGroup"), small = Shows("MyGroupSmall") }
  end

  it("keeps the other groups compact by default, alone, in a party and in raids of every size", function()
    LogIn()
    assert.equal("compact", OtherColumnsShown())
    addon.inParty, addon.members = true, 5
    fire("GROUP_ROSTER_UPDATE")
    assert.equal("compact", OtherColumnsShown())
    for _, members in ipairs({ 2, 10, 11, 40 }) do
      addon.raidGroup, addon.members = 3, members
      fire("GROUP_ROSTER_UPDATE")
      assert.equal("compact", OtherColumnsShown())
      assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 138, -12 }, _G.HealWallCompact1.anchor)
    end
  end)

  it("shows both groups of a small raid big, side by side, with my group's bar parts", function()
    LogIn(nil, 1)
    addon.members = 8
    _G.HealWall.SetRaidLayout("smallRaidLayout", "both")
    assert.equal("big", OtherColumnsShown())
    local big = _G.HealWallBig1
    assert.equal("2", big:GetAttribute("groupFilter"))
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 138, -14 }, big.anchor)   -- level with mine
    assert.equal("self:SetWidth(130) self:SetHeight(40)", big:GetAttribute("initialConfigFunction"))
    assert.same(SortedKeys(FirstBar().Auras.slots), SortedKeys(big:GetAttribute("child1").Auras.slots))
    assert.same({ "prayerOfMending" }, SortedKeys(_G.HealWallBig1Pets:GetAttribute("child1").Auras.slots))
    local labelled = false
    for _, frame in ipairs(addon.frames) do
      if rawget(frame, "text") == "G2" and frame.anchor[2] == big:GetAttribute("child1") then labelled = true end
    end
    assert.is_true(labelled)

    addon.members = 11   -- a bigger raid keeps its own choice
    fire("GROUP_ROSTER_UPDATE")
    assert.equal("compact", OtherColumnsShown())
  end)

  it("lays a bigger raid out big, four to a row with mine first, on either side", function()
    LogIn(nil, 3)
    addon.members = 25
    _G.HealWall.SetRaidLayout("bigRaidLayout", "all")
    assert.equal("big", OtherColumnsShown())
    local filters = {}
    for _, name in ipairs(BIG_COLUMNS) do filters[#filters + 1] = _G["HealWall" .. name]:GetAttribute("groupFilter") end
    assert.same({ "1", "2", "4", "5", "6", "7", "8" }, filters)
    -- Every 130 plus 8, the second row under my column and the first two others
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 138, -14 }, _G.HealWallBig1.anchor)
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 414, -14 }, _G.HealWallBig3.anchor)
    assert.equal(_G.HealWallMyGroup, _G.HealWallBig4.anchor[2])
    assert.equal(_G.HealWallBig3, _G.HealWallBig7.anchor[2])
    -- The screen keeps room for the big first row on the right: its last column's right edge
    -- is 414 past my column's
    assert.same({ 0, 414, 83, 0 }, _G.HealWallFrame.clampInsets)

    LayOut({
      MyGroup = { right = 170, top = 586, players = 378 },
      Big3 = { right = 584, top = 586, players = 378 },
      Big4 = { right = 170, top = 356, players = 148 },
    })
    local ring = _G.HealWallDragRing
    assert.same({ 552, 460 }, RingSize())
    assert.same({ "TOPLEFT", _G.HealWallBig3, "TOPLEFT", 0, 14 }, ring.Columns[12].anchor)
    assert.equal(130, ring.Columns[12].width)   -- the rightmost, its area inside the ring
    assert.equal(138, ring.Columns[1].width)

    _G.HealWall.SetRaidSide("left")
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -138, -14 }, _G.HealWallBig1.anchor)
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -414, -14 }, _G.HealWallBig3.anchor)
    assert.equal(_G.HealWallMyGroup, _G.HealWallBig4.anchor[2])
    -- The screen keeps room for the big first row, and for the buff button above
    assert.same({ -414, 0, 83, 0 }, _G.HealWallFrame.clampInsets)
  end)

  it("lays a raid out all small, four to a row with mine first, on either side", function()
    LogIn(nil, 3)
    addon.members = 25
    _G.HealWall.SetRaidLayout("bigRaidLayout", "small")
    assert.equal("small", OtherColumnsShown())
    assert.same({ big = false, small = true }, MyColumnsShown())
    local filters = {}
    for _, name in ipairs(SMALL_COLUMNS) do
      filters[#filters + 1] = _G["HealWall" .. name]:GetAttribute("groupFilter")
    end
    assert.same({ "3", "1", "2", "4", "5", "6", "7", "8" }, filters)
    -- My compact column at the root's top left under its label, then every 66 plus 3, the
    -- second row under my column and the first two others
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 0, -12 }, _G.HealWallMyGroupSmall.anchor)
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 69, -12 }, _G.HealWallSmall1.anchor)
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 207, -12 }, _G.HealWallSmall3.anchor)
    assert.equal(_G.HealWallMyGroupSmall, _G.HealWallSmall4.anchor[2])
    assert.equal(_G.HealWallSmall3, _G.HealWallSmall7.anchor[2])
    -- The screen keeps room for the first row on the right: its last column's right edge,
    -- 207 plus 66, is 143 past the root's 130
    assert.same({ 0, 143, 83, 0 }, _G.HealWallFrame.clampInsets)

    -- The ring fits the compact columns, not the root's width
    LayOut({
      MyGroupSmall = { right = 106, top = 588, players = 480 },
      Small3 = { right = 313, top = 588, players = 480 },
    })
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -4, 4 }, _G.HealWallDragRing.anchor)
    assert.same({ 281, 128 }, RingSize())

    _G.HealWall.SetRaidSide("left")
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -69, -12 }, _G.HealWallSmall1.anchor)
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -207, -12 }, _G.HealWallSmall3.anchor)
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", 0, -12 }, _G.HealWallMyGroupSmall.anchor)
    assert.equal(_G.HealWallMyGroupSmall, _G.HealWallSmall4.anchor[2])
    assert.same({ -207, 0, 83, 0 }, _G.HealWallFrame.clampInsets)
    LayOut({
      MyGroupSmall = { right = 106, top = 588, players = 480 },
      Small3 = { right = -101, top = 588, players = 480 },
    })
    -- From Small3's left, 207 left of the root, to my column's right, 66 right of it
    assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT", -211, 4 }, _G.HealWallDragRing.anchor)
    assert.same({ 281, 128 }, RingSize())
  end)

  describe("the buff button, its tiles and the consumable row", function()
    local function ButtonHolder() return _G.HealWallNextBuff.parent end
    local function Tiles() return _G.HealWallNextBuff.Tiles end
    local function ConsumableRow()
      for _, frame in ipairs(addon.frames) do
        if frame.parent == _G.HealWallFrame and frame.template == "SecureFrameTemplate"
          and frame ~= ButtonHolder() and frame ~= _G.HealWallBattleBuff.parent then
          return frame
        end
      end
    end
    -- Where each sits: the button's holder, the first and last tiles, and the row
    local function Anchors()
      local tiles = Tiles()
      return {
        button = ButtonHolder().anchor, firstTile = tiles[1].anchor, lastTile = tiles[#tiles].anchor,
        row = ConsumableRow().anchor,
      }
    end
    local root, button = nil, nil
    local function OnMyColumnsLeftEdge()
      return {
        button = { "BOTTOMLEFT", root, "TOPLEFT", 0, 49 },
        firstTile = { "TOPLEFT", button, "BOTTOMLEFT", 0, -2 },
        lastTile = { "TOPLEFT", button, "BOTTOMLEFT", (#Tiles() - 1) * 33, -2 },
        row = { "BOTTOMLEFT", root, "TOPLEFT", 0, 6 },
      }
    end
    -- Lined up with the right edge of my column, myWidth wide, the tiles 31 and 2 apart from
    -- it leftward, as the first ones show
    local function OnMyColumnsRightEdge(myWidth)
      return {
        button = { "BOTTOMRIGHT", root, "TOPLEFT", myWidth, 49 },
        firstTile = { "TOPRIGHT", button, "BOTTOMRIGHT", 0, -2 },
        lastTile = { "TOPRIGHT", button, "BOTTOMRIGHT", (1 - #Tiles()) * 33, -2 },
        row = { "BOTTOMRIGHT", root, "TOPLEFT", myWidth, 6 },
      }
    end
    local function AllSmall()
      LogIn(nil, 3)
      root, button = _G.HealWallFrame, _G.HealWallNextBuff
      addon.members = 25
      _G.HealWall.SetRaidLayout("bigRaidLayout", "small")
    end

    it("line up with my compact column's left edge in all small on the right side", function()
      AllSmall()
      assert.is_true(#Tiles() > 1)
      assert.same(OnMyColumnsLeftEdge(), Anchors())
      -- The row reaches 96 past the root's right, the first row of groups 143
      assert.same({ 0, 143, 83, 0 }, root.clampInsets)
    end)

    it("line up with my compact column's right edge in all small on the left side, growing left", function()
      AllSmall()
      _G.HealWall.SetRaidSide("left")
      assert.same(OnMyColumnsRightEdge(66), Anchors())
      -- The row, 226 wide, reaches 160 left of the root, inside the groups' 207
      assert.same({ -207, 0, 83, 0 }, root.clampInsets)

      _G.HealWall.SetRaidSide("right")
      assert.same(OnMyColumnsLeftEdge(), Anchors())
    end)

    it("keep the button in place on the left side with my group big, moving the row left", function()
      LogIn()
      root, button = _G.HealWallFrame, _G.HealWallNextBuff
      _G.HealWall.SetRaidSide("left")
      -- The button is as wide as my column, so its right edge on my column's keeps it put
      assert.same(OnMyColumnsRightEdge(130), Anchors())
      assert.equal(130, ButtonHolder().width)
      assert.same({ -96, 0, 83, 0 }, root.clampInsets)

      addon.raidGroup, addon.members = 3, 25
      _G.HealWall.SetRaidLayout("bigRaidLayout", "all")
      assert.same(OnMyColumnsRightEdge(130), Anchors())
      assert.same({ -414, 0, 83, 0 }, root.clampInsets)
    end)

    it("put a Small button's label left of it on the left side, so none reaches past my column", function()
      AllSmall()
      _G.HealWall.SetBuffButtonSize("small")
      local battleButton = _G.HealWallBattleBuff
      assert.same({ "LEFT", button, "RIGHT", 4, 0 }, button.Detail.anchor)

      _G.HealWall.SetRaidSide("left")
      assert.same({ "RIGHT", button, "LEFT", -4, 0 }, button.Detail.anchor)
      assert.same({ "RIGHT", battleButton, "LEFT", -4, 0 }, battleButton.Detail.anchor)
      assert.same({ "BOTTOMRIGHT", root, "TOPLEFT", 66, 49 }, ButtonHolder().anchor)

      _G.HealWall.SetRaidSide("right")
      assert.same({ "LEFT", button, "RIGHT", 4, 0 }, button.Detail.anchor)
    end)

    it("move to the other side, or to another layout's column, only once combat ends", function()
      AllSmall()
      addon.inCombat = true
      _G.HealWall.SetRaidSide("left")
      assert.same(OnMyColumnsLeftEdge(), Anchors())
      addon.inCombat = false
      fire("PLAYER_REGEN_ENABLED")
      assert.same(OnMyColumnsRightEdge(66), Anchors())

      addon.inCombat = true
      _G.HealWall.SetRaidLayout("bigRaidLayout", "mine")
      assert.same(OnMyColumnsRightEdge(66), Anchors())
      addon.inCombat = false
      fire("PLAYER_REGEN_ENABLED")
      assert.same(OnMyColumnsRightEdge(130), Anchors())
    end)
  end)

  it("labels my compact group in gold with its number, the others as ever, none faded", function()
    LogIn(nil, 6)
    addon.members = 25
    _G.HealWall.SetRaidLayout("bigRaidLayout", "small")
    local label, above = Label("G6 (you)")
    assert.equal(_G.HealWallMyGroupSmall:GetAttribute("child1"), above)
    assert.same({ 1, 0.82, 0 }, label.textColor)
    local other
    for _, frame in ipairs(addon.frames) do
      if rawget(frame, "text") == "G1" and frame.anchor[2] == _G.HealWallSmall1:GetAttribute("child1") then
        other = frame
      end
    end
    assert.same({ 0.91, 0.91, 0.91 }, other.textColor)

    for _, frame in ipairs(addon.frames) do
      local text = rawget(frame, "text")
      if type(text) == "string" and text:match("^G%d") then assert.is_nil(rawget(frame, "alpha"), text) end
    end
  end)

  it("builds my compact group's bars and pets as the other groups' compact ones", function()
    LogIn(nil, 3)
    local mine, pets, other = _G.HealWallMyGroupSmall, _G.HealWallMyGroupSmallPets, _G.HealWallSmall1
    assert.equal("self:SetWidth(66) self:SetHeight(20)", mine:GetAttribute("initialConfigFunction"))
    assert.equal("self:SetWidth(66) self:SetHeight(10)", pets:GetAttribute("initialConfigFunction"))
    local bar = mine:GetAttribute("child1")
    assert.same(CompactSpots(PRIEST_SQUARES), SortedKeys(bar.Auras.slots))
    assert.same(SortedKeys(other:GetAttribute("child1").Auras.slots), SortedKeys(bar.Auras.slots))
    assert.same({ "prayerOfMendingMark" }, SortedKeys(pets:GetAttribute("child1").Auras.slots))
    assert.same({ "TOPLEFT", mine, "BOTTOMLEFT", 0, -2 }, pets.anchor)   -- my pets under me
  end)

  it("keeps my party big outside a raid whatever the choices, and my compact column empty", function()
    LogIn()
    _G.HealWall.SetRaidLayout("smallRaidLayout", "small")
    _G.HealWall.SetRaidLayout("bigRaidLayout", "small")
    assert.same({ big = true, small = false }, MyColumnsShown())
    addon.inParty, addon.members = true, 5
    fire("GROUP_ROSTER_UPDATE")
    assert.equal("compact", OtherColumnsShown())
    assert.same({ big = true, small = false }, MyColumnsShown())
  end)

  -- Shows a column's first players and pets and hides the rest, as its headers do
  local function Fill(name, players, pets)
    for index = 1, 5 do
      _G["HealWall" .. name]:GetAttribute("child" .. index):SetShown(index <= players)
      _G["HealWall" .. name .. "Pets"]:GetAttribute("child" .. index):SetShown(index <= (pets or 0))
    end
  end

  -- How far each second-row column's top sits below the root's top: its offset from the
  -- top of the column above it, which hangs from the root's top
  local function SecondRowTops(names)
    local tops = {}
    for _, name in ipairs(names) do
      local anchor = _G["HealWall" .. name].anchor
      local aboveAnchor = anchor[2].anchor
      assert.same({ "TOPLEFT", "TOPLEFT" }, { anchor[1], anchor[3] })
      assert.same({ "TOPLEFT", _G.HealWallFrame, "TOPLEFT" }, { unpack(aboveAnchor, 1, 3) })
      tops[#tops + 1] = -aboveAnchor[5] - anchor[5]
    end
    return tops
  end

  describe("the second row of raid groups", function()
    local SECOND_ROW = { "Compact5", "Compact6", "Compact7" }
    local BIG_SECOND_ROW = { "Big4", "Big5", "Big6", "Big7" }

    -- Groups 1, 2, 4 and 5 in the first row; each other group full and without pets
    local function FillFirstRow()
      for _, name in ipairs({ "Compact1", "Compact2", "Compact3", "Compact4" }) do Fill(name, 5) end
    end

    it("moves down together as a pet comes out in G2, and back up as it goes, in combat", function()
      LogIn(nil, 3)
      FillFirstRow()
      -- Under the first row's 12-pixel label room, five 20-pixel bars 2 apart, the 2 pixels
      -- before the pets, the 8 between rows and the second row's own 12
      assert.same({ 142, 142, 142 }, SecondRowTops(SECOND_ROW))

      addon.inCombat = true
      Fill("Compact2", 5, 1)   -- a 10-pixel pet bar
      assert.same({ 152, 152, 152 }, SecondRowTops(SECOND_ROW))
      Fill("Compact2", 5, 2)
      assert.same({ 164, 164, 164 }, SecondRowTops(SECOND_ROW))

      Fill("Compact2", 5, 0)
      assert.same({ 142, 142, 142 }, SecondRowTops(SECOND_ROW))
    end)

    it("starts under the tallest group, not a short one above it", function()
      LogIn(nil, 3)
      FillFirstRow()
      Fill("Compact1", 1)   -- G1, above G6, has one player
      assert.same({ 142, 142, 142 }, SecondRowTops(SECOND_ROW))

      for _, name in ipairs({ "Compact2", "Compact3", "Compact4" }) do Fill(name, 0) end
      assert.same({ 54, 54, 54 }, SecondRowTops(SECOND_ROW))   -- one bar is the tallest
    end)

    it("stays level on the left side, under the same groups", function()
      LogIn(nil, 3)
      _G.HealWall.SetRaidSide("left")
      FillFirstRow()
      Fill("Compact4", 5, 1)
      assert.equal(_G.HealWallCompact1, _G.HealWallCompact5.anchor[2])
      assert.same({ 152, 152, 152 }, SecondRowTops(SECOND_ROW))

      _G.HealWall.SetRaidSide("right")
      assert.same({ 152, 152, 152 }, SecondRowTops(SECOND_ROW))
    end)

    it("starts under the tallest of my group and the big first row, pets included", function()
      LogIn(nil, 3)
      addon.members = 25
      _G.HealWall.SetRaidLayout("bigRaidLayout", "all")
      for _, name in ipairs({ "MyGroup", "Big1", "Big2", "Big3" }) do Fill(name, 5) end
      -- Under my group's 14-pixel label room, five 40-pixel bars 2 apart, the 2 pixels
      -- before the pets, the 8 between rows and the second row's own 14
      assert.same({ 246, 246, 246, 246 }, SecondRowTops(BIG_SECOND_ROW))

      addon.inCombat = true
      Fill("MyGroup", 5, 1)   -- a 20-pixel pet bar under my group
      assert.same({ 266, 266, 266, 266 }, SecondRowTops(BIG_SECOND_ROW))
      Fill("Big2", 2, 2)   -- a short group's pets reach less far
      assert.same({ 266, 266, 266, 266 }, SecondRowTops(BIG_SECOND_ROW))
      Fill("MyGroup", 5)
      assert.same({ 246, 246, 246, 246 }, SecondRowTops(BIG_SECOND_ROW))

      addon.inCombat = false
      _G.HealWall.SetRaidSide("left")
      Fill("Big3", 5, 1)
      assert.equal(_G.HealWallBig3, _G.HealWallBig7.anchor[2])
      assert.same({ 266, 266, 266, 266 }, SecondRowTops(BIG_SECOND_ROW))
    end)

    it("starts under the tallest of my compact group and the small first row, pets included", function()
      local SMALL_SECOND_ROW = { "Small4", "Small5", "Small6", "Small7" }
      LogIn(nil, 3)
      addon.members = 25
      _G.HealWall.SetRaidLayout("bigRaidLayout", "small")
      for _, name in ipairs({ "MyGroupSmall", "Small1", "Small2", "Small3" }) do Fill(name, 5) end
      -- As the compact layout's: 12 of label room, five 20-pixel bars 2 apart, the 2 before
      -- the pets, the 8 between rows and the second row's own 12
      assert.same({ 142, 142, 142, 142 }, SecondRowTops(SMALL_SECOND_ROW))

      addon.inCombat = true
      Fill("MyGroupSmall", 5, 1)   -- a 10-pixel pet bar under my group
      assert.same({ 152, 152, 152, 152 }, SecondRowTops(SMALL_SECOND_ROW))
      Fill("Small2", 5, 2)
      assert.same({ 164, 164, 164, 164 }, SecondRowTops(SMALL_SECOND_ROW))
      Fill("Small2", 5)
      Fill("MyGroupSmall", 5)
      assert.same({ 142, 142, 142, 142 }, SecondRowTops(SMALL_SECOND_ROW))

      addon.inCombat = false
      _G.HealWall.SetRaidSide("left")
      Fill("Small3", 5, 1)
      assert.equal(_G.HealWallSmall3, _G.HealWallSmall7.anchor[2])
      assert.same({ 152, 152, 152, 152 }, SecondRowTops(SMALL_SECOND_ROW))
    end)

    it("starts under my unlabelled group outside a raid", function()
      LogIn()
      for _, name in ipairs({ "MyGroup", "Big1", "Big2", "Big3" }) do Fill(name, 0) end
      Fill("MyGroup", 3)
      -- My column at the root's top: three 40-pixel bars 2 apart, the 2 before the pets, the
      -- 8 between rows and the second row's 14
      assert.same({ 148, 148, 148, 148 }, SecondRowTops(BIG_SECOND_ROW))
    end)
  end)

  it("switches layout by itself as the raid crosses 10 players, after combat", function()
    LogIn(nil, 1)
    _G.HealWall.SetRaidLayout("smallRaidLayout", "both")
    addon.members = 10
    fire("GROUP_ROSTER_UPDATE")
    assert.equal("big", OtherColumnsShown())

    addon.inCombat = true
    addon.members = 11
    assert.has_no.errors(function() fire("GROUP_ROSTER_UPDATE") end)
    assert.equal("big", OtherColumnsShown())
    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.equal("compact", OtherColumnsShown())

    addon.members = 9
    fire("GROUP_ROSTER_UPDATE")
    assert.equal("big", OtherColumnsShown())
    addon.raidGroup, addon.inParty, addon.members = nil, true, 4   -- the raid becomes a party
    fire("GROUP_ROSTER_UPDATE")
    assert.equal("compact", OtherColumnsShown())
  end)

  it("switches to and from all small, mid-combat only once combat ends", function()
    LogIn(nil, 3)
    addon.members = 25
    _G.HealWall.SetRaidLayout("bigRaidLayout", "small")
    assert.equal("small", OtherColumnsShown())
    _G.HealWall.SetRaidLayout("bigRaidLayout", "all")
    assert.equal("big", OtherColumnsShown())
    assert.same({ big = true, small = false }, MyColumnsShown())

    addon.inCombat = true
    assert.has_no.errors(function() _G.HealWall.SetRaidLayout("bigRaidLayout", "small") end)
    assert.equal("big", OtherColumnsShown())
    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.equal("small", OtherColumnsShown())
    assert.same({ big = false, small = true }, MyColumnsShown())

    addon.inCombat = true
    _G.HealWall.SetRaidLayout("bigRaidLayout", "mine")
    assert.same({ big = false, small = true }, MyColumnsShown())
    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.equal("compact", OtherColumnsShown())
    assert.same({ big = true, small = false }, MyColumnsShown())

    _G.HealWall.SetRaidLayout("smallRaidLayout", "small")   -- the raid shrinks to 10
    addon.members = 10
    fire("GROUP_ROSTER_UPDATE")
    assert.equal("small", OtherColumnsShown())
  end)

  it("changes the layout from the settings only once combat ends", function()
    LogIn(nil, 3)
    addon.members = 25
    addon.inCombat = true
    assert.has_no.errors(function() _G.HealWall.SetRaidLayout("bigRaidLayout", "all") end)
    assert.equal("all", _G.HealWallDB.bigRaidLayout)
    assert.equal("compact", OtherColumnsShown())

    addon.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    assert.equal("big", OtherColumnsShown())
  end)

  it("shows the ring only while the pointer is over the display, lighter on the ring", function()
    LogIn()
    local ring = _G.HealWallDragRing
    local edge, column = ring.Edges[4], ring.Columns[1]
    assert.is_true(ring:IsShown())
    assert.equal(0, ring.alpha)
    assert.is_nil(ring.scripts.OnUpdate)   -- nothing runs while the pointer is away
    assert.same({ 0, 0, 0, 0.35 }, ring.Edges[1].Fill.color)

    edge.mouseOver = true
    edge.scripts.OnEnter(edge)
    assert.equal(1, ring.alpha)
    assert.same({ 1, 1, 1, 0.55 }, ring.Edges[1].Fill.color)
    assert.equal("UI_MOVE_CURSOR", addon.cursor)

    -- On to the column beside: the edge's leave comes before the column's enter
    edge.mouseOver, column.mouseOver = false, true
    edge.scripts.OnLeave(edge)
    assert.same({ 0, 0, 0, 0.35 }, ring.Edges[1].Fill.color)
    assert.is_nil(addon.cursor)
    assert.equal(1, ring.alpha)
    column.scripts.OnEnter(column)
    ring.scripts.OnUpdate(ring)
    assert.equal(1, ring.alpha)

    -- On to a bar over the column, which takes the pointer from the column's drag area
    column.scripts.OnLeave(column)
    FirstBar().scripts.OnEnter(FirstBar())
    ring.scripts.OnUpdate(ring)
    assert.equal(1, ring.alpha)

    column.mouseOver = false   -- off the display
    ring.scripts.OnUpdate(ring)
    assert.equal(0, ring.alpha)
    assert.is_nil(ring.scripts.OnUpdate)
  end)

  it("shows the ring on entering a bar straight from outside the display", function()
    LogIn()
    local ring = _G.HealWallDragRing
    ring.Columns[1].mouseOver = true
    FirstBar().scripts.OnEnter(FirstBar())
    assert.equal(1, ring.alpha)
    assert.is_function(ring.scripts.OnUpdate)
  end)

  it("watches nothing while locked, though the bars are hovered", function()
    LogIn()
    _G.HealWallDB.locked = true
    _G.HealWall.ApplyLock()
    local ring = _G.HealWallDragRing
    ring.Columns[1].mouseOver = true
    FirstBar().scripts.OnEnter(FirstBar())
    assert.is_nil(ring.scripts.OnUpdate)
    assert.equal(0, ring.alpha)
  end)

  it("hides the ring while locked, so nothing can drag the display", function()
    LogIn()
    _G.HealWallDB.locked = true
    _G.HealWall.ApplyLock()
    assert.is_false(_G.HealWallDragRing:IsShown())

    _G.HealWallDB.locked = false
    _G.HealWall.ApplyLock()
    assert.is_true(_G.HealWallDragRing:IsShown())
  end)

  it("saves where the ring, or a gap between bars, drags the display to", function()
    LogIn()
    local root, ring = _G.HealWallFrame, _G.HealWallDragRing
    for _, area in ipairs({ ring.Edges[2], ring.Columns[1] }) do
      area.scripts.OnDragStart(area)
      assert.is_true(root.moving)
      root.left, root.top = 300, 700
      area.scripts.OnDragStop(area)
      assert.is_false(root.moving)
      assert.same({ 300, 700 }, { _G.HealWallDB.x, _G.HealWallDB.y })
      assert.same({ "TOPLEFT", _G.UIParent, "BOTTOMLEFT", 300, 700 }, root.anchor)
      root.left, root.top, _G.HealWallDB.x, _G.HealWallDB.y = 40, 600, 40, 600
    end
  end)

  it("doesn't move the display from the ring in combat", function()
    LogIn()
    local root, edge = _G.HealWallFrame, _G.HealWallDragRing.Edges[1]
    addon.inCombat = true
    edge.scripts.OnDragStart(edge)
    edge.scripts.OnDragStop(edge)
    assert.is_nil(rawget(root, "moving"))
    assert.same({ 40, 600 }, { _G.HealWallDB.x, _G.HealWallDB.y })
  end)
end)
