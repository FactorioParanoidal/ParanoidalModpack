local graphics = require("__angelsrefininggraphics__/ore-graphics")
local friendly = settings.startup["angels-tryptophobia-friendly-stiratite"].value == true
local prototypes = {}

for i = 1, 6 do
  local name = "angels-ore" .. i
  local high_res = i == 1 or i == 5 or (i == 3 and not friendly)
  local item = {
    type = "item", name = name, subgroup = "angels-ores", stack_size = 200,
    order = string.char(96 + i) .. "[" .. name .. "]",
    icon = "__angelsrefininggraphics__/graphics/icons/" .. name .. "/" .. name .. (high_res and "-HR.png" or ".png"),
    icon_size = high_res and 64 or 32,
  }
  if high_res or i == 6 then item.pictures = graphics.ground_pictures(i) end
  prototypes[i] = item
end

prototypes[#prototypes + 1] = {
  type = "fluid",
  name = "angels-thermal-water",
  icons = angelsmods.functions.create_viscous_liquid_fluid_icon(nil, { { 243, 135, 0 }, nil, { 247, 140, 3 } }),
  subgroup = "angels-ore-sorting-fluid",
  order = "a[slag]-a[thermal]",
  default_temperature = 90,
  heat_capacity = "0.2kJ",
  base_color = { r = 242 / 255, g = 135 / 255, b = 0 },
  flow_color = { r = 247 / 255, g = 140 / 255, b = 3 / 255 },
  max_temperature = 100,
}
data:extend(prototypes)
