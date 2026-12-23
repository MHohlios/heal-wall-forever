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
-- The shortest wait for a check already due: an animation of no length may never finish
local MIN_RECHECK_SECONDS = 0.01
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
local recheckAt      -- when the next check runs
local nextPoll = 0   -- when to read again the bars that miss something
local isShowing = false
local needsTiles = false   -- whether the button and tiles show again though no bar changed
local candleCounts = {}    -- the candles in the bags, by item ID, until the bags change
local textures = {}        -- each spell's icon, by spell ID

-- Runs Refresh once on the next frame, however many changes come before it
local updater = CreateFrame("Frame")
updater:Hide()

local function Clear(set)
  for key in pairs(set) do set[key] = nil end
end

-- Wakes the updater unless all is hidden and auras are secret, in combat or not. The
-- events that end that, PLAYER_REGEN_ENABLED and ADDON_RESTRICTION_STATE_CHANGED, read
-- every bar again (AllBuffsChanged).
local function Wake()
  if not isShowing and (InCombatLockdown() or C_Secrets.ShouldAurasBeSecret()) then return end
  updater:Show()
end

-- For a change that no bar shows, such as a setting or a failed cast
local function InputsChanged()
  needsTiles = true
  Wake()
end

-- Reads this bar's buffs again. Bars without missing-buff icons, such as pets', never do.
function ns.BuffsChanged(bar)
  if not bar.missingIcons then return end
  changed[bar] = true
  Wake()
end

-- Also on the events that start and end combat or secrecy, so always wakes the updater
local function AllBuffsChanged()
  for _, bar in ipairs(bars) do changed[bar] = true end
  updater:Show()
end

-- Widget writes. Each widget keeps the values it last got, so an unchanged one is never
-- written again. The values are never secret: they are written only out of combat while
-- auras aren't secret.
local NOTHING = {}   -- stands for nil among the values kept

local function IsNew(widget, key, value)
  local written = widget.written
  if not written then
    written = {}
    widget.written = written
  end
  if value == nil then value = NOTHING end
  if written[key] == value then return false end
  written[key] = value
  return true
end

-- widget[method](widget, value), such as SetShown or SetTexture
local function Set(widget, method, value)
  if IsNew(widget, method, value) then widget[method](widget, value) end
end

local function SetColor(widget, method, color)
  if IsNew(widget, method, color) then widget[method](widget, unpack(color)) end
end

-- Out of combat only, on a secure button
local function SetAttribute(frame, key, value)
  if IsNew(frame, key, value) then frame:SetAttribute(key, value) end
end

-- The text, formatted with one value, or none
local function SetFormattedText(text, format, value)
  local isNewFormat = IsNew(text, "format", format)
  local isNewValue = IsNew(text, "value", value)
  if not (isNewFormat or isNewValue) then return end
  if value == nil then text:SetText(format) else text:SetFormattedText(format, value) end
end

local function SpellTexture(spellID)
  local texture = textures[spellID]
  if not texture then
    texture = C_Spell.GetSpellTexture(spellID)
    textures[spellID] = texture
  end
  return texture
end

-- Read once each bag change (BAG_UPDATE_DELAYED)
local function CandleCount(itemID)
  local count = candleCounts[itemID]
  if not count then
    count = C_Item.GetItemCount(itemID)
    candleCounts[itemID] = count
  end
  return count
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

-- The known buffs that are watched, and those of them others can have, kept until the
-- known buffs or the choice of them change
local watched, othersWatched = {}, {}
local isWatchedStale = true

local function ReadKnownBuffs()
  known, castID = {}, {}
  isWatchedStale = true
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
  isWatchedStale = true
  AllBuffsChanged()
end

-- Saved per character: "never", "three", "four" or "everyone" (ns.PRAYER_WHEN)
function ns.SetPrayerWhen(when)
  HealWallCharDB.prayerWhen = when
  InputsChanged()
end

