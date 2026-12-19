if not (settings.startup["bobmods-mining-waterminers"].value and data.raw["resource-category"].water) then return end
local register = require("prototypes.pump-series")
local move_base = require("prototypes.base-picture-21")
local root = "__bobmining__/graphics/entity/water-miner/water-miner-"
local base = {
  sheets = {
    { filename = root .. "base.png", priority = "extra-high", width = 261, height = 273, shift = util.by_pixel(-2.25, -4.75), scale = 0.5 },
    { filename = root .. "base-shadow.png", width = 220, height = 220, scale = 0.5, draw_as_shadow = true, shift = util.by_pixel(6, 0.5) },
  },
}

local function horsehead(suffix, width, height, x, y)
  return {
    filename = root .. "horsehead" .. suffix .. ".png", priority = "high", animation_speed = 0.5, scale = 0.5,
    line_length = 8, width = width, height = height, frame_count = 40, shift = util.by_pixel(x, y),
  }
end

local function geometry(drill)
  -- These are the original water well outlets, not the mirrored oil pump outlets.
  drill.output_fluid_box.pipe_connections = { {
    flow_direction = "output", positions = { { 1, -1 }, { 1, -1 }, { -1, 1 }, { -1, 1 } }, direction = defines.direction.north,
  } }
  local head = horsehead("", 206, 202, -4, -24)
  if not mods["zzzparanoidal"] then
    -- The pack splits the full frame later, after Reskins and the IC variants.
    head.filename = root .. "horsehead-gfx-static.png"
    head.frame_count, head.repeat_count, head.line_length = 1, 40, 1
    head = { layers = { head, horsehead("-gfx-animation", 195, 165, -1.25, -33.25) } }
  end
  local shadow = horsehead("-shadow", 309, 82, 17.75, 14.5)
  shadow.draw_as_shadow = true
  drill.graphics_set = { animation = { north = { layers = { head, shadow } } } }
  drill.base_picture = base
  move_base(drill)
end

register({
  water = true, geometry = geometry,
  { energy = "45kW", speed = 1, circuit = "electronic-circuit", count = 10,
    requires = { "automation-science-pack" } },
  { energy = "85kW", speed = 2, circuit = "electronic-circuit", count = 30,
    requires = { "bob-water-miner-1", "fluid-handling" } },
  { energy = "121kW", speed = 3, circuit = "advanced-circuit", count = 50,
    requires = { "bob-water-miner-2", "chemical-science-pack" } },
  { energy = "180kW", speed = 5, circuit = "processing-unit", count = 75,
    requires = { "bob-water-miner-3", "processing-unit", "production-science-pack" } },
})
