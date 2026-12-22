-- HealWall: shows the buffs each player misses on their bar, and a button above the display
-- that casts the next one, with a tile for each buff under it that counts who misses it and
-- casts that buff alone. Where enough need a buff, both cast its Prayer on me instead. In a
-- raid each other group I buff ("My raid groups") has its own tiles beside its label.
--
-- Auras are secret in combat, encounters and PvP matches, so they are read only while the
-- game says they aren't, and everything here hides the rest of the time. The button is
-- secure: the game itself hides it in combat, when HealWall can't. In combat a button for a
-- buff on me, Inner Fire, takes its place, and the button's key clicks that one instead.
-- Both buttons come Large, as wide as a bar, or Small, a single icon with a short label.
local _, ns = ...

local BORDER = 2
local BUTTON_HEIGHT = 34
local ICON_SIZE = 26
local SMALL_SIZE = 26      -- a Small button is a square this big
local SMALL_TEXT_GAP = 4   -- between a Small button and its label
local GLOW = 3             -- how wide a Small missing Inner Fire button's glow is, inside its edge
local GAP = 2
local NAME_SIZE = 10
local DETAIL_SIZE = 9
-- A tile's size, its icon's and where it starts, the G on a tile whose next cast is a
-- Prayer, the count's text and the gap to the next tile. Under the button four fit its
-- width. Beside a raid group's label, past "G8", up to three fit the compact column, and a
-- group holds at most 5, so the count is one digit.
local BUTTON_TILE = {
  width = 31, height = 17, icon = 11, iconX = 3, badgeWidth = 6, badgeHeight = 7,
  textSize = DETAIL_SIZE, gap = GAP, count = "×%d",
}
local GROUP_TILE = {
  width = 16, height = 10, icon = 8, iconX = 1, badgeWidth = 5, badgeHeight = 6,
  textSize = 7, gap = 1, count = "%d",
}
local GROUP_TILES_X = 14   -- where a group's tiles start, from its label's left
local BADGE_OFFSET = 1   -- how far the G sticks out past the icon's corner, inside the tile's border
local ICON_OUTLINE = 1     -- the red around a missing buff's icon on a bar
local ICON_GAP = 1
-- Where a bar's icons start, from its health bar's bottom left: inside the lit edge. On a
-- big bar that is right of Weakened Soul and under Prayer of Mending. The
-- top of the icons may meet the first debuff's name, which draws over them.
local ICONS_X, ICONS_Y = 18, 5
local COMPACT_ICONS_X, COMPACT_ICONS_Y = 3, 3

local GOLD = { 1, 0.82, 0 }
local GREY = { 0.33, 0.33, 0.33 }
local TILE_BORDER = { 0.27, 0.27, 0.27 }
local FILL = { 0.08, 0.07, 0.06 }
local RED = { 1, 0.23, 0.19 }
local WHITE = { 1, 1, 1 }
local DETAIL_COLOR = { 0.8, 0.75, 0.6 }
local MISSING_TEXT = { 1, 0.54, 0.5 }
local DIM_TEXT = { 0.47, 0.47, 0.47 }
local NOTE_TEXT = { 0.67, 0.67, 0.73 }
local BADGE_TEXT = { 0.07, 0.07, 0.07 }
local TOO_FAR_ALPHA = 0.75
local DIM_ICON_ALPHA = 0.4   -- a tile's icon with nobody in range
local HOVER_ALPHA = 0.15
local GLOW_ALPHA = 0.4

local RECHECK_SECONDS = 0.5   -- how often range is checked again while something is missing
local FAILED_SECONDS = 5      -- how long a failed cast puts its player behind the others
local UNSENT_SECONDS = 0.5    -- how long a click can wait to be sent or to fail

_G["BINDING_NAME_CLICK HealWallNextBuff:LeftButton"] = "Cast next missing buff"

local holder, button
local holderRoom     -- how far above the display the button's bottom sits
local isSmall = false   -- the size last applied to the buttons
local bars = {}      -- players' bars in display order: my group's, then the other groups'
local changed = {}   -- the bars to read again
local known = {}     -- the buffs the character knows
local castID = {}    -- each known buff's highest known rank
-- The last click on the button or a tile: its unit, spell and time, and its cast's ID once sent
local attempt
local failedUntil = {}   -- when a unit's failed cast stops counting
local prayerFailedUntil = {}   -- when a failed Prayer, by spell ID, may be cast again
local recheck        -- the timer for the next check
local nextPoll = 0   -- when to read again the bars that miss something
local isShowing = false

-- Runs Refresh once on the next frame, however many changes come before it
local updater = CreateFrame("Frame")
updater:Hide()

-- Reads this bar's buffs again. Bars without missing-buff icons, such as pets', never do.
function ns.BuffsChanged(bar)
  if not bar.missingIcons then return end
  changed[bar] = true
  updater:Show()
end

local function AllBuffsChanged()
  for _, bar in ipairs(bars) do ns.BuffsChanged(bar) end
end

