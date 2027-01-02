-- HealWall: a row of icons above the display, under the buff button, for each consumable I
-- want where I am and lack. Clicking a buff's icon uses one from my bags.
--
-- Auras are secret in combat, encounters and PvP matches, so they are read only while the
-- game says they aren't, and the row hides the rest of the time. Its icons are secure
-- buttons: the game hides them in combat, and HealWall changes them only out of combat.
local _, ns = ...

local RING_CLEARANCE = 6   -- between the row and the display, clear of the drag ring
local SLOT_SIZE = 22
local BORDER = 2
local GAP = 3
local BADGE_SIZE = 7
local BADGE_X, BADGE_Y = 3, -4   -- how far a badge hangs off its icon's bottom right
local BADGE_REACH = BADGE_X + 1   -- how far its black back, a pixel wider, reaches past the icon
local NONE_ALPHA = 0.6
local MAIN_HAND = 16   -- the inventory slot a weapon oil goes on

local RED = { 1, 0.23, 0.19 }
local ORANGE = { 1, 0.62, 0.1 }
local GREY = { 0.33, 0.33, 0.33 }
local FILL = { 0.08, 0.07, 0.06 }
local GREEN = { 0.24, 0.86, 0.24 }

local MISSING_TEXT = { solo = "Missing when solo", group = "Missing in groups", raid = "Missing in raids" }

local rowHolder   -- holds the row's icons
local slots = {}
local context   -- where I was at the last check
local recheck   -- the timer for when a buff runs low

-- Runs a check once, out of combat, however many changes come before it
local updater = CreateFrame("Frame")
updater:Hide()

local Refresh

-- In combat the check waits for combat to end, so changes in combat never wake the updater
local function RequestCheck()
  if InCombatLockdown() then return ns.WhenOutOfCombat("consumables", Refresh) end
  updater:Show()
end

-- Saved per character and spec group: the rows of the Consumables page. The first time,
-- both groups start from the choices saved before rows had pull-downs, which stay saved.
function ns.ConsumableRowsFor(group)
  if not HealWallCharDB.consumablesBySpec then
    local choices = HealWallCharDB.consumables
    HealWallCharDB.consumablesBySpec = { ns.FirstConsumableRows(choices), ns.FirstConsumableRows(choices) }
  end
  return HealWallCharDB.consumablesBySpec[group]
end

-- Picks a row's consumable by name, or None with nil
function ns.SetConsumablePick(group, index, name)
  ns.ConsumableRowsFor(group)[index].item = name
  RequestCheck()
end

function ns.SetConsumableWanted(group, index, where, isWanted)
  ns.ConsumableRowsFor(group)[index].contexts[where] = isWanted
  RequestCheck()
end

-- What I have, for the reminders, and my level, read at each check
local look = {
  expirationOf = function(spellID)
    local aura = C_UnitAuras.GetPlayerAuraBySpellID(spellID)
    return aura and aura.expirationTime
  end,
  enchantExpiration = function(enchantID)
    for _, enchant in ipairs(C_Item.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand)) do
      if enchant.hasEnchant and enchant.enchantID == enchantID then return GetTime() + enchant.timeLeft / 1000 end
    end
    return nil
  end,
  countOf = function(itemID) return C_Item.GetItemCount(itemID) end,
}

local function ShowTooltip(slot)
  local reminder = slot.reminder
  GameTooltip:SetOwner(slot, "ANCHOR_RIGHT")
  GameTooltip:AddLine(reminder.consumable.name)
  GameTooltip:AddLine(MISSING_TEXT[context], 1, 1, 1)
  if reminder.wanted then
    GameTooltip:AddLine(string.format("You carry %d of %d", reminder.count, reminder.wanted), 1, 1, 1)
  elseif reminder.item then
    GameTooltip:AddLine(string.format("Click to use one (%d in bags)", reminder.count), unpack(GREEN))
  else
    GameTooltip:AddLine("None in your bags", 1, 1, 1)
  end
  GameTooltip:Show()
end

-- Placed by PlaceConsumableRow
local function AddSlot(holder)
  local slot = CreateFrame("Button", nil, holder, "SecureActionButtonTemplate")
  slot:SetSize(SLOT_SIZE, SLOT_SIZE)
  -- Used as the click is released, whatever the game's "cast on key down" setting, which
  -- would otherwise make an addon's button act only as it goes down
  slot:RegisterForClicks("AnyUp")
  slot:SetAttribute("useOnKeyDown", false)
  slot:Hide()

  slot.Border = slot:CreateTexture(nil, "BACKGROUND")
  slot.Border:SetAllPoints()
  local fill = slot:CreateTexture(nil, "BORDER")
  fill:SetPoint("TOPLEFT", BORDER, -BORDER)
  fill:SetPoint("BOTTOMRIGHT", -BORDER, BORDER)
  fill:SetColorTexture(unpack(FILL))
  slot.Icon = slot:CreateTexture(nil, "ARTWORK")
  slot.Icon:SetPoint("TOPLEFT", BORDER + 1, -BORDER - 1)
  slot.Icon:SetPoint("BOTTOMRIGHT", -BORDER - 1, BORDER + 1)
  slot.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  -- A count on black, hanging off the bottom right corner
  slot.Badge = slot:CreateFontString(nil, "OVERLAY")
  slot.Badge:SetFont(GameFontHighlightSmall:GetFont(), BADGE_SIZE)
  slot.Badge:SetPoint("BOTTOMRIGHT", BADGE_X, BADGE_Y)
  slot.BadgeBack = slot:CreateTexture(nil, "OVERLAY", nil, -1)
  slot.BadgeBack:SetPoint("TOPLEFT", slot.Badge, -1, 0)
  slot.BadgeBack:SetPoint("BOTTOMRIGHT", slot.Badge, 1, 0)
  slot.BadgeBack:SetColorTexture(0, 0, 0)

  slot:SetScript("OnEnter", ShowTooltip)
  slot:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return slot