-- The buffs others can have: all but those only on me. A group's tiles show only these, so
-- they never outnumber its tiles, even with my bar in a compact column.
local function FillOthersBuffs(others, buffs)
  Clear(others)
  for _, buff in ipairs(buffs) do
    if not buff.onlyMe then others[#others + 1] = buff end
  end
  return others
end

local function WatchedBuffs()
  if not isWatchedStale then return watched end
  isWatchedStale = false
  Clear(watched)
  for _, buff in ipairs(known) do
    if ns.IsBuffWatched(buff) then watched[#watched + 1] = buff end
  end
  FillOthersBuffs(othersWatched, watched)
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
  bar.inRange = {}   -- whether each buff reaches them, as read since the bar last changed
  bars[#bars + 1] = bar
end

local function ShowMissingIcons(bar)
  local row, count = bar.missingIcons, 0
  for _, buff in ipairs(known) do
    if bar.missing[buff] then
      count = count + 1
      Set(row.Icons[count].icon, "SetTexture", SpellTexture(castID[buff]))
    end
  end
  for index, shown in ipairs(row.Icons) do
    Set(shown.outline, "SetShown", index <= count)
    Set(shown.icon, "SetShown", index <= count)
  end
  Set(row, "SetShown", count > 0)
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
    InputsChanged()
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
  GameTooltip:AddLine(string.format("Uses 1 %s (%d left)", candle.name, CandleCount(candle.itemID)),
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

-- What a tile or the button casts (TileTarget), filled again at each refresh. prayer is
-- the table its Prayer choice reuses.
local function NewCast()
  return { prayer = {} }
end

-- count tiles, left to right from anchor's point: each a secure button that casts its own
-- buff, armed by ShowTiles. Out of combat only.
local function NewTiles(parent, count, style, point, anchor, relativePoint, y)
  local tiles = {}
  for index = 1, count do
    local tile = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    tile.style = style
    tile.cast = NewCast()
    tile:SetSize(style.width, style.height)
    tile:SetPoint(point, anchor, relativePoint, (index - 1) * (style.width + style.gap), y)
    -- Casts on the release, whatever the game's "cast on key down" setting
    tile:RegisterForClicks("AnyUp")
    tile:SetAttribute("useOnKeyDown", false)
    tile:SetAttribute("type", "spell")
    tile:SetScript("PreClick", OnTilePreClick)
    tile:SetScript("OnEnter", ShowTileTooltip)
    tile:HookScript("OnEnter", ns.ShowRingWhilePointed)   -- Frames.lua's, loaded by now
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

-- In a raid, the other groups' tiles beside their labels, each row { header, tiles, bars }:
-- the group is the header's and its bars are the header's buttons, which it builds once
local groupRows = {}
local inOtherRow = {}   -- the bars in any of those rows

-- My group's bars: those in no other group's column, as the other groups' bars are big too
-- in the big raid layout. Found once the display is built.
local myGroupBars = {}

local function FindMyGroupBars()
  for _, bar in ipairs(bars) do
    if not inOtherRow[bar] then myGroupBars[#myGroupBars + 1] = bar end
  end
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
  local tiles = NewTiles(row, #FillOthersBuffs({}, ns.ClassBuffs()), GROUP_TILE, "LEFT", row, "LEFT", 0)
  for _, tile in ipairs(tiles) do tile:Hide() end
  local rowBars = {}
  for index = 1, ns.GROUP_SIZE do
    rowBars[index] = header:GetAttribute("child" .. index)
    inOtherRow[rowBars[index]] = true
  end
  groupRows[#groupRows + 1] = { header = header, tiles = tiles, bars = rowBars }
end

-- Saved per character: nil for All, or the chosen groups as a set (ns.IsRaidGroupChosen)
function ns.SetRaidGroups(chosen)
  HealWallCharDB.raidGroups = chosen
  ns.FadeUnchosenGroups()
  InputsChanged()
end

local function RowGroup(row)
  return tonumber(row.header:GetAttribute("groupFilter"))
end

local function IsRowChosen(row)
  return ns.IsRaidGroupChosen(HealWallCharDB.raidGroups, RowGroup(row))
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
  InputsChanged()   -- the button's label changes with its size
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
  FindMyGroupBars()   -- every column and its tiles are built by now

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
  SetAttribute(button, "unit", cast.unit)
  SetAttribute(button, "spell", isInRange and cast.spellID or nil)
  SetColor(button.Border, "SetColorTexture", isInRange and GOLD or GREY)
  Set(button, "SetAlpha", isInRange and 1 or TOO_FAR_ALPHA)
  Set(button.Icon, "SetTexture", SpellTexture(cast.spellID))
  Set(button.Icon, "SetDesaturated", not isInRange)
  Set(button.Name, "SetText", cast.isPrayer and buff.prayerName or buff.short)
  button.buffName = cast.isPrayer and buff.prayerName or buff.name
  if cast.isPrayer then
    SetFormattedText(button.Detail, isSmall and "×%d" or "%d need it", cast.choice.count)
  elseif isSmall then
    SetFormattedText(button.Detail, isInRange and "%s" or "%s: too far", (UnitName(bar.unit)))
  elseif bar.isMe then
    SetFormattedText(button.Detail, "on you")
  else
    SetFormattedText(button.Detail, isInRange and "on %s" or "%s: too far", (UnitName(bar.unit)))
  end
  Set(button, "SetShown", true)
end

local function HideButton()
  SetAttribute(button, "spell", nil)
  Set(button, "SetShown", false)
end

-- Keeping up to date

-- The unit ReadBuffs reads, for AuraExpiration
local readUnit

local function AuraExpiration(spellID)
  local aura = C_UnitAuras.GetUnitAuraBySpellID(readUnit, spellID)
  return aura and aura.expirationTime
end

local function ReadBuffs(bar, buffs)
  local unit = bar.unit
  bar.isMe = bar.isPlayer
  bar.usesMana = bar.showsMana
  bar.isCounted = unit ~= nil and not bar.status and UnitIsVisible(unit)
  readUnit = unit
  bar.missing, bar.nextDue = ns.MissingBuffs(buffs, bar, GetTime(), AuraExpiration, bar.missing)
  Clear(bar.inRange)
end

-- My own spells always reach me; the game has no range for Inner Fire, which only I can have.
-- Others' range is read once each time their bar is read, which the poll does twice a second
-- for everyone who misses something.
local function IsInRange(buff, bar)
  if bar.isMe then return true end
  local isInRange = bar.inRange[buff]
  if isInRange == nil then
    isInRange = C_Spell.IsSpellInRange(castID[buff], bar.unit) == true
    bar.inRange[buff] = isInRange
  end
  return isInRange
end

local function HasFailed(bar)
  return (failedUntil[bar.unit] or 0) > GetTime()
end

-- Fills ordered with my bar, then the rest of these in display order
local function MeFirst(ordered, someBars)
  Clear(ordered)
  for _, bar in ipairs(someBars) do
    if bar.isMe then table.insert(ordered, 1, bar) else ordered[#ordered + 1] = bar end
  end
  return ordered
end

-- "No Sacred Candles: one at a time", by candle
local noCandleNotes = {}

local function NoCandleNote(candle)
  local note = noCandleNotes[candle]
  if not note then
    note = string.format("No %ss: one at a time", candle.name)
    noCandleNotes[candle] = note
  end
  return note
end

local oneBuff = {}   -- the list of one buff TileTarget asks ns.NextBuff about

-- Fills cast with what a buff's tile casts: the single buff on the next-buff button's choice
-- of player, limited to this one buff (bar, its unit, and whether they are in range), or its
-- Prayer on me where enough need it (ns.PrayerChoice). choice is that choice; isPrayer says
-- it is cast, and whySingle why not: no candle, too little mana, or the Prayer just failed.
local function TileTarget(buff, members, cast)
  oneBuff[1] = buff
  local _, bar, isInRange = ns.NextBuff(oneBuff, members, IsInRange, HasFailed)
  cast.bar, cast.unit, cast.isInRange, cast.spellID = bar, bar.unit, isInRange, castID[buff]
  cast.isPrayer, cast.whySingle = nil, nil
  local choice = ns.PrayerChoice(buff, members, HealWallCharDB.prayerWhen, C_SpellBook.IsSpellKnown,
    CandleCount, cast.prayer)
  cast.choice = choice
  if not choice then return cast end
  local prayerID = choice.rank.spellID
  if not choice.hasCandle then
    cast.whySingle = NoCandleNote(choice.rank.candle)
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
      local cast = TileTarget(buff, members, tile.cast)
      local isInRange = cast.isInRange
      tile.buff = buff
      SetAttribute(tile, "unit", cast.unit)
      SetAttribute(tile, "spell", isInRange and cast.spellID or nil)
      Set(tile.Badge, "SetShown", cast.isPrayer)
      Set(tile.BadgeText, "SetShown", cast.isPrayer)
      local isNext = buff == castBuff
      SetColor(tile.Border, "SetColorTexture", isNext and GOLD or TILE_BORDER)
      Set(tile.Icon, "SetTexture", SpellTexture(castID[buff]))
      Set(tile.Icon, "SetDesaturated", not isInRange)
      Set(tile.Icon, "SetAlpha", isInRange and 1 or DIM_ICON_ALPHA)
      SetFormattedText(tile.Count, tile.style.count, missing)
      SetColor(tile.Count, "SetTextColor", isNext and GOLD or isInRange and WHITE or DIM_TEXT)
      if GameTooltip:IsOwned(tile) then ShowTileTooltip(tile) end
    end
  end
  for index, tile in ipairs(tiles) do Set(tile, "SetShown", index <= count) end
end

-- The bars the button buffs in a raid, in display order: my group's and the chosen groups'
local raidBuffedBars = {}

local function FillRaidBuffedBars()
  Clear(raidBuffedBars)
  for _, bar in ipairs(myGroupBars) do raidBuffedBars[#raidBuffedBars + 1] = bar end
  for _, row in ipairs(groupRows) do
    if IsRowChosen(row) then
      for _, bar in ipairs(row.bars) do raidBuffedBars[#raidBuffedBars + 1] = bar end
    end
  end
  return raidBuffedBars
end

local function HideGroupTiles(row)
  for _, tile in ipairs(row.tiles) do Set(tile, "SetShown", false) end
end

-- In a raid, each chosen group's tiles count that group alone, the gold one the buff it
-- needs next
local function ShowGroupTiles(inRaid)
  for _, row in ipairs(groupRows) do
    if inRaid and IsRowChosen(row) then
      local buff, _, isInRange = ns.NextBuff(othersWatched, row.bars, IsInRange, HasFailed)
      ShowTiles(row.tiles, othersWatched, isInRange and buff, row.bars)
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

-- The timer for the next check: an animation that only waits, played again each time, as
-- a C_Timer is a new table each time. Its frame has no parent, so it is always visible and
-- the animation always plays.
local recheck = CreateFrame("Frame"):CreateAnimationGroup()
local recheckWait = recheck:CreateAnimation("Animation")

recheck:SetScript("OnFinished", function()
  recheckAt = nil
  Wake()
end)

local function CancelRecheck()
  recheck:Stop()
  recheckAt = nil
end

-- Keeps the timer already set for the same time
local function ScheduleRecheck()
  local nextCheck
  for _, bar in ipairs(bars) do
    local due = next(bar.missing) and nextPoll or bar.nextDue
    if due then nextCheck = math.min(nextCheck or due, due) end
  end
  if nextCheck == recheckAt then return end
  CancelRecheck()
  if not nextCheck then return end
  recheckAt = nextCheck
  recheckWait:SetDuration(math.max(nextCheck - GetTime(), MIN_RECHECK_SECONDS))
  recheck:Play()
end

-- Hides everything while auras are secret. In combat the game has hidden the button already.
local function HideAll()
  needsTiles = true   -- to show them again once auras aren't secret
  if not InCombatLockdown() then
    HideButton()
    for _, row in ipairs(groupRows) do HideGroupTiles(row) end
  end
  if not isShowing then return end
  isShowing = false
  for _, bar in ipairs(bars) do Set(bar.missingIcons, "SetShown", false) end
end

local myBars, buffedBars = {}, {}   -- me first
local buttonCast = NewCast()

-- The button and every tile. In a raid the tiles under the button are my group's, beside
-- the others' own.
local function ShowButtonAndTiles(buffs)
  local inRaid = IsInRaid()
  local members = MeFirst(buffedBars, inRaid and FillRaidBuffedBars() or bars)
  local buff = ns.NextBuff(buffs, members, IsInRange, HasFailed)
  if buff then
    local cast = TileTarget(buff, members, buttonCast)
    ShowTiles(button.Tiles, buffs, cast.isInRange and buff, inRaid and MeFirst(myBars, myGroupBars) or members)
    ShowButton(buff, cast)
  else
    HideButton()
  end
  ShowGroupTiles(inRaid)
end

local function Refresh()
  updater:Hide()
  if not button then return end
  if InCombatLockdown() or C_Secrets.ShouldAurasBeSecret() then
    CancelRecheck()
    return HideAll()
  end

  isShowing = true
  AddDueBars()
  local buffs = WatchedBuffs()
  local isAnyChanged = next(changed) ~= nil
  for bar in pairs(changed) do
    ReadBuffs(bar, buffs)
    ShowMissingIcons(bar)
  end
  Clear(changed)

  -- Only once a bar was read again, by the range poll too, or another input they show moved
  if isAnyChanged or needsTiles then
    needsTiles = false
    ShowButtonAndTiles(buffs)
  end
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
    Clear(candleCounts)
    InputsChanged()
    ns.RefreshSettings("Buffs")
  else
    if event == "ADDON_RESTRICTION_STATE_CHANGED" and cover then ns.WhenOutOfCombat("cover", SizeCover) end
    AllBuffsChanged()
  end
end)
