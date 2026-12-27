local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local root = "__angelssmeltinggraphics__/"
local levels = {
  {speed = 1, energy = "150kW", pollution = 1.8},
  {speed = 1.5, energy = "200kW", pollution = 2.4},
  {speed = 2, energy = "250kW", pollution = 3},
  {speed = 3, energy = "250kW", pollution = 3.6},
}

-- A new tier also accepts the categories of all preceding tiers. Neither
-- the categories nor the graphic layers are shared across prototypes.
return function(spec)
  local tiers = {}
  for i, stats in ipairs(levels) do
    local categories = {spec.category}
    for level = 2, i do categories[level] = spec.category .. "-" .. level end
    local key = i == 1 and spec.id or spec.id .. "-" .. i
    tiers[i] = {
      order = string.char(96 + i) .. "[" .. key .. "]", slots = i - 1, categories = categories,
      speed = stats.speed, energy = stats.energy, pollution = stats.pollution,
    }
  end
  series.register({
    name = "angels-" .. spec.id, subgroup = "angels-" .. spec.id, tiers = tiers,
    connectors = {spec.connector}, size = spec.size, extension = spec.extension,
    icon = root .. "graphics/icons/" .. spec.id .. ".png", icon_scale = 0.5, tint = angelsmods.smelting.number_tint,
    default_mask = spec.default_mask, sound = root .. "sound/" .. spec.id .. ".ogg", volume = 0.45,
    graphics = spec.graphics, mirror = true, ports = spec.ports,
  })
end