end

-- A buff I carry is used with a click, and a weapon oil then goes on my main hand. Carried
-- potions and buffs I have none of do nothing.
local function ArmSlot(slot, reminder)
  local item = reminder.item and not reminder.wanted and "item:" .. reminder.item
  if item and reminder.consumable.enchant then
    slot:SetAttribute("type", "macro")
    slot:SetAttribute("macrotext", string.format("/use %s\n/use %d", item, MAIN_HAND))
  elseif item then
    slot:SetAttribute("type", "item")
    slot:SetAttribute("item", item)
  else
    slot:SetAttribute("type", nil)
  end
end

local function SetBadge(slot, text)
  slot.Badge:SetText(text or "")
  slot.Badge:SetShown(text ~= nil)
  slot.BadgeBack:SetShown(text ~= nil)
end

-- Red for a buff to use, orange with "have/want" for potions to carry, grey with "0" for a
-- buff I have none of
local function ShowSlot(slot, reminder)
  local consumable = reminder.consumable
  local hasNone = not reminder.wanted and not reminder.item
  slot.reminder = reminder
  ArmSlot(slot, reminder)
  slot.Border:SetColorTexture(unpack(reminder.wanted and ORANGE or hasNone and GREY or RED))
  slot.Icon:SetTexture(C_Item.GetItemIconByID(reminder.item or ns.PictureItem(consumable)))
  slot.Icon:SetDesaturated(hasNone)
  slot:SetAlpha(hasNone and NONE_ALPHA or 1)
  if reminder.wanted then
    SetBadge(slot, reminder.count .. "/" .. reminder.wanted)
  else
    SetBadge(slot, hasNone and "0" or nil)
  end
  slot:Show()
end

local function HideSlot(slot)
  slot:SetAttribute("type", nil)
  slot:Hide()
end

-- Out of combat only
function Refresh()
  if recheck then recheck:Cancel() end
  recheck = nil
  if C_Secrets.ShouldAurasBeSecret() then
    for _, slot in ipairs(slots) do HideSlot(slot) end
    return
  end

  context = ns.ConsumableContext(IsInGroup(), IsInRaid())
  look.level = UnitLevel("player")
  local rows = ns.ConsumableRowsFor(ns.ActiveSpecGroup())
  local reminders, nextDue = ns.ConsumableReminders(context, rows, GetTime(), look)
  for index, slot in ipairs(slots) do
    if reminders[index] then ShowSlot(slot, reminders[index]) else HideSlot(slot) end
  end
  if nextDue then recheck = C_Timer.NewTimer(math.max(nextDue - GetTime(), 0), RequestCheck) end
end

updater:SetScript("OnUpdate", function()
  updater:Hide()
  ns.WhenOutOfCombat("consumables", Refresh)
end)
updater:SetScript("OnEvent", RequestCheck)

-- Lines the row up with my column's left edge, filled from the left, or with its right
-- edge, myWidth from the root's left, filled from the right to grow left. The reminders
-- fill the first slots, so they never leave a gap on the side they start from. Out of
-- combat only: the holder and the slots are secure.
function ns.PlaceConsumableRow(alignsRight, myWidth)
  rowHolder:ClearAllPoints()
  if alignsRight then
    rowHolder:SetPoint("BOTTOMRIGHT", rowHolder:GetParent(), "TOPLEFT", myWidth, RING_CLEARANCE)
  else
    rowHolder:SetPoint("BOTTOMLEFT", rowHolder:GetParent(), "TOPLEFT", 0, RING_CLEARANCE)
  end
  for index, slot in ipairs(slots) do
    local x = (index - 1) * (SLOT_SIZE + GAP)
    slot:ClearAllPoints()
    if alignsRight then
      slot:SetPoint("BOTTOMRIGHT", -x - BADGE_REACH, 0)   -- the badge hangs off inside the row
    else
      slot:SetPoint("BOTTOMLEFT", x, 0)
    end
  end
end

-- Called once, out of combat, when the display is built, and placed by PlaceConsumableRow.
-- Returns the room the row takes above the display and its width when full, to keep on
-- screen.
function ns.CreateConsumableRow(root)
  -- The game hides what this holds as combat starts, and shows it again after
  local count = #ns.CONSUMABLE_ROWS
  local width = count * (SLOT_SIZE + GAP) - GAP + BADGE_REACH
  local holder = CreateFrame("Frame", nil, root, "SecureFrameTemplate")
  rowHolder = holder
  holder:SetSize(width, SLOT_SIZE)
  RegisterStateDriver(holder, "visibility", "[combat] hide; show")
  for index = 1, count do slots[index] = AddSlot(holder) end

  -- A spec change is read at the check, after Clicks.lua has read the new spec group
  for _, event in ipairs({
    "BAG_UPDATE_DELAYED", "GROUP_ROSTER_UPDATE", "ADDON_RESTRICTION_STATE_CHANGED", "PLAYER_ENTERING_WORLD",
    "PLAYER_LEVEL_UP", "ACTIVE_TALENT_GROUP_CHANGED",
  }) do
    updater:RegisterEvent(event)
  end
  updater:RegisterUnitEvent("UNIT_AURA", "player")
  updater:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
  RequestCheck()
  return RING_CLEARANCE + SLOT_SIZE, width
end
