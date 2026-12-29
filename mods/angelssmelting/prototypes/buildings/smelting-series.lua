local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local root = "__angelssmeltinggraphics__/"
local levels = {
  {speed = 1, slots = 0, pollution = 1.8},
  {speed = 1.5, slots = 1, pollution = 2.4},
  {speed = 2, slots = 2, pollution = 3},
  {speed = 3, slots = 3, pollution = 3.6},
}
local casting_power = {"150kW", "200kW", "250kW", "250kW"}

-- A new tier also accepts the categories of all preceding tiers. Neither
-- the categories nor the graphic layers are shared across prototypes.
return function(spec)
  local tiers = {}
  local power = spec.power or casting_power
  local order_id = spec.order_id or spec.id
  for i, stats in ipairs(spec.levels or levels) do
    local categories = {spec.category}
    for level = 2, i do categories[level] = spec.category .. "-" .. level end
    local key = i == 1 and order_id or order_id .. "-" .. i
    tiers[i] = {
      order = (stats.letter or string.char(96 + i)) .. "[" .. key .. "]",
      slots = stats.slots, categories = categories, speed = stats.speed,
      energy = power[i], pollution = stats.pollution,
      energy_source = spec.burner and spec.burner(stats.pollution),
      circuit_connector = stats.circuit_connector or spec.circuit_connector,
    }
  end
  -- Mirrored by default for the original induction and casting profiles.
  -- Single-view machines omit both mirror fields, including use_mirroring.
  local mirror = spec.mirror ~= false or nil
  series.register({
    name = "angels-" .. spec.id, subgroup = spec.subgroup or "angels-" .. spec.id, tiers = tiers,
    connectors = spec.connector and {spec.connector}, size = spec.size, extension = spec.extension,
    icon = root .. "graphics/icons/" .. (spec.icon or spec.id) .. ".png",
    icon_scale = 0.5, tint = angelsmods.smelting.number_tint, default_mask = spec.default_mask,
    sound = spec.sound or root .. "sound/" .. spec.id .. ".ogg", volume = spec.volume or 0.45,
    graphics = spec.graphics, mirror = mirror, ports = spec.ports,
    fluid_boxes_off_when_no_fluid_recipe = spec.fluid_boxes_off_when_no_fluid_recipe,
  })
end
