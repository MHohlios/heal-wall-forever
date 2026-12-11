local addon = require("spec.helpers.addon")

describe("minimap button position", function()
  local ns
  before_each(function() ns = addon.Load() end)

  it("turns an angle into an offset from the minimap's centre, anticlockwise from the right", function()
    local expected = { [0] = { 100, 0 }, [90] = { 0, 100 }, [180] = { -100, 0 }, [225] = { -70.71, -70.71 } }
    for angle, offset in pairs(expected) do
      local x, y = ns.MinimapOffset(angle, 100)
      assert.near(offset[1], x, 0.01, "x at " .. angle)
      assert.near(offset[2], y, 0.01, "y at " .. angle)
    end
  end)

  it("reads the cursor's angle from the centre, from 0 up to 360", function()
    assert.near(0, ns.CursorAngle(550, 400, 1, 500, 400), 1e-9)
    assert.near(90, ns.CursorAngle(500, 450, 1, 500, 400), 1e-9)
    assert.near(225, ns.CursorAngle(450, 350, 1, 500, 400), 1e-9)
    assert.near(315, ns.CursorAngle(550, 350, 1, 500, 400), 1e-9)
  end)

  it("converts the cursor from screen pixels to the minimap's scale", function()
    assert.near(90, ns.CursorAngle(250, 225, 0.5, 500, 400), 1e-9)
  end)
end)
