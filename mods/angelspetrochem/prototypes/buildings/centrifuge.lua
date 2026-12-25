-- add runtime tints to centrifuge animation
for _, centrifuge_name in pairs({
  "centrifuge",
  "bob-centrifuge-2",
  "bob-centrifuge-3",
}) do
  local centrifuge = data.raw["assembling-machine"][centrifuge_name]
  if centrifuge and centrifuge.graphics_set then
    -- Preserve the donor's 2.1 body, integration and shadow. Only the lights
    -- need separate A/B/C layers for the three recipe tint channels.
    centrifuge.graphics_set.working_visualisations = {
      -- WORKING LIGHTS
      -- Centrifuge A (Front Left)
      {
        effect = "uranium-glow",
        fadeout = true,
        apply_recipe_tint = "primary",
        animation = {
          filename = "__angelspetrochemgraphics__/graphics/entity/centrifuge/centrifuge-A-light.png",
          priority = "high",
          scale = 0.5,
          blend_mode = "additive",
          line_length = 8,
          width = 108,
          height = 197,
          frame_count = 64,
          shift = util.by_pixel(-23.5, -1.75),
          draw_as_glow = true,
        },
      },
      -- Centrifuge B (Front Right)
      {
        effect = "uranium-glow",
        fadeout = true,
        apply_recipe_tint = "secondary",
        animation = {
          filename = "__angelspetrochemgraphics__/graphics/entity/centrifuge/centrifuge-B-light.png",
          priority = "high",
          scale = 0.5,
          blend_mode = "additive",
          line_length = 8,
          width = 131,
          height = 206,
          frame_count = 64,
          shift = util.by_pixel(16.75, 0.5),
          draw_as_glow = true,
        },
      },
      -- Centrifuge C (Rear)
      {
        effect = "uranium-glow",
        fadeout = true,
        apply_recipe_tint = "tertiary",
        animation = {
          filename = "__angelspetrochemgraphics__/graphics/entity/centrifuge/centrifuge-C-light.png",
          priority = "high",
          scale = 0.5,
          blend_mode = "additive",
          line_length = 8,
          width = 190,
          height = 207,
          frame_count = 64,
          shift = util.by_pixel(0, -27.25),
          draw_as_glow = true,
        },
      },

      -- AREA LIGHT
      -- Centrifuge A (Front Left)
      {
        effect = "uranium-glow",
        apply_recipe_tint = "primary",
        fadeout = true,
        light = { intensity = 0.066, size = 8.9, shift = { -1, 0.5 } },
      },
      -- Centrifuge B (Front Right)
      {
        effect = "uranium-glow",
        apply_recipe_tint = "secondary",
        fadeout = true,
        light = { intensity = 0.066, size = 8.9, shift = { 1, 0.5 } },
      },
      -- Centrifuge C (Rear)
      {
        effect = "uranium-glow",
        apply_recipe_tint = "tertiary",
        fadeout = true,
        light = { intensity = 0.066, size = 8.9, shift = { 0, -1.2 } },
      },
    }

    centrifuge.graphics_set.default_recipe_tint = {
      primary = { r = 000 / 255, g = 255 / 255, b = 000 / 255, a = 1 }, -- green
      secondary = { r = 000 / 255, g = 255 / 255, b = 000 / 255, a = 1 }, -- green
      tertiary = { r = 000 / 255, g = 255 / 255, b = 000 / 255, a = 1 }, -- green
    }
  end
end

-- add pipe input to the centrifuge
for _, centrifuge_name in pairs({
  "centrifuge",
  "bob-centrifuge-2",
  "bob-centrifuge-3",
}) do
  local centrifuge = data.raw["assembling-machine"][centrifuge_name]
  if centrifuge then
    local boxes = centrifuge.fluid_boxes or {}
    local input, output = false, false
    for _, box in ipairs(boxes) do
      if not box.filter then
        if box.production_type == "input" then input = true end
        if box.production_type == "output" then output = true end
      end
    end
    if not (input and output) then
      -- Do not insert ports into the template of a sibling machine.
      local own = {}
      for key, value in pairs(boxes) do own[key] = value end
      centrifuge.fluid_boxes = own
    end
    if not input then
      table.insert(centrifuge.fluid_boxes, {
        production_type = "input",
        pipe_covers = pipecoverspictures(),
        volume = 1000,
        pipe_connections = {
          { flow_direction = "input", position = { 0, -1 }, direction = defines.direction.north },
        }, -- assume 3x3 entity collision box
      })
    end

    if not output then
      table.insert(centrifuge.fluid_boxes, {
        production_type = "output",
        pipe_covers = pipecoverspictures(),
        volume = 1000,
        pipe_connections = {
          { flow_direction = "output", position = { 0, 1 }, direction = defines.direction.south },
        }, -- assume 3x3 entity collision box
      })
    end
  end
end

-- add tiered crafting categories
local bob_centrifuge_2 = mods["bobassembly"] and data.raw["assembling-machine"]["bob-centrifuge-2"] and true or false
local bob_centrifuge_3 = bob_centrifuge_2 and data.raw["assembling-machine"]["bob-centrifuge-3"] and true or false
for centrifuge_name, categories in pairs({
  ["centrifuge"] = bob_centrifuge_2 and { "centrifuging" }
    or { "centrifuging", "angels-centrifuging-2", "angels-centrifuging-3" },
  ["bob-centrifuge-2"] = bob_centrifuge_3 and { "centrifuging", "angels-centrifuging-2" }
    or { "centrifuging", "angels-centrifuging-2", "angels-centrifuging-3" },
  ["bob-centrifuge-3"] = { "centrifuging", "angels-centrifuging-2", "angels-centrifuging-3" },
}) do
  local centrifuge = data.raw["assembling-machine"][centrifuge_name]
  if centrifuge then
    local current, known, own = centrifuge.crafting_categories, {}
    for _, category in ipairs(current) do known[category] = true end
    for _, category in ipairs(categories) do
      if not known[category] then
        own = own or {table.unpack(current)}
        own[#own + 1] = category
        known[category] = true
      end
    end
    if own then centrifuge.crafting_categories = own end
  end
end