-- The buffs the character's class keeps up, nil for a class without any
function ns.ClassBuffs()
  return ns.BUFFS[select(2, UnitClass("player"))]
end

-- The buffs the character knows, in casting order
function ns.KnownBuffs()
  return known
end

-- The candles the character's known Prayers use, each once, or a Sacred Candle before they
-- know any
function ns.PrayerCandles()
  local candles, seen = {}, {}
  for _, buff in ipairs(ns.ClassBuffs()) do
    local rank = ns.HighestKnownPrayer(buff, C_SpellBook.IsSpellKnown)
    if rank and not seen[rank.candle] then
      seen[rank.candle] = true
      candles[#candles + 1] = rank.candle
    end
  end
  if #candles == 0 then candles[1] = ns.SACRED_CANDLE end
  return candles
end

local function ReadKnownBuffs()
  known, castID = {}, {}
  for _, buff in ipairs(ns.ClassBuffs()) do
    castID[buff] = ns.HighestKnownRank(buff, C_SpellBook.IsSpellKnown)
    if castID[buff] then known[#known + 1] = buff end
  end
  AllBuffsChanged()
  ns.RefreshSettings("Buffs")   -- the Buffs page lists the known buffs
end

-- Saved per character, and only when unticked, so a buff learned later is watched
function ns.IsBuffWatched(buff)
  return not (HealWallCharDB.ignoredBuffs and HealWallCharDB.ignoredBuffs[buff.name])
end

function ns.SetBuffWatched(buff, isWatched)
  HealWallCharDB.ignoredBuffs = HealWallCharDB.ignoredBuffs or {}
  HealWallCharDB.ignoredBuffs[buff.name] = not isWatched or nil
  AllBuffsChanged()
end

-- Saved per character: "never", "three", "four" or "everyone" (ns.PRAYER_WHEN)
function ns.SetPrayerWhen(when)
  HealWallCharDB.prayerWhen = when
  updater:Show()
end

local function WatchedBuffs()
  local watched = {}
  for _, buff in ipairs(known) do
    if ns.IsBuffWatched(buff) then watched[#watched + 1] = buff end
  end
  return watched
end

-- Icons on the bars

-- A row of icons outlined in red. The frame never takes the mouse, so clicks reach the bar.
function ns.AddMissingIcons(bar)
  local buffs = ns.ClassBuffs()
  if not buffs then return end
  local isCompact = bar.parts.isCompact
  local size = isCompact and ns.COMPACT_MISSING_ICON or ns.MISSING_ICON
  local row = CreateFrame("Frame", nil, bar.Health)
  row:SetSize(#buffs * (size + ICON_GAP), size)
  row:SetPoint("BOTTOMLEFT", isCompact and COMPACT_ICONS_X or ICONS_X, isCompact and COMPACT_ICONS_Y or ICONS_Y)
  row:SetFrameLevel(bar.Health:GetFrameLevel() + ns.MISSING_ICONS_LEVEL)
  row:Hide()
  row.Icons = {}
  for index in ipairs(buffs) do
    local outline = row:CreateTexture(nil, "BACKGROUND")
    outline:SetSize(size, size)
    outline:SetPoint("LEFT", (index - 1) * (size + ICON_GAP), 0)
    outline:SetColorTexture(unpack(RED))
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", outline, ICON_OUTLINE, -ICON_OUTLINE)
    icon:SetPoint("BOTTOMRIGHT", outline, -ICON_OUTLINE, ICON_OUTLINE)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.Icons[index] = { outline = outline, icon = icon }
  end
  bar.missingIcons = row
  bar.missing = {}
  bars[#bars + 1] = bar
end

local function ShowMissingIcons(bar)
  local row, count = bar.missingIcons, 0
  for _, buff in ipairs(known) do
    if bar.missing[buff] then
      count = count + 1
      row.Icons[count].icon:SetTexture(C_Spell.GetSpellTexture(castID[buff]))
    end
  end
  for index, shown in ipairs(row.Icons) do
    shown.outline:SetShown(index <= count)
    shown.icon:SetShown(index <= count)
  end
  row:SetShown(count > 0)
end

-- The button and its tiles

local function AddBox(frame, border)
  frame.Border = frame:CreateTexture(nil, "BACKGROUND")
  frame.Border:SetAllPoints()
  frame.Fill = frame:CreateTexture(nil, "BORDER")
  frame.Fill:SetPoint("TOPLEFT", border, -border)
  frame.Fill:SetPoint("BOTTOMRIGHT", -border, border)
  frame.Fill:SetColorTexture(unpack(FILL))
  frame.Icon = frame:CreateTexture(nil, "ARTWORK")
  frame.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

local function AddText(frame, size)
  local text = frame:CreateFontString(nil, "OVERLAY")
  text:SetFont(GameFontHighlightSmall:GetFont(), size)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  return text
end

-- Places a face's box inset from its edges, leaving room for a glow around it
local function InsetBox(frame, inset)
  frame.Border:ClearAllPoints()
  frame.Border:SetPoint("TOPLEFT", inset, -inset)
  frame.Border:SetPoint("BOTTOMRIGHT", -inset, inset)
  frame.Fill:ClearAllPoints()
  frame.Fill:SetPoint("TOPLEFT", inset + BORDER, -inset - BORDER)
  frame.Fill:SetPoint("BOTTOMRIGHT", -inset - BORDER, inset + BORDER)
end

-- Large: the icon on the left, with the name and detail on two lines beside it, inside the
-- box. Small: the icon fills the box, inset by any glow, and the detail alone sits outside
-- it, on the right.
local function LayOutFace(frame, inset)
  inset = inset or 0
  InsetBox(frame, inset)
  frame.Icon:ClearAllPoints()
  frame.Name:ClearAllPoints()
  frame.Detail:ClearAllPoints()
  frame.Name:SetShown(not isSmall)
  if isSmall then
    frame.Icon:SetPoint("TOPLEFT", inset + BORDER, -inset - BORDER)
    frame.Icon:SetPoint("BOTTOMRIGHT", -inset - BORDER, inset + BORDER)
    frame.Detail:SetPoint("LEFT", frame, "RIGHT", SMALL_TEXT_GAP, 0)
  else
    frame.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    frame.Icon:SetPoint("LEFT", BORDER + 2, 0)
    frame.Name:SetPoint("TOPLEFT", frame.Icon, "TOPRIGHT", 5, -2)
    frame.Name:SetPoint("RIGHT", -BORDER, 0)
    frame.Detail:SetPoint("BOTTOMLEFT", frame.Icon, "BOTTOMRIGHT", 5, 2)
    frame.Detail:SetPoint("RIGHT", -BORDER, 0)
  end
end

-- A button's box, icon, and two lines of text
local function AddFace(frame)
  AddBox(frame, BORDER)
  frame.Name = AddText(frame, NAME_SIZE)
  frame.Detail = AddText(frame, DETAIL_SIZE)
  frame.Detail:SetTextColor(unpack(DETAIL_COLOR))
end

-- Remembers whom a click on this button or tile casts on, in case it fails: a player, or for
-- a Prayer the Prayer itself (prayerID), since it is cast on me for everyone. During the
-- global cooldown a cast fails whatever it is, so nothing is kept to blame.
local function RememberAttempt(clicked)
  if attempt and attempt.castGUID and GetTime() - attempt.time < FAILED_SECONDS then return end
  local spellID = clicked:GetAttribute("spell")
  local canBlame = not (spellID and C_Spell.GetSpellCooldown(spellID).isActive)
  local isPrayer = clicked.cast and clicked.cast.isPrayer
  attempt = {
    unit = canBlame and not isPrayer and clicked:GetAttribute("unit") or nil,
    prayerID = canBlame and isPrayer and spellID or nil,
    spellID = spellID, time = GetTime(),
  }
end

-- The press comes first, even on a grey button. If that cast, its attempt has been sent or
-- is over by the release; if not, the release may cast, perhaps on someone new, and
-- replaces it.
local function OnPreClick(self, _, isDown)
  if InCombatLockdown() or not (isDown or attempt) then return end
  RememberAttempt(self)
end

-- A tile casts on the release alone
local function OnTilePreClick(self)
  if InCombatLockdown() then return end
  RememberAttempt(self)
end

-- The game says which cast failed, but not on whom. Being sent gives the clicked cast its
-- ID, which tells it from casts made elsewhere. One that fails before that has none, but
-- does so at once, so a click that brought neither didn't cast.
local function OnCastEvent(event, castGUID, spellID)
  if issecretvalue(spellID) or not attempt or spellID ~= attempt.spellID then return end
  if not attempt.castGUID and GetTime() - attempt.time > UNSENT_SECONDS then
    attempt = nil
  elseif event == "UNIT_SPELLCAST_SENT" then
    if not attempt.castGUID then attempt.castGUID, attempt.time = castGUID, GetTime() end
  elseif not attempt.castGUID or castGUID == attempt.castGUID then
    local blamedUntil = event == "UNIT_SPELLCAST_FAILED" and GetTime() + FAILED_SECONDS or nil
    if attempt.unit then failedUntil[attempt.unit] = blamedUntil end
    if attempt.prayerID then prayerFailedUntil[attempt.prayerID] = blamedUntil end
    attempt = nil
    updater:Show()
  end
end

local function ManaCost(spellID)
  for _, cost in ipairs(C_Spell.GetSpellPowerCost(spellID) or {}) do
    if cost.type == Enum.PowerType.Mana then return cost.cost end
  end
  return nil
end

-- " · saves 3,380 mana": what the single buff would cost each who needs it, less the
-- Prayer's cost. Empty while the game gives no costs.
local function ManaSaved(buff, choice)
  local single, group = ManaCost(castID[buff]), ManaCost(choice.rank.spellID)
  if not (single and group) then return "" end
  return string.format(" · saves %s mana", BreakUpLargeNumbers(choice.count * single - group))
end

local function ShowPrayerTooltip(buff, choice)
  local candle = choice.rank.candle
  GameTooltip:AddLine(string.format("%s on everyone near you", buff.prayerName))
  GameTooltip:AddLine(string.format("%d need it%s", choice.count, ManaSaved(buff, choice)), unpack(NOTE_TEXT))
  GameTooltip:AddLine(string.format("Uses 1 %s (%d left)", candle.name, C_Item.GetItemCount(candle.itemID)),
    unpack(GOLD))
end

-- From the cast ShowTiles last set
local function ShowTileTooltip(tile)
  local cast = tile.cast
  local target = cast.bar.isMe and "you" or UnitName(cast.bar.unit)
  GameTooltip:SetOwner(tile, "ANCHOR_BOTTOM")
  if cast.isPrayer then
    ShowPrayerTooltip(tile.buff, cast.choice)
  else
    GameTooltip:AddLine(string.format(cast.isInRange and "%s on %s" or "%s: %s is too far", tile.buff.name, target))
    if cast.whySingle then GameTooltip:AddLine(cast.whySingle, unpack(DIM_TEXT)) end
    if cast.isInRange then
      GameTooltip:AddLine("Click: cast it now", unpack(GOLD))
    else
      GameTooltip:AddLine("Nothing to cast in range", unpack(DIM_TEXT))
    end
  end
  GameTooltip:Show()
end

-- count tiles, left to right from anchor's point: each a secure button that casts its own
-- buff, armed by ShowTiles. Out of combat only.
local function NewTiles(parent, count, style, point, anchor, relativePoint, y)
  local tiles = {}
  for index = 1, count do
    local tile = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    tile.style = style
    tile:SetSize(style.width, style.height)
    tile:SetPoint(point, anchor, relativePoint, (index - 1) * (style.width + style.gap), y)
    -- Casts on the release, whatever the game's "cast on key down" setting
    tile:RegisterForClicks("AnyUp")
    tile:SetAttribute("useOnKeyDown", false)
    tile:SetAttribute("type", "spell")
    tile:SetScript("PreClick", OnTilePreClick)
    tile:SetScript("OnEnter", ShowTileTooltip)
    tile:SetScript("OnLeave", function() GameTooltip:Hide() end)
    AddBox(tile, 1)
    tile.Icon:SetSize(style.icon, style.icon)
    tile.Icon:SetPoint("LEFT", style.iconX, 0)
    tile.Count = AddText(tile, style.textSize)
    tile.Count:SetPoint("LEFT", tile.Icon, "RIGHT", 1, 0)
    -- Over the icon's bottom right corner, so it never pushes the count out of the tile
    tile.Badge = tile:CreateTexture(nil, "ARTWORK", nil, 1)
    tile.Badge:SetSize(style.badgeWidth, style.badgeHeight)
    tile.Badge:SetPoint("BOTTOMRIGHT", tile.Icon, BADGE_OFFSET, -BADGE_OFFSET)
    tile.Badge:SetColorTexture(unpack(GOLD))
    tile.BadgeText = AddText(tile, style.badgeHeight - 1)
    tile.BadgeText:SetPoint("CENTER", tile.Badge)
    tile.BadgeText:SetTextColor(unpack(BADGE_TEXT))
    tile.BadgeText:SetText("G")
    local hover = tile:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, HOVER_ALPHA)
    tiles[index] = tile
  end
  return tiles
end

-- The tiles under the next-buff button. They sit on it, so they hide with it, and with its
-- holder in combat.
local function AddTiles()
  button.Tiles = NewTiles(button, #ns.ClassBuffs(), BUTTON_TILE, "TOPLEFT", button, "BOTTOMLEFT", -GAP)
end

-- In a raid, the other groups' tiles beside their labels, each row { header, tiles }: the
-- group is the header's and its bars are the header's buttons
local groupRows = {}

-- The buffs others can have: all but those only on me. A group's tiles show only these, so
-- they never outnumber its tiles, even with my bar in a compact column.
local function OthersBuffs(buffs)
  local others = {}
  for _, buff in ipairs(buffs) do
    if not buff.onlyMe then others[#others + 1] = buff end
  end
  return others
end

-- Called once for each other group's column, compact or big, out of combat, as the display
-- is built. A big column takes the compact column's tiles, which fit beside either label.
-- The game hides the tiles as combat starts, and shows them again after.
function ns.AddGroupTiles(root, header, labelHeight)
  if not ns.ClassBuffs() then return end
  local row = CreateFrame("Frame", nil, root, "SecureFrameTemplate")
  -- The game won't anchor a secure frame to the label, a region. So it anchors to the
  -- column's first bar, under which the label sits ns.ROW_GAP up, centring the row on it.
  row:SetPoint("LEFT", header:GetAttribute("child1"), "TOPLEFT", GROUP_TILES_X, ns.ROW_GAP + labelHeight / 2)
  row:SetSize(ns.COMPACT_WIDTH - GROUP_TILES_X, GROUP_TILE.height)
  RegisterStateDriver(row, "visibility", "[combat] hide; show")
  local tiles = NewTiles(row, #OthersBuffs(ns.ClassBuffs()), GROUP_TILE, "LEFT", row, "LEFT", 0)
  for _, tile in ipairs(tiles) do tile:Hide() end
  groupRows[#groupRows + 1] = { header = header, tiles = tiles }
end

-- Saved per character: nil for All, or the chosen groups as a set (ns.IsRaidGroupChosen)
function ns.SetRaidGroups(chosen)
  HealWallCharDB.raidGroups = chosen
  ns.FadeUnchosenGroups()
  updater:Show()
end

local function RowGroup(row)
  return tonumber(row.header:GetAttribute("groupFilter"))
end

local function IsRowChosen(row)
  return ns.IsRaidGroupChosen(HealWallCharDB.raidGroups, RowGroup(row))
end

local function RowBars(row)
  local rowBars = {}
  for index = 1, ns.GROUP_SIZE do rowBars[index] = row.header:GetAttribute("child" .. index) end
  return rowBars
end

-- In combat: the battle buff
--
-- Auras are secret in combat, so HealWall can't know whether the battle buff is up. In
-- combat a second button takes the next-buff button's place and always casts the buff on
-- me. The game covers it while the buff is up, with its time left. The game always passes
-- clicks through its aura buttons, so a click on the cover still casts the buff, as does
-- the key for "Cast next missing buff", which clicks this button in combat.

local battleHolder, battleButton, cover
local battleBuff   -- the class's battle buff; Inner Fire is the only one

-- Saved per character, and only when unticked, like the buffs to keep up out of combat
function ns.IsBattleBuffChosen(buff)
  return not (HealWallCharDB.ignoredBattleBuffs and HealWallCharDB.ignoredBattleBuffs[buff.name])
end

-- The time left as "up · m:ss", or "m:ss" beside a Small cover. The time is secret, so the
-- game formats it.
local function TimeLeftFormatter()
  local formatter = C_StringUtil.CreateNumericRuleFormatter()
  local down = Enum.NumericRuleFormatRounding.Down
  formatter:SetBreakpoints({ {
    threshold = 0,
    format = isSmall and "%d:%02d" or "up · %d:%02d",
    components = { { div = 60, step = 1, rounding = down }, { mod = 60, step = 1, rounding = down } },
  } })
  return formatter
end

-- The grey face the game shows over the battle button while the buff is up. Its time left
-- is bound when the buttons are sized.
local function BuildCover(frame)
  AddFace(frame)
  frame.Border:SetColorTexture(unpack(GREY))
  frame.Icon:SetTexture(C_Spell.GetSpellTexture(battleBuff.ranks[1]))
  frame.Icon:SetDesaturated(true)
  frame.Name:SetText(battleBuff.short)
end

local function CreateBattleButton(root)
  battleBuff = ns.BattleBuffs(ns.ClassBuffs())[1]
  if not battleBuff then return end
  battleHolder = CreateFrame("Frame", nil, root, "SecureFrameTemplate")
  battleHolder:SetAllPoints(holder)
  battleButton = CreateFrame("Button", "HealWallBattleBuff", battleHolder, "SecureActionButtonTemplate")
  battleButton:SetAllPoints()
  -- Casts on the release: a secure mouse click always does, and the next-buff button's key
  -- clicks it with a release alone
  battleButton:RegisterForClicks("AnyUp")
  battleButton:SetAttribute("useOnKeyDown", false)
  battleButton:SetAttribute("type", "spell")
  battleButton:SetAttribute("unit", "player")
  AddFace(battleButton)
  battleButton.Border:SetColorTexture(unpack(RED))
  battleButton.Icon:SetTexture(C_Spell.GetSpellTexture(battleBuff.ranks[1]))
  battleButton.Name:SetText(battleBuff.short)
  battleButton.Detail:SetText("missing: click to cast")
  battleButton.Detail:SetTextColor(unpack(MISSING_TEXT))
  -- A Small button glows red instead of saying it's missing. The glow stays inside the
  -- button, so the cover hides it while the buff is up and it never leaves the screen.
  battleButton.Glow = battleButton:CreateTexture(nil, "BACKGROUND", nil, -8)
  battleButton.Glow:SetAllPoints()
  battleButton.Glow:SetColorTexture(RED[1], RED[2], RED[3], GLOW_ALPHA)
  button:SetAttribute("clickbutton", battleButton)
  -- The game drops a click whose unit no longer exists, and the next-buff button may still
  -- name someone who left. In combat its key's left click looks up "*unit1" before "unit".
  RegisterAttributeDriver(button, "*unit1", "[combat] player; nil")

  -- The cover, built now: building an aura container in combat is an error
  local auras = CreateFrame("AuraContainer", nil, battleHolder, "CustomAuraContainerTemplate")
  auras:SetAllPoints(battleButton)
  auras:SetUnit("player")
  auras:SetFrameLevel(battleButton:GetFrameLevel() + 1)
  local rule = ns.BattleBuffRule(battleBuff)
  cover = auras:AddAuraSlot("battleBuff", rule.filter, {
    candidateFilters = rule.candidates, initializeFrame = BuildCover,
  })
  cover:SetAllPoints(battleButton)
  auras:SetEnabled(true)
end

-- Sets the battle button's rank, and whether it shows and the key clicks it in combat.
-- Only out of combat: the game switches them as combat starts and ends.
local function ArmBattleButton()
  if not battleButton then return end
  ns.WhenOutOfCombat("battleBuff", function()
    local spellID = ns.IsBattleBuffChosen(battleBuff) and castID[battleBuff] or nil
    battleButton:SetAttribute("spell", spellID)
    RegisterStateDriver(battleHolder, "visibility", spellID and "[combat] show; hide" or "hide")
    RegisterAttributeDriver(button, "type", spellID and "[combat] click; spell" or "[combat] nil; spell")
  end)
end

function ns.SetBattleBuffChosen(buff, isChosen)
  HealWallCharDB.ignoredBattleBuffs = HealWallCharDB.ignoredBattleBuffs or {}
  HealWallCharDB.ignoredBattleBuffs[buff.name] = not isChosen or nil
  ArmBattleButton()
end

-- Lays out the cover for the size last applied. It takes the battle button's size by itself,
-- and the game lets its time left be bound again with the new format. While auras are
-- secret the game denies HealWall the cover, so this waits for ADDON_RESTRICTION_STATE_CHANGED.
-- Out of combat only.
local coverIsSmall   -- the size the cover was last laid out for
local function SizeCover()
  if coverIsSmall == isSmall or not cover:CanBeAccessedInContext() then return end
  coverIsSmall = isSmall
  LayOutFace(cover)
  cover:SetDurationText(cover.Detail, { textFormatter = TimeLeftFormatter() })
end

-- Sizes both buttons, and the cover, as saved. Their bottoms stay put, so the tiles under
-- them don't move. Out of combat only: the holder is secure.
-- Returns the room the button takes above the display, to keep on screen, or nothing for a
-- class without buffs.
function ns.SizeBuffButton()
  if not button then return end
  isSmall = HealWallDB.buffButtonSize == "small"
  local height = isSmall and SMALL_SIZE or BUTTON_HEIGHT
  holder:SetSize(isSmall and SMALL_SIZE or ns.BAR_WIDTH, height)
  LayOutFace(button)
  if battleButton then
    LayOutFace(battleButton, isSmall and GLOW or 0)
    battleButton.Detail:SetShown(not isSmall)
    battleButton.Glow:SetShown(isSmall)
    SizeCover()
  end
  updater:Show()   -- the button's label changes with its size
  return holderRoom + height
end

-- On a Small button the buff's name moves to its tooltip
local function ShowBuffName(self)
  if not isSmall then return end
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:AddLine(self.buffName)
  GameTooltip:Show()
end

-- Called once, out of combat, when the display is built, with the room the consumable row
-- takes above the display, for the tiles to sit on. Returns the room the button takes above
-- the display, to keep on screen, or nothing for a class without buffs.
function ns.CreateBuffButton(root, rowRoom)
  if not ns.ClassBuffs() then return end
  holderRoom = rowRoom + GAP + BUTTON_TILE.height + GAP
  -- The game hides what this holds as combat starts, and shows it again after
  holder = CreateFrame("Frame", nil, root, "SecureFrameTemplate")
  holder:SetPoint("BOTTOMLEFT", root, "TOPLEFT", 0, holderRoom)
  RegisterStateDriver(holder, "visibility", "[combat] hide; show")

  button = CreateFrame("Button", "HealWallNextBuff", holder, "SecureActionButtonTemplate")
  button:SetAllPoints()
  button:Hide()
  -- One cast a press, as it goes down, whatever the game's "cast on key down" setting: the
  -- mouse wheel has no release. The game still acts on the release of a mouse click it calls
  -- secure, so both are registered; it acts on only one of them.
  button:RegisterForClicks("AnyDown", "AnyUp")
  button:SetAttribute("useOnKeyDown", true)
  -- A key still clicks a hidden button, so in combat the game disarms it, or, with a battle
  -- buff armed, has it click the battle button instead (ArmBattleButton)
  RegisterAttributeDriver(button, "type", "[combat] nil; spell")
  button:SetScript("PreClick", OnPreClick)
  button:SetScript("OnEnter", ShowBuffName)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)

  AddFace(button)
  AddTiles()
  CreateBattleButton(root)

  for _, event in ipairs({
    "SPELLS_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED",
    "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED",
  }) do
    updater:RegisterEvent(event)
  end
  updater:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
  updater:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
  updater:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  ReadKnownBuffs()
  ArmBattleButton()
  return ns.SizeBuffButton()
end

-- Arms the button for this buff's cast (TileTarget). Out of range it's grey and, with no
-- spell, dead.
local function ShowButton(buff, cast)
  local bar, isInRange = cast.bar, cast.isInRange
  button.cast = cast
  button:SetAttribute("unit", cast.unit)
  button:SetAttribute("spell", isInRange and cast.spellID or nil)
  button.Border:SetColorTexture(unpack(isInRange and GOLD or GREY))
  button:SetAlpha(isInRange and 1 or TOO_FAR_ALPHA)
  button.Icon:SetTexture(C_Spell.GetSpellTexture(cast.spellID))
  button.Icon:SetDesaturated(not isInRange)
  button.Name:SetText(cast.isPrayer and buff.prayerName or buff.short)
  button.buffName = cast.isPrayer and buff.prayerName or buff.name
  if cast.isPrayer then
    button.Detail:SetFormattedText(isSmall and "×%d" or "%d need it", cast.choice.count)
  elseif isSmall then
    button.Detail:SetFormattedText(isInRange and "%s" or "%s: too far", (UnitName(bar.unit)))
  elseif bar.isMe then
    button.Detail:SetText("on you")
  else
    button.Detail:SetFormattedText(isInRange and "on %s" or "%s: too far", (UnitName(bar.unit)))
  end
  button:Show()
end

local function HideButton()
  button:SetAttribute("spell", nil)
  button:Hide()
end

-- Keeping up to date

local function ReadBuffs(bar, buffs)
  local unit = bar.unit
  bar.isMe = bar.isPlayer
  bar.usesMana = bar.showsMana
  bar.isCounted = unit ~= nil and not bar.status and UnitIsVisible(unit)
  bar.missing, bar.nextDue = ns.MissingBuffs(buffs, bar, GetTime(), function(spellID)
    local aura = C_UnitAuras.GetUnitAuraBySpellID(unit, spellID)
    return aura and aura.expirationTime
  end)
end

-- My own spells always reach me; the game has no range for Inner Fire, which only I can have
local function IsInRange(buff, bar)
  return bar.isMe or C_Spell.IsSpellInRange(castID[buff], bar.unit) == true
end

local function HasFailed(bar)
  return (failedUntil[bar.unit] or 0) > GetTime()
end

-- My bar, then the rest in display order
local function MeFirst(someBars)
  local ordered = {}
  for _, bar in ipairs(someBars) do
    if bar.isMe then table.insert(ordered, 1, bar) else ordered[#ordered + 1] = bar end
  end
  return ordered
end

-- What a buff's tile casts: the single buff on the next-buff button's choice of player,
-- limited to this one buff (bar, its unit, and whether they are in range), or its Prayer on
-- me where enough need it (ns.PrayerChoice). choice is that choice; isPrayer says it is cast,
-- and whySingle why not: no candle, too little mana, or the Prayer just failed.
local function TileTarget(buff, members)
  local _, bar, isInRange = ns.NextBuff({ buff }, members, IsInRange, HasFailed)
  local cast = { bar = bar, unit = bar.unit, isInRange = isInRange, spellID = castID[buff] }
  local choice = ns.PrayerChoice(buff, members, HealWallCharDB.prayerWhen, C_SpellBook.IsSpellKnown,
    C_Item.GetItemCount)
  cast.choice = choice
  if not choice then return cast end
  local prayerID = choice.rank.spellID
  if not choice.hasCandle then
    cast.whySingle = string.format("No %ss: one at a time", choice.rank.candle.name)
  elseif select(2, C_Spell.IsSpellUsable(prayerID)) then
    cast.whySingle = "Not enough mana for the Prayer: one at a time"
  elseif (prayerFailedUntil[prayerID] or 0) > GetTime() then
    cast.whySingle = "The Prayer just failed: one at a time"
  else
    cast.isPrayer = true
    cast.unit, cast.isInRange, cast.spellID = "player", true, prayerID
  end
  return cast
end

-- Arms a tile for each buff one of these members misses, with how many do. The gold one is
-- castBuff, the buff cast next; with nobody in range a tile fades and, with no spell, is dead.
local function ShowTiles(tiles, buffs, castBuff, members)
  local count = 0
  for _, buff in ipairs(buffs) do
    local missing = ns.CountMissing(buff, members)
    if missing > 0 then
      count = count + 1
      local tile = tiles[count]
      local cast = TileTarget(buff, members)
      local isInRange = cast.isInRange
      tile.buff, tile.cast = buff, cast
      tile:SetAttribute("unit", cast.unit)
      tile:SetAttribute("spell", isInRange and cast.spellID or nil)
      tile.Badge:SetShown(cast.isPrayer)
      tile.BadgeText:SetShown(cast.isPrayer)
      local isNext = buff == castBuff
      tile.Border:SetColorTexture(unpack(isNext and GOLD or TILE_BORDER))
      tile.Icon:SetTexture(C_Spell.GetSpellTexture(castID[buff]))
      tile.Icon:SetDesaturated(not isInRange)
      tile.Icon:SetAlpha(isInRange and 1 or DIM_ICON_ALPHA)
      tile.Count:SetFormattedText(tile.style.count, missing)
      tile.Count:SetTextColor(unpack(isNext and GOLD or isInRange and WHITE or DIM_TEXT))
      if GameTooltip:IsOwned(tile) then ShowTileTooltip(tile) end
    end
  end
  for index, tile in ipairs(tiles) do tile:SetShown(index <= count) end
end

-- My group's bars: those in no other group's column, as the other groups' bars are big too
-- in the big raid layout
local function MyGroupBars()
  local others = {}
  for _, row in ipairs(groupRows) do
    for _, bar in ipairs(RowBars(row)) do others[bar] = true end
  end
  local mine = {}
  for _, bar in ipairs(bars) do
    if not others[bar] then mine[#mine + 1] = bar end
  end
  return mine
end

-- The bars the button buffs: in a raid my group's and the chosen groups', otherwise all
local function BuffedBars(inRaid)
  if not inRaid then return bars end
  local buffed = MyGroupBars()
  for _, row in ipairs(groupRows) do
    if IsRowChosen(row) then
      for _, bar in ipairs(RowBars(row)) do buffed[#buffed + 1] = bar end
    end
  end
  return buffed
end

local function HideGroupTiles(row)
  for _, tile in ipairs(row.tiles) do tile:Hide() end
end

-- In a raid, each chosen group's tiles count that group alone, the gold one the buff it
-- needs next
local function ShowGroupTiles(buffs, inRaid)
  buffs = OthersBuffs(buffs)
  for _, row in ipairs(groupRows) do
    if inRaid and IsRowChosen(row) then
      local members = RowBars(row)
      local buff, _, isInRange = ns.NextBuff(buffs, members, IsInRange, HasFailed)
      ShowTiles(row.tiles, buffs, isInRange and buff, members)
    else
      HideGroupTiles(row)
    end
  end
end

-- Reads a bar again twice a second while it misses something, since people move, and
-- otherwise only once its next buff runs low. The time of the next poll is kept between
-- refreshes, so other changes, however frequent, never put it off.
local function AddDueBars()
  local now = GetTime()
  local isPoll = now >= nextPoll
  if isPoll then nextPoll = now + RECHECK_SECONDS end
  for _, bar in ipairs(bars) do
    if isPoll and next(bar.missing) or bar.nextDue and bar.nextDue <= now then changed[bar] = true end
  end
end

local function ScheduleRecheck()
  local nextCheck
  for _, bar in ipairs(bars) do
    local due = next(bar.missing) and nextPoll or bar.nextDue
    if due then nextCheck = math.min(nextCheck or due, due) end
  end
  if not nextCheck then return end
  recheck = C_Timer.NewTimer(math.max(nextCheck - GetTime(), 0), function() updater:Show() end)
end

-- Hides everything while auras are secret. In combat the game has hidden the button already.
local function HideAll()
  if not InCombatLockdown() then
    HideButton()
    for _, row in ipairs(groupRows) do HideGroupTiles(row) end
  end
  if not isShowing then return end
  isShowing = false
  for _, bar in ipairs(bars) do bar.missingIcons:Hide() end
end

local function Refresh()
  updater:Hide()
  if not button then return end
  if recheck then recheck:Cancel() end
  if InCombatLockdown() or C_Secrets.ShouldAurasBeSecret() then return HideAll() end

  isShowing = true
  AddDueBars()
  local buffs = WatchedBuffs()
  for bar in pairs(changed) do
    ReadBuffs(bar, buffs)
    ShowMissingIcons(bar)
  end
  changed = {}

  -- In a raid the tiles under the button are my group's, beside the others' own
  local inRaid = IsInRaid()
  local members = MeFirst(BuffedBars(inRaid))
  local buff = ns.NextBuff(buffs, members, IsInRange, HasFailed)
  if buff then
    local cast = TileTarget(buff, members)
    ShowTiles(button.Tiles, buffs, cast.isInRange and buff, inRaid and MeFirst(MyGroupBars()) or members)
    ShowButton(buff, cast)
  else
    HideButton()
  end
  ShowGroupTiles(buffs, inRaid)
  ScheduleRecheck()
end

updater:SetScript("OnUpdate", Refresh)
updater:SetScript("OnEvent", function(_, event, _, ...)
  if event == "UNIT_SPELLCAST_SENT" then
    OnCastEvent(event, select(2, ...))   -- after the target's name
  elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_SUCCEEDED" then
    OnCastEvent(event, ...)
  elseif event == "SPELLS_CHANGED" then
    ReadKnownBuffs()
    ArmBattleButton()
  elseif event == "BAG_UPDATE_DELAYED" then
    updater:Show()   -- the next Refresh counts the candles again
    ns.RefreshSettings("Buffs")
  else
    if event == "ADDON_RESTRICTION_STATE_CHANGED" and cover then ns.WhenOutOfCombat("cover", SizeCover) end
    AllBuffsChanged()
  end
end)
