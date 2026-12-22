local addon = require("spec.helpers.addon")

local function Click(button) button.scripts.OnClick(button) end
local function Press(frame, key) frame.scripts.OnKeyDown(frame, key) end

describe("a dropdown", function()
  local UI, fire, dropdown, selected, picked
  local ENTRIES = {
    { value = "apple", text = "Apple", icon = "apple.blp" },
    { separator = true },
    { header = "Fruit" },
    { value = "pear", text = "Pear" },
  }

  local function List() return _G.HealWallDropdownList end

  before_each(function()
    local ns
    ns, fire = addon.Load()
    UI = ns.UI
    selected, picked = "pear", nil
    dropdown = UI.Dropdown(_G.UIParent, 200, function() return ENTRIES, selected end,
      function(value) picked = value end)
  end)

  it("shows the chosen entry's icon and text on the button", function()
    dropdown.Refresh()
    assert.equal("Pear", dropdown.label.text)
    assert.is_false(dropdown.icon:IsShown())

    selected = "apple"
    dropdown.Refresh()
    assert.equal("Apple", dropdown.label.text)
    assert.is_true(dropdown.icon:IsShown())
    assert.equal("apple.blp", dropdown.icon.texture)
  end)

  it("opens under its button with the chosen entry marked, and calls back with the one picked", function()
    Click(dropdown)
    assert.same({ "TOPLEFT", dropdown, "BOTTOMLEFT", 0, -2 }, List().anchor)
    assert.same({
      { "Apple", false, true }, { "", false, false }, { "FRUIT", false, false }, { "Pear", true, true },
    }, addon.ListShowing())

    Click(List().items[1])
    assert.equal("apple", picked)
    assert.is_nil(addon.ListShowing())
  end)

  it("closes on Escape, a click outside it, a second click on its button, or its button hiding", function()
    Click(dropdown)
    Press(List(), "ESCAPE")
    assert.is_nil(addon.ListShowing())

    Click(dropdown)
    List().mouseOver = true
    fire("GLOBAL_MOUSE_DOWN")   -- a click on the list
    List().mouseOver, dropdown.mouseOver = false, true
    fire("GLOBAL_MOUSE_DOWN")   -- on its button, whose click then toggles it
    assert.is_table(addon.ListShowing())
    dropdown.mouseOver = false
    fire("GLOBAL_MOUSE_DOWN")
    assert.is_nil(addon.ListShowing())

    Click(dropdown)
    Click(dropdown)
    assert.is_nil(addon.ListShowing())

    Click(dropdown)
    dropdown.scripts.OnHide(dropdown)   -- as when the settings window hides
    assert.is_nil(addon.ListShowing())
    assert.is_nil(picked)
  end)

  it("listens for clicks outside only while open", function()
    assert.is_nil(List().events.GLOBAL_MOUSE_DOWN)
    Click(dropdown)
    assert.is_true(List().events.GLOBAL_MOUSE_DOWN)
    Press(List(), "ESCAPE")
    assert.is_nil(List().events.GLOBAL_MOUSE_DOWN)
  end)

  it("opens one list at a time, the latest", function()
    local other = UI.Dropdown(_G.UIParent, 100, function() return { { value = 1, text = "One" } }, 1 end,
      function() end)
    Click(dropdown)
    Click(other)
    assert.equal(other, List().owner)
    assert.same({ { "One", true, true } }, addon.ListShowing())

    dropdown.scripts.OnHide(dropdown)   -- no longer its list
    assert.is_table(addon.ListShowing())
  end)
end)

describe("a confirm dialog", function()
  local UI, dialog, answered

  local function Ask(description)
    dialog.Ask("Replace your clicks?", description, function() answered = answered + 1 end)
  end

  before_each(function()
    local ns = addon.Load()
    UI = ns.UI
    dialog = UI.Confirm(_G.CreateFrame("Frame"))
    answered = 0
  end)

  it("starts hidden, and asks with a title and an optional description", function()
    assert.is_nil(addon.Question())
    Ask("Your other clicks will be replaced.")
    local _, lines = addon.Question()
    assert.same({ "Replace your clicks?", "Your other clicks will be replaced." }, lines)

    Ask(nil)
    _, lines = addon.Question()
    assert.same({ "Replace your clicks?" }, lines)
  end)

  it("acts on Yes or Enter, then closes", function()
    Ask()
    Click(dialog.yes)
    assert.equal(1, answered)
    assert.is_nil(addon.Question())

    Ask()
    Press(dialog, "ENTER")
    assert.equal(2, answered)
    assert.is_nil(addon.Question())
  end)

  it("only closes on No or Escape", function()
    Ask()
    Click(dialog.no)
    assert.is_nil(addon.Question())

    Ask()
    Press(dialog, "ESCAPE")
    assert.is_nil(addon.Question())
    assert.equal(0, answered)
  end)

  it("closes any open list, and stays closed when its window shows again", function()
    local dropdown = UI.Dropdown(_G.UIParent, 200, function() return {}, nil end, function() end)
    Click(dropdown)
    Ask()
    assert.is_nil(addon.ListShowing())

    dialog.scripts.OnHide(dialog)   -- as the game calls it when the window hides
    assert.is_nil(addon.Question())
    assert.equal(0, answered)
  end)
end)
