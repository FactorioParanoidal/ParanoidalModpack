-- Both optional machine families use the same footprint and wire anchors.
-- Keep the named vector available for external consumers, not as live state
-- shared between the four entities.
local directions = {}
for i = 1, 4 do
  local south = i == 3
  directions[i] = {
    variation = south and 31 or 18,
    main_offset = south and util.by_pixel(22, -10) or util.by_pixel(8, 16.25),
    shadow_offset = south and util.by_pixel(26, -2.5) or util.by_pixel(13.25, 20.75),
    show_shadow = true,
  }
end
local vector = circuit_connector_definitions.create_vector(universal_connector_template, directions)
circuit_connector_definitions["small-assembling-machine"] = vector
return function() return table.deepcopy(vector) end
