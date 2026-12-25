-- The heating load is a feature flag; only the additional patches require
-- Space Age. The third column is the vertical shift in tiles, not pixels.
local frames = {{1, 226, 0.0625}, {2, 218, 0.125}, {3, 237, -0.0234375}}
return function(machine, load, model, scale)
  if not (feature_flags.freezing and machine) then return end
  machine.heating_energy = load
  if not mods["space-age"] then return end
  local spec, graphics = frames[model], machine.graphics_set
  if graphics then
    graphics.reset_animation_when_frozen = true
    graphics.frozen_patch = {
      filename = "__space-age__/graphics/entity/frozen/assembling-machine/assembling-machine-" .. spec[1] .. "-frozen.png",
      width = 214, height = spec[2], priority = "high", scale = scale, shift = {0, spec[3]},
    }
  end
  local donor = data.raw["assembling-machine"]["assembling-machine-2"]
  local source = donor and donor.fluid_boxes and donor.fluid_boxes[1]
  if not source then return end
  for _, box in ipairs(machine.fluid_boxes or {}) do
    if source.pipe_picture_frozen then box.pipe_picture_frozen = table.deepcopy(source.pipe_picture_frozen) end
    if source.pipe_covers_frozen then box.pipe_covers_frozen = table.deepcopy(source.pipe_covers_frozen) end
  end
end
