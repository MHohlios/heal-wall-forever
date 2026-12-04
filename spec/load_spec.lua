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
    assert.same({ version = 1, locked = false, scale = 1, x = 40, y = 600 }, _G.HealWallDB)
    assert.same({ version = 1 }, _G.HealWallCharDB)
  end)

  it("keeps values already saved from an earlier session", function()
    local _, fire = addon.Load()
    -- Through _G, since busted gives each spec file its own globals
    _G.HealWallDB = { version = 2, locked = true }
    _G.HealWallCharDB = { bindings = { "Flash Heal" } }

    fire("ADDON_LOADED", addon.ADDON)
    assert.same({ version = 2, locked = true, scale = 1, x = 40, y = 600 }, _G.HealWallDB)
    assert.same({ version = 1, bindings = { "Flash Heal" } }, _G.HealWallCharDB)
  end)
end)
