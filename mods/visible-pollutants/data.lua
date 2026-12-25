local mod_name = "visible-pollutants"
data:extend({
  {
    type = "sprite",
    name = mod_name .. "-pollution",
    filename = "__" .. mod_name .. "__/graphics/pollution.png",
    size = 1024,
    scale = 3,
  }
})

local Styles = require("scripts.edge-smog-styles")
local gui = data.raw["gui-style"].default
local mask_file = "__" .. mod_name .. "__/graphics/edge-smog.png"
for i, band in ipairs(Styles.bands) do
  local x, y = ((i - 1) % 2) * 64, math.floor((i - 1) / 2) * 64
  -- Preserve the resource for saved GUI sprites until control replaces those widgets.
  data:extend({{
    type = "sprite",
    name = mod_name .. "-edge-smog-" .. band,
    filename = mask_file,
    position = { x, y },
    size = 64,
    flags = { "gui" },
  }})
  for level = 1, Styles.steps do
    gui[Styles.name(band, level)] = {
      type = "empty_widget_style",
      parent = "empty_widget",
      graphical_set = { base = {
        type = "composition",
        center = { filename = mask_file, position = { x, y }, size = 64, flags = { "gui" } },
        stretch_monolith_image_to_size = true,
        opacity = level / Styles.steps,
      } },
    }
  end
end
