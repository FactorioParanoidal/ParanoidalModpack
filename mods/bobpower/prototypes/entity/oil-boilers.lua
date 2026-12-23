if not settings.startup["bobmods-power-steam"].value then return end
local steam = require("prototypes.steam-series")
local pipes = require("__base__.prototypes.entity.assembler-pictures").assembler2pipepictures
local specs = {
  {300, "5.4MW", 22.5}, {375, "8.1MW", 16.875}, {450, "10.8MW", 11.25}, {525, "13.5MW", 7.03125},
}
-- Bob's independent four-tier chain. It is not the five KS boilers the pack
-- installs later. Build each fuel port from scratch, separate from the water.
steam.machines(data.raw.boiler.boiler, steam.oil, 1, function(entity, tier)
  local spec = specs[tier]
  entity.icon = "__bobpower__/graphics/icons/oil-boiler.png"
  if tier > 1 then entity.localised_description = {"entity-description.bob-oil-boiler"} end
  entity.max_health, entity.energy_consumption = spec[1], spec[2]
  entity.energy_source = {
    type = "fluid", emissions_per_minute = {pollution = spec[3]},
    fluid_box = {
      volume = 200,
      pipe_connections = {{flow_direction = "input", position = {0, 0.5}, direction = defines.direction.south}},
      pipe_covers = pipecoverspictures(), pipe_picture = table.deepcopy(pipes), production_type = "input",
    },
    burns_fluid = true, scale_fluid_usage = true,
    smoke = {{
      name = "smoke", north_position = util.by_pixel(-38, -47.5), south_position = util.by_pixel(38.5, -32),
      east_position = util.by_pixel(20, -70), west_position = util.by_pixel(-19, -8.5),
      frequency = 15, starting_vertical_speed = 0.0, starting_frame_deviation = 60,
    }},
  }
end)
