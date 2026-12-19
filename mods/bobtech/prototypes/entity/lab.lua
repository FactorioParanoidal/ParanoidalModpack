-- Each lab owns its layers: DiscoScience and reskins may edit them in place.
local art = "__bobtech__/graphics/entity/lab/"
local function animation(sprite, active, light)
  local dome = {
    filename = art .. sprite .. ".png", width = 194, height = 174,
    frame_count = 1, shift = util.by_pixel(0, 1.5), scale = 0.5,
  }
  local base = {
    filename = art .. "lab-integration.png", width = 242, height = 162,
    frame_count = 1, shift = util.by_pixel(0, 15.5), scale = 0.5,
  }
  local shadow = {
    filename = "__base__/graphics/entity/lab/lab-shadow.png", width = 242, height = 136,
    frame_count = 1, shift = util.by_pixel(13, 11), scale = 0.5, draw_as_shadow = true,
  }
  local layers = {dome, base}
  if active then
    dome.frame_count, dome.line_length, dome.animation_speed = 33, 11, 1 / 3
    base.line_length, base.repeat_count, base.animation_speed = 1, 33, 1 / 3
    shadow.line_length, shadow.repeat_count, shadow.animation_speed = 1, 33, 1 / 3
    if light then
      layers[#layers + 1] = {
        filename = art .. sprite .. "-light.png", width = 216, height = 194,
        frame_count = 33, line_length = 11, animation_speed = 1 / 3, blend_mode = "additive",
        draw_as_light = true, shift = {0, 0}, scale = 0.5,
      }
    end
  end
  layers[#layers + 1] = shadow
  return {layers = layers}
end

return function(spec)
  local lab = {
    type = "lab", name = spec.name, icon = "__bobtech__/graphics/icons/" .. spec.sprite .. ".png",
    flags = {"placeable-player", "player-creation"},
    minable = {mining_time = spec.mining_time, result = spec.name},
    max_health = spec.health, corpse = "lab-remnants", dying_explosion = "medium-explosion",
    collision_box = {{-1.2, -1.2}, {1.2, 1.2}}, selection_box = {{-1.5, -1.5}, {1.5, 1.5}},
    on_animation = animation(spec.sprite, true, not spec.burner),
    off_animation = animation(spec.sprite, false),
    working_sound = {
      fade_in_ticks = 4, fade_out_ticks = 20,
      sound = {filename = "__base__/sound/lab.ogg", volume = 0.7, modifiers = {
        {type = "main-menu", volume_multiplier = 2.2}, {type = "tips-and-tricks", volume_multiplier = 0.8},
      }},
    },
    open_sound = {filename = "__base__/sound/open-close/lab-open.ogg", volume = 0.6},
    close_sound = {filename = "__base__/sound/open-close/lab-close.ogg", volume = 0.6},
    impact_category = "glass", fast_replaceable_group = "lab", next_upgrade = spec.next_upgrade,
    energy_source = spec.burner or {type = "electric", usage_priority = "secondary-input"},
    energy_usage = spec.burner and "90kW" or "75kW", researching_speed = spec.speed,
    inputs = spec.inputs, module_slots = spec.slots,
    icons_positioning = {{inventory_index = defines.inventory.lab_input,
      shift = {0, 0}, max_icons_per_row = 4, separation_multiplier = 1 / 1.1}},
  }
  if spec.slots then
    table.insert(lab.icons_positioning, 1, {inventory_index = defines.inventory.lab_modules, shift = {0, 0.9}})
  end
  if not spec.burner and feature_flags.freezing then
    lab.heating_energy = "100kW"
    if mods["space-age"] then
      lab.frozen_patch = {filename = "__space-age__/graphics/entity/frozen/lab/lab.png",
        width = 194, height = 174, scale = 0.5, shift = {0, 0.046875}}
    end
  end
  data:extend({lab})
  if mods.DiscoScience and DiscoScience and DiscoScience.prepareLab then DiscoScience.prepareLab(lab) end
  return lab
end
