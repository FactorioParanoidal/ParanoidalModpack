-- Shared construction of the three general and two electronics tiers. Keep
-- costs, fluid geometry and upgrade boundaries explicit in each family's spec.
local util = require("util")
local sprites = require("__base__.prototypes.entity.assembler-pictures")
local graphics = "__MilesBobsExpansion2__/graphics/"
local machines = data.raw["assembling-machine"]

local function port(flow, compact)
  local input = flow == "input"
  return {
    production_type = flow, volume = 1000,
    pipe_picture = table.deepcopy(compact and sprites.assembler3pipepictures or sprites.assembler2pipepictures),
    pipe_covers = pipecoverspictures(), secondary_draw_orders = {north = -1},
    pipe_connections = {{
      flow_direction = flow, direction = input and defines.direction.north or defines.direction.south,
      position = compact and {0.5, -0.5} or {0, input and -1 or 1},
    }},
  }
end

local function connector(compact, donor)
  if not compact then
    return table.deepcopy(donor.circuit_connector or circuit_connector_definitions["assembling-machine"])
  end
  local corner = circuit_connector_definitions.create_single(universal_connector_template,
    {variation = 22, main_offset = util.by_pixel(-21, 21), shadow_offset = util.by_pixel(-17, 24)})
  local sides = {}
  for i = 1, 4 do sides[i] = table.deepcopy(corner) end
  return sides
end

local function machine_graphics(name, compact, donor)
  -- Start with the actual 2×2 animation, even before Reskins runs. There is
  -- no 1.1 animation fallback with different frame dimensions in this port.
  if compact then return table.deepcopy(donor.graphics_set) end
  -- The pack's late C1 pass (or gfx-c1.lua standalone) resolves the split
  -- sheets for tiers 8 and 9, including copies made by other prototypes.
  return {animation = {layers = {{
    filename = graphics .. "assembling-machine/" .. name .. ".png",
    priority = "high", width = 192, height = 256, frame_count = 60,
    line_length = 10, animation_speed = 0.125, shift = util.by_pixel(0, -15), scale = 0.55,
  }}}}
end

local function sounds(compact)
  local stem = "__base__/sound/assembling-machine-t" .. (compact and "3" or "2")
  return {
    sound = {{filename = stem .. "-1.ogg", volume = 0.8}, {filename = stem .. "-2.ogg", volume = 0.8}},
    idle_sound = {filename = "__base__/sound/idle1.ogg", volume = 0.6},
  }
end

-- Pack order differs between the two series. Only the labels are common;
-- pack quantities and the arrays written to the technologies stay private.
local general = {"automation", "logistic", "chemical", "production", "utility", "space"}
local electronics = {"automation", "logistic", "utility", "production", "space", "chemical"}
local function unit(spec)
  local packs = {}
  for _, key in ipairs(spec.compact and electronics or general) do
    packs[#packs + 1] = {key .. "-science-pack", spec.packs and spec.packs[key] or 1}
  end
  return {count = spec.count, time = spec.time, ingredients = packs}
end

return function(spec)
  local compact, name = spec.compact, spec.name
  local donor = machines[spec.donor]
  local icon = graphics .. "icons/" .. name .. ".png"
  local h = compact and 1 or 1.5
  local c = compact and 0.7 or 1.2
  local fluid_boxes = {port("input", compact)}
  if not compact then fluid_boxes[2] = port("output", false) end
  local ingredients = {}
  for i, row in ipairs(spec.ingredients) do ingredients[i] = {type = "item", name = row[1], amount = row[2]} end
  local tech_icon = compact and "__base__/graphics/technology/automation-1.png" or graphics .. "technology/" .. name .. ".png"
  local machine = {
    type = "assembling-machine", name = name, icon = icon, icon_size = 64,
    flags = {"placeable-neutral", "placeable-player", "player-creation"},
    minable = {mining_time = compact and 0.5 or 1, results = {{type = "item", name = name, amount = 1}}},
    max_health = spec.health, corpse = compact and "medium-remnants" or "big-remnants",
    dying_explosion = "medium-explosion", resistances = {{type = "fire", percent = 70}},
    fluid_boxes = fluid_boxes, fluid_boxes_off_when_no_fluid_recipe = true,
    use_mirroring = donor.use_mirroring,
    collision_box = {{-c, -c}, {c, c}}, selection_box = {{-h, -h}, {h, h}},
    fast_replaceable_group = "assembling-machine", next_upgrade = spec.next_upgrade,
    graphics_set = machine_graphics(name, compact, donor),
    open_sound = {filename = "__base__/sound/machine-open.ogg", volume = 0.85},
    close_sound = {filename = "__base__/sound/machine-close.ogg", volume = 0.75},
    impact_category = donor.impact_category, working_sound = sounds(compact),
    circuit_connector = connector(compact, donor),
    circuit_wire_max_distance = compact and default_circuit_wire_max_distance or donor.circuit_wire_max_distance,
    -- Keep the predecessor's recipe capabilities on upgrade, including basic-crafting.
    crafting_categories = table.deepcopy(donor.crafting_categories),
    crafting_speed = spec.speed, ingredient_count = spec.limit,
    energy_source = {type = "electric", usage_priority = "secondary-input", emissions_per_minute = {pollution = 6}},
    energy_usage = spec.power, module_slots = spec.slots,
    allowed_effects = table.deepcopy(donor.allowed_effects),
    allowed_module_categories = table.deepcopy(donor.allowed_module_categories),
    icon_draw_specification = table.deepcopy(donor.icon_draw_specification),
    icons_positioning = compact and table.deepcopy(donor.icons_positioning) or {{
      inventory_index = defines.inventory.crafter_modules, shift = {0, 0.5}, multi_row_initial_height_modifier = -0.3,
    }},
  }
  if donor.heating_energy then machine.heating_energy = donor.heating_energy end
  data:extend({
    {type = "item", name = name, icon = icon, icon_size = 64, subgroup = "bob-assembly-machine",
      order = compact and "d[" .. name .. "]" or "c[bob-" .. name .. "]", place_result = name, stack_size = compact and 50 or 10},
    machine,
    {type = "recipe", name = name, enabled = false, ingredients = ingredients,
      results = {{type = "item", name = name, amount = 1}}},
    {type = "technology", name = spec.tech, icon = tech_icon, icon_size = compact and 256 or 128,
      effects = {{type = "unlock-recipe", recipe = name}}, prerequisites = spec.prerequisites, unit = unit(spec), upgrade = true},
  })
end
