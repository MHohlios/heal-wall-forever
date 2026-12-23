local addon = require("spec.helpers.addon")

describe("a click on a bar", function()
  -- The game's Click Casting binds Target and Menu to plain left and right clicks only,
  -- unless the player changes them
  local GAME_INTERACTIONS = { ["1"] = true, ["2"] = true }

  local function LogIn()
    local _, fire = addon.Load()
    addon.spells = { { "Flash Heal", "Rank 1", 2061 }, { "Renew", "Rank 1", 139 } }
    fire("ADDON_LOADED", addon.ADDON)
    fire("PLAYER_LOGIN")
  end

  local function Bar(header)
    return _G[header]:GetAttribute("child1")
  end

  -- The action a mouse button's release runs, as the OnClick of the bar's template decides:
  -- SecureUnitButton_OnClick drops Target and Menu without the game's interaction binding;
  -- SecureActionButton_OnClick acts on the release unless it should act on the press.
  local function ActionOnRelease(header, click)
    local bar = Bar(header)
    local prefix, button = click:match("^(.-)(%d)$")
    local actionType = bar:GetAttribute(prefix .. "type" .. button)
    local template = _G[header]:GetAttribute("template")
    if template == "SecureUnitButtonTemplate" then
      local isInteraction = actionType == "target" or actionType == "menu" or actionType == "togglemenu"
      if isInteraction and not GAME_INTERACTIONS[click] then return nil end
      return actionType
    end
    assert.equal("SecureActionButtonTemplate", template)
    local useOnKeyDown = bar:GetAttribute("useOnKeyDown")
    if useOnKeyDown == nil then useOnKeyDown = true end   -- the game's cast on key down setting
    if useOnKeyDown then return nil end
    return actionType
  end

  for _, header in ipairs({ "HealWallMyGroup", "HealWallMyGroupPets" }) do
    it("targets and opens the menu with a modified click, on " .. header, function()
      LogIn()
      assert.same({ "AnyUp" }, Bar(header).clicks)
      assert.equal("target", ActionOnRelease(header, "ctrl-1"))
      assert.equal("togglemenu", ActionOnRelease(header, "ctrl-2"))
    end)

    it("casts the bound spell on a plain or modified click, on " .. header, function()
      LogIn()
      assert.equal("spell", ActionOnRelease(header, "1"))
      assert.equal("spell", ActionOnRelease(header, "shift-1"))
    end)
  end
end)
